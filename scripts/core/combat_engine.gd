class_name CombatEngine
extends RefCounted
## 無頭共用戰鬥規則引擎：同時服務「固定主塔（獨立回合制畫面）」與「隨機秘境（原格回合操作）」。

const StatusSystemRef = preload("res://scripts/core/status_system.gd")

var elements_by_id: Dictionary
var element_multipliers: Dictionary
var combat_balance: Dictionary
var skills_by_id: Dictionary
var items_by_id: Dictionary
var status_system: StatusSystemRef
var rng: RandomNumberGenerator
var _elements_raw: Dictionary
var _statuses_by_id: Dictionary
var reactions_list: Array = []
var tactical_cfg: Dictionary = {}


func _init(
	p_elements_raw: Dictionary,
	p_statuses_by_id: Dictionary,
	p_combat_balance: Dictionary,
	p_skills_by_id: Dictionary = {},
	p_items_by_id: Dictionary = {},
	p_rng: RandomNumberGenerator = null
) -> void:
	_elements_raw = p_elements_raw
	_statuses_by_id = p_statuses_by_id
	elements_by_id = {}
	for elem_variant: Variant in p_elements_raw.get("elements", []):
		if typeof(elem_variant) == TYPE_DICTIONARY:
			var elem: Dictionary = elem_variant
			elements_by_id[str(elem.get("id", ""))] = elem
	element_multipliers = p_elements_raw.get("multipliers", {"strong": 1.35, "weak": 0.75, "same": 0.85, "neutral": 1.0})
	reactions_list = p_elements_raw.get("reactions", [])
	combat_balance = p_combat_balance
	tactical_cfg = combat_balance.get("tactical_mechanics", {})
	skills_by_id = p_skills_by_id
	items_by_id = p_items_by_id
	status_system = StatusSystemRef.new(p_statuses_by_id)
	rng = p_rng if p_rng != null else RandomNumberGenerator.new()


static func get_effective_skill_stats(skill_def: Dictionary, level: int, p_combat_balance: Dictionary = {}) -> Dictionary:
	var up_cfg: Dictionary = p_combat_balance.get("skill_upgrade", {
		"max_level": 5,
		"damage_mult_per_level": 0.12,
		"heal_shield_ratio_per_level": 0.18,
		"mp_reduction_levels": [3, 5]
	})
	var max_lv: int = max(1, int(up_cfg.get("max_level", 5)))
	var lv: int = clampi(level, 1, max_lv)
	var base_mp: int = int(skill_def.get("mp_cost", 0))
	var mp_red: int = 0
	for thr_v: Variant in up_cfg.get("mp_reduction_levels", [3, 5]):
		if lv >= int(thr_v):
			mp_red += 1
	var eff_mp: int = max(1, base_mp - mp_red) if base_mp > 0 else 0
	var base_mult: float = float(skill_def.get("damage_multiplier", 1.0))
	var eff_mult: float = base_mult + float(lv - 1) * float(up_cfg.get("damage_mult_per_level", 0.12)) if base_mult > 0.0 else 0.0
	var ratio: float = 1.0 + float(lv - 1) * float(up_cfg.get("heal_shield_ratio_per_level", 0.18))
	var eff_heal: int = int(round(float(skill_def.get("heal_hp", 0)) * ratio))
	var eff_shield: int = int(round(float(skill_def.get("shield_amount", 0)) * ratio))
	var eff_shield_on_hit: int = int(round(float(skill_def.get("shield_on_hit", 0)) * ratio))
	var hits_cnt: int = max(1, int(skill_def.get("hits", 1)))
	return {
		"level": lv,
		"max_level": max_lv,
		"mp_cost": eff_mp,
		"damage_multiplier": eff_mult,
		"heal_hp": eff_heal,
		"shield_amount": eff_shield,
		"shield_on_hit": eff_shield_on_hit,
		"hits": hits_cnt
	}


static func get_actor_skill_mp_cost(skill_def: Dictionary, actor: Dictionary, p_combat_balance: Dictionary = {}) -> int:
	var sk_id: String = str(skill_def.get("id", ""))
	var sk_lv: int = int((actor.get("skill_levels", {}) as Dictionary).get(sk_id, 1))
	var eff: Dictionary = CombatEngine.get_effective_skill_stats(skill_def, sk_lv, p_combat_balance)
	var base_mp: int = int(eff.get("mp_cost", 0))
	if base_mp <= 0:
		return 0
	var disc: int = max(0, int(actor.get("skill_mp_discount", 0)))
	return max(1, base_mp - disc)


func _has_any_debuff(unit: Dictionary) -> bool:
	var sts: Variant = unit.get("statuses", {})
	if typeof(sts) != TYPE_DICTIONARY:
		return false
	for sid_v: Variant in (sts as Dictionary).keys():
		if str(sid_v) != "shield":
			return true
	return false


func get_element_multiplier(attack_element: String, target_element: String) -> float:
	if attack_element == "physical" or target_element == "physical":
		return float(element_multipliers.get("neutral", 1.0))
	if attack_element == target_element:
		return float(element_multipliers.get("same", 0.85))
	var atk_elem: Dictionary = elements_by_id.get(attack_element, {})
	var beats: Array = atk_elem.get("beats", [])
	if beats.has(target_element):
		return float(element_multipliers.get("strong", 1.35))
	var weak_to: Array = atk_elem.get("weak_to", [])
	if weak_to.has(target_element):
		return float(element_multipliers.get("weak", 0.75))
	return float(element_multipliers.get("neutral", 1.0))


## 計算單次攻擊的預期傷害（無隨機暴擊波動，供 UI 預測與實際結算共用）。
func calculate_damage(
	attacker: Dictionary,
	defender: Dictionary,
	attack_element: String = "physical",
	skill_multiplier: float = 1.0,
	is_crit: bool = false,
	is_defender_guarding: bool = false
) -> Dictionary:
	var dmg_cfg: Dictionary = combat_balance.get("damage", {})
	var min_damage: int = int(dmg_cfg.get("min_damage", 1))
	var max_res: float = float(dmg_cfg.get("max_element_resistance", 0.75))
	var base_crit_mult: float = float(dmg_cfg.get("base_crit_multiplier", 1.5)) + float(attacker.get("crit_multiplier_bonus", 0.0))
	var crit_mult: float = maxf(1.1, base_crit_mult) if is_crit else 1.0
	var guard_mult: float = float(dmg_cfg.get("defend_damage_multiplier", 0.5)) if is_defender_guarding else 1.0

	var atk_val: float = float(attacker.get("atk", 1)) * status_system.get_attack_multiplier(attacker)
	var def_val: float = float(defender.get("def", 0))
	var armor_break_ratio: float = status_system.get_armor_break_ratio(defender)
	var effective_def: float = def_val * (1.0 - armor_break_ratio)

	var base_damage: float = max(float(min_damage), atk_val * skill_multiplier - effective_def)
	var defender_element: String = str(defender.get("element", "physical"))
	var matchup_mult: float = get_element_multiplier(attack_element, defender_element)

	var resistances: Dictionary = defender.get("resistances", {})
	var raw_res: float = float(resistances.get(attack_element, 0.0))
	var clamped_res: float = clampf(raw_res, -0.5, max_res)
	var res_mult: float = 1.0 - clamped_res

	var shatter_mult: float = status_system.get_shatter_multiplier(defender)
	var elem_dmg_map: Dictionary = attacker.get("element_damage_bonus", {})
	var elem_dmg_bonus: float = float(elem_dmg_map.get(attack_element, 0.0))
	var status_dmg_bonus: float = float(attacker.get("status_damage_bonus", 0.0)) if _has_any_debuff(defender) else 0.0
	var exec_bonus: float = 0.0
	var raw_exec: float = float(attacker.get("execute_damage_bonus", 0.0))
	if raw_exec > 0.0:
		var def_max_hp: float = maxf(1.0, float(defender.get("max_hp", 1)))
		if float(defender.get("hp", 0)) / def_max_hp <= 0.50:
			exec_bonus = raw_exec
	var bonus_dmg_mult: float = 1.0 + float(attacker.get("damage_bonus_ratio", 0.0)) + elem_dmg_bonus + status_dmg_bonus + exec_bonus
	var dmg_reduction_mult: float = max(0.1, 1.0 - float(defender.get("damage_reduction_ratio", 0.0)))

	var barrier_active: bool = int(defender.get("barrier_points", 0)) > 0
	var barrier_mult: float = (1.0 - float(tactical_cfg.get("barrier_damage_reduction", 0.45))) if barrier_active else 1.0
	var broken_vuln_active: bool = int(defender.get("broken_vuln_turns", 0)) > 0
	var broken_mult: float = (1.0 + float(tactical_cfg.get("barrier_break_vuln_ratio", 0.35))) if broken_vuln_active else 1.0

	var final_float: float = base_damage * matchup_mult * res_mult * crit_mult * shatter_mult * bonus_dmg_mult * dmg_reduction_mult * guard_mult * barrier_mult * broken_mult
	var final_damage: int = max(min_damage, int(round(final_float)))

	return {
		"final_damage": final_damage,
		"base_damage": base_damage,
		"matchup_multiplier": matchup_mult,
		"resistance_multiplier": res_mult,
		"shatter_multiplier": shatter_mult,
		"status_damage_bonus": status_dmg_bonus,
		"is_crit": is_crit,
		"crit_multiplier": crit_mult,
		"barrier_active": barrier_active,
		"broken_vuln_active": broken_vuln_active,
		"execute_bonus": exec_bonus
	}


func tick_cooldowns(unit: Dictionary, skip_skill_id: String = "") -> void:
	if not unit.has("cooldowns") or typeof(unit["cooldowns"]) != TYPE_DICTIONARY:
		unit["cooldowns"] = {}
		return
	var cds: Dictionary = unit["cooldowns"]
	for skill_id: String in cds.keys().duplicate():
		if not skip_skill_id.is_empty() and skill_id == skip_skill_id:
			continue
		var next_val: int = int(cds[skill_id]) - 1
		if next_val <= 0:
			cds.erase(skill_id)
		else:
			cds[skill_id] = next_val


## 純查詢：預覽此次攻擊／技能對目標將觸發的元素反應（或潮濕→冰凍升級）。
func preview_elemental_reaction(attack_element: String, defender: Dictionary, applies_status_id: String = "") -> Dictionary:
	var active_sts: Variant = defender.get("statuses", {})
	if typeof(active_sts) != TYPE_DICTIONARY:
		return {}
	var st_dict: Dictionary = active_sts
	if attack_element != "physical" and not attack_element.is_empty():
		for rxn_v: Variant in reactions_list:
			if typeof(rxn_v) != TYPE_DICTIONARY:
				continue
			var rxn: Dictionary = rxn_v
			for pair_v: Variant in rxn.get("trigger_pairs", []):
				if typeof(pair_v) != TYPE_DICTIONARY:
					continue
				var pair: Dictionary = pair_v
				var req_atk: String = str(pair.get("attack", ""))
				var req_st: String = str(pair.get("status", ""))
				if req_atk == attack_element and st_dict.has(req_st):
					var entry: Dictionary = st_dict[req_st]
					var stacks: int = max(1, int(entry.get("stacks", 1))) if typeof(entry) == TYPE_DICTIONARY else 1
					return {
						"id": str(rxn.get("id", "")),
						"name_zh": str(rxn.get("name_zh", "")),
						"short_zh": str(rxn.get("short_zh", rxn.get("name_zh", ""))),
						"color_hex": str(rxn.get("color_hex", "#FFD54F")),
						"matched_status": req_st,
						"stacks": stacks,
						"shield_break_bonus": int(rxn.get("shield_break_bonus", 0)),
						"desc": str(rxn.get("desc", "")),
						"def": rxn
					}
	if applies_status_id == "wet" and st_dict.has("wet"):
		return {
			"id": "freeze_upgrade",
			"name_zh": "凍結",
			"short_zh": "❄凍結",
			"color_hex": "#81D4FA",
			"matched_status": "wet",
			"stacks": 1,
			"shield_break_bonus": 0,
			"desc": "潮濕再受水技，立刻冰凍跳過敵人下回合！"
		}
	return {}


func _get_barrier_shred_amount(actor: Dictionary, target: Dictionary, attack_element: String, reaction_bonus: int = 0) -> int:
	if int(target.get("barrier_points", 0)) <= 0:
		return 0
	var b_elem: String = str(target.get("barrier_element", target.get("element", "wood")))
	var base_shred: int = 0
	if get_element_multiplier(attack_element, b_elem) > 1.05:
		base_shred = int(tactical_cfg.get("barrier_hit_weakness", 2))
	elif attack_element == b_elem:
		base_shred = 0
	else:
		base_shred = int(tactical_cfg.get("barrier_hit_normal", 1))
	if base_shred <= 0:
		return 0
	return base_shred + max(0, int(actor.get("barrier_extra_shred", 0))) + max(0, reaction_bonus)


func _interrupt_charging_target(target: Dictionary) -> Dictionary:
	if str(target.get("charge_state", "")) != "charging" or int(target.get("hp", 0)) <= 0:
		return {"interrupted": false, "damage": 0}
	target["charge_state"] = ""
	target["charge_counter"] = 0
	var min_d: int = int(tactical_cfg.get("charge_interrupt_min_damage", 16))
	var ratio_d: float = float(tactical_cfg.get("charge_interrupt_hp_ratio", 0.14))
	var dmg: int = max(min_d, int(round(float(target.get("max_hp", 100)) * ratio_d)))
	status_system.apply_damage_with_shield(target, dmg)
	return {"interrupted": true, "damage": dmg}


func _resolve_elemental_reaction(
	actor: Dictionary,
	target: Dictionary,
	attack_element: String,
	hit_damage: int,
	skip_apply_status_id: String = ""
) -> Dictionary:
	var prev: Dictionary = preview_elemental_reaction(attack_element, target, "")
	if prev.is_empty() or not prev.has("def"):
		return {}
	var rxn: Dictionary = prev["def"]
	var rxn_id: String = str(rxn.get("id", ""))
	var matched_st: String = str(prev.get("matched_status", ""))
	var stacks: int = max(1, int(prev.get("stacks", 1)))
	var r_mult: float = 1.0 + maxf(0.0, float(actor.get("reaction_damage_bonus", 0.0)))

	var out: Dictionary = {
		"id": rxn_id,
		"name_zh": str(rxn.get("name_zh", rxn_id)),
		"short_zh": str(rxn.get("short_zh", rxn_id)),
		"color_hex": str(rxn.get("color_hex", "#FFD54F")),
		"matched_status": matched_st,
		"stacks": stacks,
		"bonus_damage": 0,
		"healed_hp": 0,
		"shield_added": 0,
		"shield_break_bonus": int(rxn.get("shield_break_bonus", 0)),
		"status_applied": {},
		"refund_mp": 0,
		"cd_reduced": false
	}

	match rxn_id:
		"wildfire":
			var atk_m: float = float(rxn.get("base_atk_mult", 0.50)) + float(rxn.get("per_stack_mult", 0.22)) * float(stacks)
			var w_dmg: int = max(int(rxn.get("min_damage", 10)), int(round(float(actor.get("atk", 10)) * atk_m * r_mult)))
			if int(target.get("hp", 0)) > 0:
				status_system.apply_damage_with_shield(target, w_dmg)
			out["bonus_damage"] = w_dmg
		"vaporize":
			var v_dmg: int = max(int(rxn.get("min_damage", 8)), int(round(float(max(1, hit_damage)) * float(rxn.get("bonus_damage_ratio", 0.42)) * r_mult)))
			if int(target.get("hp", 0)) > 0:
				status_system.apply_damage_with_shield(target, v_dmg)
			out["bonus_damage"] = v_dmg
		"bloom":
			var h_val: int = max(int(rxn.get("min_heal", 10)), int(round(float(actor.get("max_hp", 120)) * float(rxn.get("heal_max_hp_ratio", 0.09)) * r_mult)))
			if bool(actor.get("disable_hp_regen", false)):
				actor["shield"] = int(actor.get("shield", 0)) + h_val
				out["shield_added"] = h_val
			else:
				var hp_b: int = int(actor.get("hp", 0))
				var max_h: int = int(actor.get("max_hp", 120))
				actor["hp"] = min(max_h, hp_b + h_val)
				out["healed_hp"] = int(actor["hp"]) - hp_b
		"crystallize":
			var raw_sh: float = (float(actor.get("atk", 10)) * float(rxn.get("shield_atk_ratio", 0.70)) + float(actor.get("def", 6)) * float(rxn.get("shield_def_ratio", 0.65))) * r_mult
			var sh_v: int = max(int(rxn.get("min_shield", 16)), int(round(raw_sh)))
			actor["shield"] = int(actor.get("shield", 0)) + sh_v
			out["shield_added"] = sh_v

	# 依 consume_mode 消耗對應狀態層數（保留清單如 freeze 不消耗）
	var preserve: Array = rxn.get("preserve_statuses", [])
	if not preserve.has(matched_st):
		var t_sts: Dictionary = status_system.ensure_container(target)
		if t_sts.has(matched_st):
			if str(rxn.get("consume_mode", "all_stacks")) == "one_stack":
				var cur_e: Dictionary = t_sts[matched_st]
				var cur_s: int = int(cur_e.get("stacks", 1))
				if cur_s > 1:
					cur_e["stacks"] = cur_s - 1
					t_sts[matched_st] = cur_e
				else:
					t_sts.erase(matched_st)
			else:
				t_sts.erase(matched_st)

	var ap_raw: Variant = rxn.get("apply_status", null)
	if typeof(ap_raw) == TYPE_DICTIONARY and int(target.get("hp", 0)) > 0:
		var ap_d: Dictionary = ap_raw
		var ap_id: String = str(ap_d.get("id", ""))
		if not ap_id.is_empty() and ap_id != skip_apply_status_id:
			out["status_applied"] = status_system.apply_status(target, ap_id, int(ap_d.get("stacks", 1)), -1, float(actor.get("atk", 10)))

	# 聖印「奧術迴響」：元素反應回魔＋減 CD
	var mp_ref: int = max(0, int(actor.get("reaction_refund_mp", 0)))
	if mp_ref > 0 and int(actor.get("hp", 0)) > 0:
		var mp_b: int = int(actor.get("mp", 0))
		actor["mp"] = min(int(actor.get("max_mp", 50)), mp_b + mp_ref)
		out["refund_mp"] = int(actor["mp"]) - mp_b
	var cd_red: int = max(0, int(actor.get("reaction_cd_reduce", 0)))
	if cd_red > 0:
		var cds_d: Dictionary = actor.get("cooldowns", {})
		var reduced_any: bool = false
		for ck: String in cds_d.keys().duplicate():
			var nv: int = int(cds_d[ck]) - cd_red
			reduced_any = true
			if nv <= 0:
				cds_d.erase(ck)
			else:
				cds_d[ck] = nv
		actor["cooldowns"] = cds_d
		out["cd_reduced"] = reduced_any

	return out


func _apply_barrier_shred(actor: Dictionary, target: Dictionary, attack_element: String, reaction_bonus: int = 0) -> Dictionary:
	var cur_pts: int = int(target.get("barrier_points", 0))
	if cur_pts <= 0 or int(target.get("hp", 0)) <= 0:
		return {}
	var shred: int = _get_barrier_shred_amount(actor, target, attack_element, reaction_bonus)
	if shred <= 0:
		return {"shred": 0, "immune": true, "remaining": cur_pts, "broken": false, "bonus_damage": 0, "interrupted_charge": false, "interrupt_damage": 0}
	var rem: int = max(0, cur_pts - shred)
	target["barrier_points"] = rem
	var res := {
		"shred": shred,
		"immune": false,
		"remaining": rem,
		"broken": false,
		"bonus_damage": 0,
		"interrupted_charge": false,
		"interrupt_damage": 0
	}
	if rem == 0:
		res["broken"] = true
		var b_min: int = int(tactical_cfg.get("barrier_break_min_damage", 15))
		var b_ratio: float = float(tactical_cfg.get("barrier_break_bonus_hp_ratio", 0.12))
		var b_dmg: int = max(b_min, int(round(float(target.get("max_hp", 100)) * b_ratio)))
		status_system.apply_damage_with_shield(target, b_dmg)
		res["bonus_damage"] = b_dmg
		target["broken_vuln_turns"] = max(int(target.get("broken_vuln_turns", 0)), int(tactical_cfg.get("barrier_break_vuln_turns", 2)))
		target["stunned_turns"] = max(int(target.get("stunned_turns", 0)), int(tactical_cfg.get("barrier_break_stun_turns", 1)))
		if str(target.get("charge_state", "")) == "charging" and int(target.get("hp", 0)) > 0:
			var intr: Dictionary = _interrupt_charging_target(target)
			res["interrupted_charge"] = bool(intr.get("interrupted", false))
			res["interrupt_damage"] = int(intr.get("damage", 0))
	return res


## 決定敵人本回合戰術行動（固定主塔與隨機秘境共用）。
func decide_enemy_action(enemy_unit: Dictionary, _mode: String = "tower") -> Dictionary:
	if status_system.has_status(enemy_unit, "freeze") or int(enemy_unit.get("stunned_turns", 0)) > 0:
		return {"type": "attack"}
	if str(enemy_unit.get("charge_state", "")) == "charging":
		return {"type": "charge_release"}
	var cs_raw: Variant = enemy_unit.get("charge_skill", null)
	if typeof(cs_raw) != TYPE_DICTIONARY or (cs_raw as Dictionary).is_empty():
		var e_def: Dictionary = enemy_unit.get("_def", {})
		cs_raw = e_def.get("charge_skill", null)
	if typeof(cs_raw) == TYPE_DICTIONARY and not (cs_raw as Dictionary).is_empty():
		var cs: Dictionary = cs_raw
		var every_n: int = max(2, int(cs.get("every_turns", 3)))
		if int(enemy_unit.get("charge_counter", 0)) + 1 >= every_n:
			return {"type": "charge_prepare"}
	return {"type": "attack"}


func _get_enemy_charge_skill(unit: Dictionary) -> Dictionary:
	var cs_raw: Variant = unit.get("charge_skill", null)
	if typeof(cs_raw) == TYPE_DICTIONARY and not (cs_raw as Dictionary).is_empty():
		return cs_raw as Dictionary
	var e_def: Dictionary = unit.get("_def", {})
	var def_cs: Variant = e_def.get("charge_skill", null)
	if typeof(def_cs) == TYPE_DICTIONARY:
		return def_cs as Dictionary
	return {}


## 執行一次玩家或敵人行動；統一強制 Q3/Q6 規則（禁戰鬥換裝、主塔無撤退、用道具耗 1 回合）。
func execute_action(actor: Dictionary, target: Dictionary, action: Dictionary, mode: String = "tower") -> Dictionary:
	var turn_rules: Dictionary = combat_balance.get("turn_rules", {})
	var dmg_cfg: Dictionary = combat_balance.get("damage", {})
	var action_type: String = str(action.get("type", "attack"))

	if action_type == "equip_swap" and not bool(turn_rules.get("allow_equipment_swap_in_combat", false)):
		return {"ok": false, "consumes_turn": false, "error": "combat_equipment_swap_forbidden"}

	if action_type == "retreat" and mode == "tower" and not bool(turn_rules.get("allow_tower_retreat", false)):
		return {"ok": false, "consumes_turn": false, "error": "tower_retreat_forbidden"}

	if int(actor.get("stunned_turns", 0)) > 0:
		actor["stunned_turns"] = max(0, int(actor.get("stunned_turns", 0)) - 1)
		actor["charge_state"] = ""
		actor["charge_counter"] = 0
		tick_cooldowns(actor)
		var stunned_end: Dictionary = status_system.tick_turn_end(actor)
		if int(actor.get("broken_vuln_turns", 0)) > 0:
			actor["broken_vuln_turns"] = int(actor.get("broken_vuln_turns", 0)) - 1
		return {
			"ok": true,
			"consumes_turn": true,
			"skipped_by_stun": true,
			"start_tick": {},
			"end_tick": stunned_end
		}

	var start_tick: Dictionary = status_system.tick_turn_start(actor)
	if bool(start_tick.get("skip_turn", false)):
		actor["charge_state"] = ""
		actor["charge_counter"] = 0
		tick_cooldowns(actor)
		var frozen_end: Dictionary = status_system.tick_turn_end(actor)
		if int(actor.get("broken_vuln_turns", 0)) > 0:
			actor["broken_vuln_turns"] = int(actor.get("broken_vuln_turns", 0)) - 1
		return {
			"ok": true,
			"consumes_turn": true,
			"skipped_by_freeze": true,
			"start_tick": start_tick,
			"end_tick": frozen_end
		}

	actor["is_guarding"] = false
	var result: Dictionary = {"ok": true, "consumes_turn": true, "action_type": action_type, "start_tick": start_tick}

	match action_type:
		"charge_prepare":
			var cs_prep: Dictionary = _get_enemy_charge_skill(actor)
			actor["charge_state"] = "charging"
			actor["charge_counter"] = 0
			result["charge_name"] = str(cs_prep.get("name_zh", "蓄力重擊"))
			result["charge_element"] = str(actor.get("element", cs_prep.get("element", "fire")))

		"charge_release":
			var cs_rel: Dictionary = _get_enemy_charge_skill(actor)
			actor["charge_state"] = ""
			actor["charge_counter"] = 0
			var c_elem: String = str(actor.get("element", cs_rel.get("element", "physical")))
			var c_mult: float = float(cs_rel.get("damage_mult", float(tactical_cfg.get("charge_default_damage_mult", 1.85))))
			result["charge_name"] = str(cs_rel.get("name_zh", "蓄力重擊"))
			result["charge_element"] = c_elem
			var target_was_guarding: bool = bool(target.get("is_guarding", false))
			if _roll_dodge(target, actor):
				result["dodged"] = true
				result["damage"] = {"final_damage": 0, "is_crit": false, "dodged": true, "matchup_multiplier": 1.0}
				result["hit"] = {"hp_damage": 0, "absorbed": 0, "dodged": true}
				var dc_chg: Dictionary = _apply_dodge_counter(target, actor)
				if not dc_chg.is_empty():
					result["dodge_counter"] = dc_chg
			else:
				var c_crit: bool = _roll_crit(actor, target)
				var c_calc: Dictionary = calculate_damage(actor, target, c_elem, c_mult, c_crit, target_was_guarding)
				var c_hit: Dictionary = status_system.apply_damage_with_shield(target, int(c_calc["final_damage"]))
				result["damage"] = c_calc
				result["hit"] = c_hit
				var c_th: int = _apply_thorns_reflect(actor, target, int(c_calc["final_damage"]))
				if c_th > 0:
					result["thorns_damage"] = int(result.get("thorns_damage", 0)) + c_th
				var c_st_raw: Variant = cs_rel.get("apply_status", null)
				if typeof(c_st_raw) == TYPE_DICTIONARY and int(target.get("hp", 0)) > 0 and not target_was_guarding:
					var c_st: Dictionary = c_st_raw
					result["status_applied"] = status_system.apply_status(target, str(c_st.get("id", "")), int(c_st.get("stacks", 1)), -1, float(actor.get("atk", 1)))
				# 完美格擋反制：以防禦架勢接下蓄力大招，減傷並自動反擊 + 回 MP
				if target_was_guarding and int(target.get("hp", 0)) > 0 and int(actor.get("hp", 0)) > 0:
					var pg_ratio: float = float(tactical_cfg.get("charge_guard_counter_ratio", 0.65))
					var pg_mp: int = int(tactical_cfg.get("charge_guard_mp_bonus", 10))
					var t_elem: String = str(target.get("attack_element", target.get("element", "physical")))
					var pg_crit: bool = _roll_crit(target, actor)
					var pg_calc: Dictionary = calculate_damage(target, actor, t_elem, pg_ratio, pg_crit, false)
					var pg_hit: Dictionary = status_system.apply_damage_with_shield(actor, int(pg_calc["final_damage"]))
					var t_mp_b: int = int(target.get("mp", 0))
					target["mp"] = min(int(target.get("max_mp", 50)), t_mp_b + pg_mp)
					result["perfect_guard_counter"] = {
						"damage": pg_calc,
						"hit": pg_hit,
						"mp_recovered": int(target["mp"]) - t_mp_b
					}

		"attack":
			var atk_elem: String = str(actor.get("attack_element", actor.get("element", "physical")))
			var mp_gain: int = int(dmg_cfg.get("basic_attack_mp_recovery", 4))
			actor["mp"] = min(int(actor.get("max_mp", 50)), int(actor.get("mp", 0)) + mp_gain)
			result["mp_recovered"] = mp_gain
			if not _get_enemy_charge_skill(actor).is_empty():
				actor["charge_counter"] = int(actor.get("charge_counter", 0)) + 1
			if _roll_dodge(target, actor):
				result["dodged"] = true
				result["damage"] = {"final_damage": 0, "is_crit": false, "dodged": true, "matchup_multiplier": 1.0}
				result["hit"] = {"hp_damage": 0, "absorbed": 0, "dodged": true}
				var dc_atk: Dictionary = _apply_dodge_counter(target, actor)
				if not dc_atk.is_empty():
					result["dodge_counter"] = dc_atk
			else:
				var is_crit: bool = _roll_crit(actor, target)
				var calc: Dictionary = calculate_damage(actor, target, atk_elem, 1.0, is_crit, bool(target.get("is_guarding", false)))
				var hit_res: Dictionary = status_system.apply_damage_with_shield(target, int(calc["final_damage"]))
				result["damage"] = calc
				result["hit"] = hit_res
				var ls: Dictionary = _apply_lifesteal(actor, atk_elem, int(hit_res.get("hp_damage", 0)))
				if int(ls["healed"]) > 0:
					result["lifesteal_healed"] = int(ls["healed"])
					result["lifesteal_type"] = str(ls["type"])
				var cs_gain: int = _apply_crit_shield(actor, is_crit)
				if cs_gain > 0:
					result["crit_shield_added"] = int(result.get("crit_shield_added", 0)) + cs_gain
				var th_dmg: int = _apply_thorns_reflect(actor, target, int(calc["final_damage"]))
				if th_dmg > 0:
					result["thorns_damage"] = int(result.get("thorns_damage", 0)) + th_dmg

				var rxn_atk: Dictionary = _resolve_elemental_reaction(actor, target, atk_elem, int(calc["final_damage"]))
				if not rxn_atk.is_empty():
					result["elemental_reaction"] = rxn_atk
				if int(target.get("hp", 0)) > 0:
					var br_atk: Dictionary = _apply_barrier_shred(actor, target, atk_elem, int(rxn_atk.get("shield_break_bonus", 0)))
					if not br_atk.is_empty():
						result["barrier_break"] = br_atk
						if bool(br_atk.get("interrupted_charge", false)):
							result["charge_interrupted"] = {"interrupted": true, "damage": int(br_atk.get("interrupt_damage", 0))}

				var on_hit: Variant = actor.get("on_hit_status", null)
				if typeof(on_hit) == TYPE_DICTIONARY and int(target.get("hp", 0)) > 0:
					var on_hit_dict: Dictionary = on_hit
					if rng.randf() <= float(on_hit_dict.get("chance", 0.0)):
						var st_a: Dictionary = status_system.apply_status(target, str(on_hit_dict.get("id", "")), int(on_hit_dict.get("stacks", 1)), -1, float(actor.get("atk", 1)))
						result["status_applied"] = st_a
						if (bool(st_a.get("upgraded_to_freeze", false)) or str(st_a.get("status_id", "")) == "freeze") and str(target.get("charge_state", "")) == "charging":
							result["charge_interrupted"] = _interrupt_charging_target(target)

				# 速度疾速連擊（Headless 共用：固定主塔與隨機秘境皆生效，不遞迴連擊）
				if int(target.get("hp", 0)) > 0 and int(actor.get("hp", 0)) > 0:
					var ds_chance: float = get_double_strike_chance(actor, target)
					if ds_chance > 0.0 and rng.randf() < ds_chance:
						var ds_mult: float = float(dmg_cfg.get("speed_double_strike_damage_mult", 0.55))
						var ds_crit: bool = _roll_crit(actor, target)
						var ds_calc: Dictionary = calculate_damage(actor, target, atk_elem, ds_mult, ds_crit, bool(target.get("is_guarding", false)))
						var ds_hit: Dictionary = status_system.apply_damage_with_shield(target, int(ds_calc["final_damage"]))
						var ds_ls: Dictionary = _apply_lifesteal(actor, atk_elem, int(ds_hit.get("hp_damage", 0)))
						var ds_cs: int = _apply_crit_shield(actor, ds_crit)
						if ds_cs > 0:
							result["crit_shield_added"] = int(result.get("crit_shield_added", 0)) + ds_cs
						var ds_th: int = _apply_thorns_reflect(actor, target, int(ds_calc["final_damage"]))
						if ds_th > 0:
							result["thorns_damage"] = int(result.get("thorns_damage", 0)) + ds_th
						result["double_strike"] = {
							"chance": ds_chance,
							"damage": ds_calc,
							"hit": ds_hit,
							"lifesteal_healed": int(ds_ls["healed"]),
							"lifesteal_type": str(ds_ls["type"])
						}

		"skill":
			var skill_id: String = str(action.get("skill_id", ""))
			var skill_def: Dictionary = skills_by_id.get(skill_id, {})
			if skill_def.is_empty():
				return {"ok": false, "consumes_turn": false, "error": "unknown_skill"}
			var cds: Dictionary = actor.get("cooldowns", {})
			if int(cds.get(skill_id, 0)) > 0:
				return {"ok": false, "consumes_turn": false, "error": "skill_on_cooldown"}
			var sk_lv: int = int((actor.get("skill_levels", {}) as Dictionary).get(skill_id, 1))
			var eff_sk: Dictionary = CombatEngine.get_effective_skill_stats(skill_def, sk_lv, combat_balance)
			var mp_cost: int = CombatEngine.get_actor_skill_mp_cost(skill_def, actor, combat_balance)
			if int(actor.get("mp", 0)) < mp_cost:
				return {"ok": false, "consumes_turn": false, "error": "insufficient_mp"}

			actor["mp"] = int(actor.get("mp", 0)) - mp_cost
			result["mp_spent"] = mp_cost
			var cd_val: int = int(skill_def.get("cooldown", 0))
			if cd_val > 0:
				cds[skill_id] = cd_val
				actor["cooldowns"] = cds

			var target_mode: String = str(skill_def.get("target", "enemy"))
			var status_info: Variant = skill_def.get("apply_status", null)
			result["skill_element"] = str(skill_def.get("element", "physical"))
			result["skill_level"] = int(eff_sk["level"])
			if target_mode == "self":
				var heal_amt: int = int(eff_sk["heal_hp"])
				if heal_amt > 0:
					var hp_before: int = int(actor.get("hp", 0))
					var max_hp_v: int = int(actor.get("max_hp", 120))
					actor["hp"] = min(max_hp_v, hp_before + heal_amt)
					result["restored_hp"] = int(actor["hp"]) - hp_before
				var shield_amt: int = int(eff_sk["shield_amount"])
				if typeof(status_info) == TYPE_DICTIONARY:
					var st: Dictionary = status_info
					result["status_applied"] = status_system.apply_status(actor, str(st.get("id", "")), int(st.get("stacks", 1)), -1, float(actor.get("atk", 1)), shield_amt)
				elif shield_amt > 0:
					actor["shield"] = int(actor.get("shield", 0)) + shield_amt
				result["shield_added"] = shield_amt
			else:
				var skill_must_hit: bool = bool(skill_def.get("cannot_be_dodged", false))
				if not skill_must_hit and _roll_dodge(target, actor):
					result["dodged"] = true
					result["damage"] = {"final_damage": 0, "is_crit": false, "dodged": true, "matchup_multiplier": 1.0}
					result["hit"] = {"hp_damage": 0, "absorbed": 0, "dodged": true}
					var dc_sk: Dictionary = _apply_dodge_counter(target, actor)
					if not dc_sk.is_empty():
						result["dodge_counter"] = dc_sk
				else:
					var s_elem: String = str(skill_def.get("element", "physical"))
					var s_mult: float = float(eff_sk["damage_multiplier"])
					var bonus_vs: Variant = skill_def.get("bonus_vs_status", null)
					if typeof(bonus_vs) == TYPE_DICTIONARY:
						var bv_dict: Dictionary = bonus_vs
						var req_st: String = str(bv_dict.get("id", ""))
						if not req_st.is_empty() and status_system.has_status(target, req_st):
							s_mult += float(bv_dict.get("extra_multiplier", 0.0))
							result["bonus_vs_status_triggered"] = req_st
					var bonus_any: float = float(skill_def.get("bonus_vs_any_debuff", 0.0))
					if bonus_any > 0.0 and _has_any_debuff(target):
						s_mult += bonus_any
						result["bonus_vs_status_triggered"] = "any_debuff"

					var extra_crit: float = float(skill_def.get("extra_crit_chance", 0.0))
					var bonus_ls_ratio: float = float(skill_def.get("bonus_lifesteal", 0.0))
					var hit_count: int = int(eff_sk.get("hits", 1))
					var total_final_dmg: int = 0
					var total_hp_dmg: int = 0
					var total_absorbed: int = 0
					var any_crit: bool = false
					var hits_landed: int = 0
					var last_calc: Dictionary = {}
					var per_hit_dmgs: Array[int] = []

					for _hi in range(hit_count):
						if int(target.get("hp", 0)) <= 0:
							break
						var s_crit: bool = _roll_crit(actor, target, extra_crit)
						if s_crit:
							any_crit = true
						var s_calc: Dictionary = calculate_damage(actor, target, s_elem, s_mult, s_crit, bool(target.get("is_guarding", false)))
						var s_hit: Dictionary = status_system.apply_damage_with_shield(target, int(s_calc["final_damage"]))
						hits_landed += 1
						last_calc = s_calc
						var this_dmg: int = int(s_calc["final_damage"])
						var this_hp_dmg: int = int(s_hit.get("hp_damage", 0))
						total_final_dmg += this_dmg
						total_hp_dmg += this_hp_dmg
						total_absorbed += int(s_hit.get("absorbed", 0))
						per_hit_dmgs.append(this_dmg)

						var s_ls: Dictionary = _apply_lifesteal(actor, s_elem, this_hp_dmg, bonus_ls_ratio)
						if int(s_ls["healed"]) > 0:
							result["lifesteal_healed"] = int(result.get("lifesteal_healed", 0)) + int(s_ls["healed"])
							result["lifesteal_type"] = str(s_ls["type"])
						var s_cs: int = _apply_crit_shield(actor, s_crit)
						if s_cs > 0:
							result["crit_shield_added"] = int(result.get("crit_shield_added", 0)) + s_cs
						var s_th: int = _apply_thorns_reflect(actor, target, this_dmg)
						if s_th > 0:
							result["thorns_damage"] = int(result.get("thorns_damage", 0)) + s_th

					var agg_calc: Dictionary = last_calc.duplicate(true)
					agg_calc["final_damage"] = total_final_dmg
					agg_calc["is_crit"] = any_crit
					result["damage"] = agg_calc
					result["hit"] = {"hp_damage": total_hp_dmg, "absorbed": total_absorbed}
					result["hits_landed"] = hits_landed
					result["per_hit_damages"] = per_hit_dmgs

					var on_hit_sh: int = int(eff_sk.get("shield_on_hit", 0))
					if on_hit_sh > 0 and int(actor.get("hp", 0)) > 0:
						actor["shield"] = int(actor.get("shield", 0)) + on_hit_sh
						result["skill_shield_added"] = on_hit_sh

					# 先結算跨元素反應（避免剛掛上的新異常立刻自我抵銷），再削元素護盾，最後附加技能本身異常
					var skill_st_id: String = str((status_info as Dictionary).get("id", "")) if typeof(status_info) == TYPE_DICTIONARY else ""
					var rxn_sk: Dictionary = _resolve_elemental_reaction(actor, target, s_elem, total_final_dmg, skill_st_id)
					if not rxn_sk.is_empty():
						result["elemental_reaction"] = rxn_sk
					if int(target.get("hp", 0)) > 0:
						var br_sk: Dictionary = _apply_barrier_shred(actor, target, s_elem, int(rxn_sk.get("shield_break_bonus", 0)))
						if not br_sk.is_empty():
							result["barrier_break"] = br_sk
							if bool(br_sk.get("interrupted_charge", false)):
								result["charge_interrupted"] = {"interrupted": true, "damage": int(br_sk.get("interrupt_damage", 0))}

					if typeof(status_info) == TYPE_DICTIONARY and int(target.get("hp", 0)) > 0:
						var st_enemy: Dictionary = status_info
						if rng.randf() <= float(st_enemy.get("chance", 1.0)):
							var st_res_sk: Dictionary = status_system.apply_status(target, str(st_enemy.get("id", "")), int(st_enemy.get("stacks", 1)), -1, float(actor.get("atk", 1)))
							result["status_applied"] = st_res_sk
							if (bool(st_res_sk.get("upgraded_to_freeze", false)) or str(st_res_sk.get("status_id", "")) == "freeze") and str(target.get("charge_state", "")) == "charging":
								result["charge_interrupted"] = _interrupt_charging_target(target)

		"defend":
			actor["is_guarding"] = true
			var def_mp: int = int(dmg_cfg.get("defend_mp_recovery", 8))
			actor["mp"] = min(int(actor.get("max_mp", 50)), int(actor.get("mp", 0)) + def_mp)
			result["mp_recovered"] = def_mp
			var def_sh: int = max(0, int(actor.get("shield_on_defend", 0)))
			if def_sh > 0:
				actor["shield"] = int(actor.get("shield", 0)) + def_sh
				result["defend_shield_added"] = def_sh

		"item":
			var item_id: String = str(action.get("item_id", ""))
			var item_def: Dictionary = items_by_id.get(item_id, {})
			if item_def.is_empty():
				return {"ok": false, "consumes_turn": false, "error": "unknown_item"}
			var effects: Dictionary = item_def.get("effects", {})
			var restore_hp: int = int(effects.get("restore_hp", 0))
			var restore_mp: int = int(effects.get("restore_mp", 0))
			if restore_hp > 0:
				actor["hp"] = min(int(actor.get("max_hp", 120)), int(actor.get("hp", 0)) + restore_hp)
			if restore_mp > 0:
				actor["mp"] = min(int(actor.get("max_mp", 50)), int(actor.get("mp", 0)) + restore_mp)
			result["consumes_turn"] = bool(turn_rules.get("item_uses_turn", true))
			result["item_id"] = item_id
			result["restored_hp"] = restore_hp
			result["restored_mp"] = restore_mp

		_:
			return {"ok": false, "consumes_turn": false, "error": "unsupported_action"}

	if bool(result.get("consumes_turn", true)):
		var cast_skill_id: String = str(action.get("skill_id", "")) if action_type == "skill" else ""
		tick_cooldowns(actor, cast_skill_id)
		result["end_tick"] = status_system.tick_turn_end(actor)
		if int(actor.get("broken_vuln_turns", 0)) > 0:
			actor["broken_vuln_turns"] = int(actor.get("broken_vuln_turns", 0)) - 1
		# 回合結束回血／回魔（角色仍存活時生效；血債血償核心關閉自然回血）
		if int(actor.get("hp", 0)) > 0:
			var hp_regen: int = 0 if bool(actor.get("disable_hp_regen", false)) else max(0, int(actor.get("hp_regen_per_turn", 0)))
			if hp_regen > 0:
				var hp_b: int = int(actor.get("hp", 0))
				var max_h: int = int(actor.get("max_hp", 120))
				actor["hp"] = min(max_h, hp_b + hp_regen)
				result["regen_hp"] = int(actor["hp"]) - hp_b
			var mp_regen: int = max(0, int(actor.get("mp_regen_per_turn", 0)))
			if mp_regen > 0:
				var mp_b: int = int(actor.get("mp", 0))
				var max_m: int = int(actor.get("max_mp", 50))
				actor["mp"] = min(max_m, mp_b + mp_regen)
				result["regen_mp"] = int(actor["mp"]) - mp_b
		result["target_defeated"] = int(target.get("hp", 0)) <= 0

	return result


## 開戰時套用遺物效果（首回合護盾、開戰回魔）。
func apply_battle_start_relics(actor: Dictionary) -> Dictionary:
	var shield_gain: int = max(0, int(actor.get("first_turn_shield", 0)))
	var mp_gain: int = max(0, int(actor.get("start_mp_bonus", 0)))
	if shield_gain > 0:
		actor["shield"] = int(actor.get("shield", 0)) + shield_gain
	if mp_gain > 0:
		actor["mp"] = min(int(actor.get("max_mp", 50)), int(actor.get("mp", 0)) + mp_gain)
	return {"shield_added": shield_gain, "mp_recovered": mp_gain}


## 計算速度「疾速連擊」機率（無頭共用：供 CombatEngine、屬性面板與戰報統一使用）。
static func compute_double_strike_chance(actor_speed: int, target_speed: int, p_combat_balance: Dictionary = {}) -> float:
	var dmg_cfg: Dictionary = p_combat_balance.get("damage", {})
	var base_spd: int = int(dmg_cfg.get("speed_double_strike_base_speed", 10))
	var per_pt: float = float(dmg_cfg.get("speed_double_strike_per_point", 0.015))
	var adv_pt: float = float(dmg_cfg.get("speed_double_strike_adv_per_point", 0.01))
	var max_chance: float = float(dmg_cfg.get("speed_double_strike_max_chance", 0.45))
	var raw: float = float(max(0, actor_speed - base_spd)) * per_pt + float(max(0, actor_speed - target_speed)) * adv_pt
	return clampf(raw, 0.0, max_chance)


func get_double_strike_chance(actor: Dictionary, target: Dictionary = {}) -> float:
	var actor_spd: int = int(actor.get("speed", 10))
	var target_spd: int = int(target.get("speed", actor_spd)) if not target.is_empty() else actor_spd
	var base_ch: float = CombatEngine.compute_double_strike_chance(actor_spd, target_spd, combat_balance)
	var extra_ch: float = maxf(0.0, float(actor.get("double_strike_bonus", 0.0)))
	if extra_ch <= 0.0:
		return base_ch
	return clampf(base_ch + extra_ch, 0.0, 0.65)


## 檢查並觸發主塔頭目半血第二階段機制（每場戰鬥僅觸發一次；支援護盾、回血、攻防暴率強化、屬性轉換與異常反擊）。
func check_and_trigger_boss_phase2(boss_unit: Dictionary, target_unit: Dictionary = {}) -> Dictionary:
	if bool(boss_unit.get("phase2_triggered", false)) or int(boss_unit.get("hp", 0)) <= 0:
		return {"triggered": false}
	var p2_cfg: Dictionary = boss_unit.get("phase2", {})
	if p2_cfg.is_empty():
		var def_d: Variant = boss_unit.get("_def", {})
		if typeof(def_d) == TYPE_DICTIONARY:
			p2_cfg = (def_d as Dictionary).get("phase2", {})
	if p2_cfg.is_empty():
		return {"triggered": false}
	var max_hp: int = max(1, int(boss_unit.get("max_hp", 1)))
	var cur_hp: int = int(boss_unit.get("hp", 0))
	var threshold: float = float(p2_cfg.get("hp_threshold", 0.50))
	if float(cur_hp) / float(max_hp) > threshold:
		return {"triggered": false}

	boss_unit["phase2_triggered"] = true

	var shield_add: int = max(0, int(p2_cfg.get("shield_add", 0)))
	if shield_add > 0:
		boss_unit["shield"] = int(boss_unit.get("shield", 0)) + shield_add

	var healed_hp: int = 0
	var heal_ratio: float = float(p2_cfg.get("heal_ratio", 0.0))
	if heal_ratio > 0.0:
		var heal_amt: int = max(1, int(round(float(max_hp) * heal_ratio)))
		var hp_before: int = int(boss_unit.get("hp", 0))
		boss_unit["hp"] = min(max_hp, hp_before + heal_amt)
		healed_hp = int(boss_unit["hp"]) - hp_before

	var atk_mult: float = float(p2_cfg.get("atk_mult", 1.0))
	if atk_mult > 0.0 and not is_equal_approx(atk_mult, 1.0):
		boss_unit["atk"] = max(1, int(round(float(boss_unit.get("atk", 10)) * atk_mult)))

	var def_mult: float = float(p2_cfg.get("def_mult", 1.0))
	if def_mult > 0.0 and not is_equal_approx(def_mult, 1.0):
		boss_unit["def"] = max(0, int(round(float(boss_unit.get("def", 0)) * def_mult)))

	var crit_bonus: float = float(p2_cfg.get("crit_bonus", 0.0))
	if crit_bonus > 0.0:
		boss_unit["crit_chance_bonus"] = float(boss_unit.get("crit_chance_bonus", 0.0)) + crit_bonus
		var dmg_cfg: Dictionary = combat_balance.get("damage", {})
		var base_c: float = float(boss_unit.get("base_crit_chance", float(dmg_cfg.get("base_crit_chance", 0.05))))
		var inc_c: float = float(boss_unit.get("crit_chance_increased_ratio", 0.0))
		var max_c: float = float(dmg_cfg.get("max_crit_chance", 0.85))
		boss_unit["total_crit_chance"] = clampf(base_c * (1.0 + inc_c) + float(boss_unit["crit_chance_bonus"]), 0.0, max_c)

	var elem_shift: String = str(p2_cfg.get("element_shift", ""))
	var element_shifted: bool = false
	if not elem_shift.is_empty():
		boss_unit["element"] = elem_shift
		boss_unit["barrier_element"] = elem_shift
		element_shifted = true
		var res_map: Dictionary = (boss_unit.get("resistances", {}) as Dictionary).duplicate(true)
		res_map[elem_shift] = maxf(float(res_map.get(elem_shift, 0.0)), 0.40)
		var shift_elem_def: Dictionary = elements_by_id.get(elem_shift, {})
		for weak_v: Variant in shift_elem_def.get("weak_to", []):
			res_map[str(weak_v)] = minf(float(res_map.get(str(weak_v), 0.0)), -0.15)
		boss_unit["resistances"] = res_map

	var barrier_restored: int = max(0, int(p2_cfg.get("barrier_restore", 0)))
	if barrier_restored > 0:
		var new_bmax: int = max(int(boss_unit.get("barrier_max", 0)), barrier_restored)
		boss_unit["barrier_max"] = new_bmax
		boss_unit["barrier_points"] = barrier_restored

	var status_applied: Dictionary = {}
	var st_cfg: Variant = p2_cfg.get("apply_status_to_player", null)
	if typeof(st_cfg) == TYPE_DICTIONARY and not target_unit.is_empty() and int(target_unit.get("hp", 0)) > 0:
		var st_d: Dictionary = st_cfg
		var st_id: String = str(st_d.get("id", ""))
		if not st_id.is_empty():
			status_applied = status_system.apply_status(target_unit, st_id, int(st_d.get("stacks", 1)), -1, float(boss_unit.get("atk", 10)))

	return {
		"triggered": true,
		"title_zh": str(p2_cfg.get("title_zh", "第二階段")),
		"desc_zh": str(p2_cfg.get("desc_zh", "")),
		"shield_added": shield_add,
		"healed_hp": healed_hp,
		"atk_after": int(boss_unit.get("atk", 10)),
		"def_after": int(boss_unit.get("def", 0)),
		"crit_bonus": crit_bonus,
		"element_shifted": element_shifted,
		"element_after": str(boss_unit.get("element", "physical")),
		"barrier_restored": barrier_restored,
		"status_applied": status_applied,
		"vfx_element": str(p2_cfg.get("vfx_element", boss_unit.get("element", "fire")))
	}


func _roll_dodge(defender: Dictionary, attacker: Dictionary = {}) -> bool:
	if not attacker.is_empty() and bool(attacker.get("cannot_be_dodged", false)):
		return false
	var dmg_cfg: Dictionary = combat_balance.get("damage", {})
	var max_dodge: float = float(dmg_cfg.get("max_dodge_chance", 0.60))
	var dodge_chance: float = clampf(float(defender.get("dodge_chance", 0.0)), 0.0, max_dodge)
	if dodge_chance <= 0.0:
		return false
	return rng.randf() < dodge_chance


func _apply_crit_shield(actor: Dictionary, is_crit: bool) -> int:
	if not is_crit or int(actor.get("hp", 0)) <= 0:
		return 0
	var gain: int = max(0, int(actor.get("crit_shield_gain", 0)))
	if gain <= 0:
		return 0
	actor["shield"] = int(actor.get("shield", 0)) + gain
	return gain


func _apply_thorns_reflect(attacker: Dictionary, defender: Dictionary, raw_hit_dmg: int) -> int:
	if raw_hit_dmg <= 0 or int(attacker.get("hp", 0)) <= 0:
		return 0
	var ratio: float = clampf(float(defender.get("thorns_reflect_ratio", 0.0)), 0.0, 1.0)
	if ratio <= 0.0:
		return 0
	var refl: int = max(1, int(round(float(raw_hit_dmg) * ratio)))
	status_system.apply_damage_with_shield(attacker, refl)
	return refl


func _apply_dodge_counter(defender: Dictionary, attacker: Dictionary) -> Dictionary:
	if int(defender.get("hp", 0)) <= 0 or int(attacker.get("hp", 0)) <= 0:
		return {}
	var ratio: float = clampf(float(defender.get("dodge_counter_ratio", 0.0)), 0.0, 1.5)
	if ratio <= 0.0:
		return {}
	var def_elem: String = str(defender.get("attack_element", defender.get("element", "physical")))
	var dc_crit: bool = _roll_crit(defender, attacker)
	var dc_calc: Dictionary = calculate_damage(defender, attacker, def_elem, ratio, dc_crit, false)
	var dc_hit: Dictionary = status_system.apply_damage_with_shield(attacker, int(dc_calc["final_damage"]))
	var dc_ls: Dictionary = _apply_lifesteal(defender, def_elem, int(dc_hit.get("hp_damage", 0)))
	var dc_cs: int = _apply_crit_shield(defender, dc_crit)
	return {
		"ratio": ratio,
		"damage": dc_calc,
		"hit": dc_hit,
		"lifesteal_healed": int(dc_ls["healed"]),
		"lifesteal_type": str(dc_ls["type"]),
		"crit_shield_added": dc_cs
	}


func _apply_lifesteal(actor: Dictionary, attack_element: String, hp_damage: int, extra_ratio: float = 0.0) -> Dictionary:
	if hp_damage <= 0 or int(actor.get("hp", 0)) <= 0:
		return {"healed": 0, "type": ""}
	var dmg_cfg: Dictionary = combat_balance.get("damage", {})
	var max_ls: float = float(dmg_cfg.get("max_lifesteal", 0.50))
	var is_phys: bool = (attack_element == "physical")
	var key: String = "physical_lifesteal" if is_phys else "elemental_lifesteal"
	var ratio: float = clampf(float(actor.get(key, 0.0)) + maxf(0.0, extra_ratio), 0.0, max_ls)
	if ratio <= 0.0:
		return {"healed": 0, "type": ""}
	var raw_heal: int = max(1, int(round(float(hp_damage) * ratio)))
	var before: int = int(actor.get("hp", 0))
	var max_hp_v: int = int(actor.get("max_hp", 120))
	actor["hp"] = min(max_hp_v, before + raw_heal)
	return {"healed": int(actor["hp"]) - before, "type": "physical" if is_phys else "elemental"}


func _roll_crit(actor: Dictionary, target: Dictionary = {}, extra_flat_crit: float = 0.0) -> bool:
	if bool(actor.get("disable_crit", false)):
		return false
	var dmg_cfg: Dictionary = combat_balance.get("damage", {})
	var default_crit: float = float(dmg_cfg.get("base_crit_chance", 0.05))
	var base_crit: float = float(actor.get("base_crit_chance", default_crit))
	var inc_ratio: float = float(actor.get("crit_chance_increased_ratio", 0.0))
	var flat_bonus: float = float(actor.get("crit_chance_bonus", 0.0)) + extra_flat_crit
	if not target.is_empty() and status_system.has_status(target, "burn"):
		flat_bonus += float(actor.get("crit_vs_burn_bonus", 0.0))
	var max_crit: float = float(dmg_cfg.get("max_crit_chance", 0.85))
	# 相對暴擊公式：基本暴擊率 + 基本暴擊率 × 增加% + 固定加成
	var crit_chance: float = clampf(base_crit * (1.0 + inc_ratio) + flat_bonus, 0.0, max_crit)
	return rng.randf() < crit_chance


## 無頭預估單次行動（普攻或技能）的非暴擊／暴擊傷害、回復／護盾、元素反應與削盾值，供主塔戰鬥按鈕即時預覽共用。
func preview_action_damage(attacker: Dictionary, defender: Dictionary, action: Dictionary) -> Dictionary:
	var atype: String = str(action.get("type", "attack"))
	if atype == "attack":
		var atk_elem: String = str(attacker.get("attack_element", attacker.get("element", "physical")))
		var calc: Dictionary = calculate_damage(attacker, defender, atk_elem, 1.0, false, bool(defender.get("is_guarding", false)))
		var crit_calc: Dictionary = calculate_damage(attacker, defender, atk_elem, 1.0, true, bool(defender.get("is_guarding", false)))
		var rxn_prev: Dictionary = preview_elemental_reaction(atk_elem, defender, "")
		var shred_v: int = _get_barrier_shred_amount(attacker, defender, atk_elem, int(rxn_prev.get("shield_break_bonus", 0)))
		return {
			"kind": "damage",
			"hits": 1,
			"per_hit": int(calc["final_damage"]),
			"total": int(calc["final_damage"]),
			"crit_total": int(crit_calc["final_damage"]),
			"matchup_multiplier": float(calc["matchup_multiplier"]),
			"bonus_triggered": false,
			"reaction": rxn_prev,
			"barrier_shred": shred_v
		}
	if atype == "skill":
		var sid: String = str(action.get("skill_id", ""))
		var sk: Dictionary = skills_by_id.get(sid, {})
		if sk.is_empty():
			return {"kind": "none"}
		var sk_lv: int = int((attacker.get("skill_levels", {}) as Dictionary).get(sid, 1))
		var eff: Dictionary = CombatEngine.get_effective_skill_stats(sk, sk_lv, combat_balance)
		if str(sk.get("target", "enemy")) == "self":
			var heal_v: int = int(eff.get("heal_hp", 0))
			if heal_v > 0 and bool(attacker.get("disable_hp_regen", false)):
				heal_v = 0
			return {
				"kind": "support",
				"heal_hp": heal_v,
				"shield_amount": int(eff.get("shield_amount", 0))
			}
		var mult: float = float(eff.get("damage_multiplier", 1.0))
		var bonus_triggered: bool = false
		var bonus_cfg: Variant = sk.get("bonus_vs_status", null)
		if typeof(bonus_cfg) == TYPE_DICTIONARY:
			var bdict: Dictionary = bonus_cfg
			var need_st: String = str(bdict.get("status_id", ""))
			if not need_st.is_empty() and status_system.has_status(defender, need_st):
				mult += float(bdict.get("extra_multiplier", 0.0))
				bonus_triggered = true
		var any_debuff_bonus: float = float(sk.get("bonus_vs_any_debuff", 0.0))
		if any_debuff_bonus > 0.0 and _has_any_debuff(defender):
			mult += any_debuff_bonus
			bonus_triggered = true
		var sk_elem: String = str(sk.get("element", "physical"))
		var hits: int = max(1, int(eff.get("hits", 1)))
		var calc_s: Dictionary = calculate_damage(attacker, defender, sk_elem, mult, false, bool(defender.get("is_guarding", false)))
		var crit_s: Dictionary = calculate_damage(attacker, defender, sk_elem, mult, true, bool(defender.get("is_guarding", false)))
		var ap_raw: Variant = sk.get("apply_status", null)
		var ap_st: String = str((ap_raw as Dictionary).get("id", "")) if typeof(ap_raw) == TYPE_DICTIONARY else ""
		var rxn_s: Dictionary = preview_elemental_reaction(sk_elem, defender, ap_st)
		var shred_s: int = _get_barrier_shred_amount(attacker, defender, sk_elem, int(rxn_s.get("shield_break_bonus", 0)))
		return {
			"kind": "damage",
			"hits": hits,
			"per_hit": int(calc_s["final_damage"]),
			"total": int(calc_s["final_damage"]) * hits,
			"crit_total": int(crit_s["final_damage"]) * hits,
			"matchup_multiplier": float(calc_s["matchup_multiplier"]),
			"bonus_triggered": bonus_triggered,
			"shield_on_hit": int(eff.get("shield_on_hit", 0)),
			"reaction": rxn_s,
			"barrier_shred": shred_s
		}
	return {"kind": "none"}


## 固定主塔弱怪一鍵清掃無頭模擬（禁頭目；嚴格要求勇者攻擊 > 敵方防禦破防，且在確定性承傷後仍可承受傷害扣除並存活）。
func simulate_quick_sweep(
	hero_unit: Dictionary,
	enemy_unit: Dictionary,
	mode: String = "tower",
	max_turns: int = 40,
	min_hp_ratio: float = 0.0
) -> Dictionary:
	var e_def: Dictionary = enemy_unit.get("_def", {})
	var hero_atk: int = int(hero_unit.get("atk", 0))
	var hero_def: int = int(hero_unit.get("def", 0))
	var enemy_atk: int = int(enemy_unit.get("atk", 0))
	var enemy_def: int = int(enemy_unit.get("def", 0))
	var enemy_pierces_hero: bool = (hero_def < enemy_atk)
	if bool(enemy_unit.get("is_boss", false)) or bool(e_def.get("is_boss", false)):
		return {
			"eligible": false, "can_win": false, "reason": "boss",
			"hero_atk": hero_atk, "enemy_def": enemy_def, "hero_def": hero_def, "enemy_atk": enemy_atk,
			"enemy_pierces_hero": enemy_pierces_hero
		}
	# 條件 1：我方攻擊必須嚴格大於敵方防禦（無法破防者不可清掃）
	if hero_atk <= enemy_def:
		return {
			"eligible": false, "can_win": false, "turns": 0,
			"remaining_hp": int(hero_unit.get("hp", 0)), "remaining_mp": int(hero_unit.get("mp", 0)),
			"hp_cost": 0, "hp_ratio": 0.0, "reason": "cannot_pierce_def",
			"hero_atk": hero_atk, "enemy_def": enemy_def, "hero_def": hero_def, "enemy_atk": enemy_atk,
			"enemy_pierces_hero": enemy_pierces_hero
		}
	var orig_hp: int = max(1, int(hero_unit.get("hp", 1)))
	var max_hp: int = max(1, int(hero_unit.get("max_hp", orig_hp)))
	var h_copy: Dictionary = hero_unit.duplicate(true)
	var e_copy: Dictionary = enemy_unit.duplicate(true)
	# 確定性保守模擬：固定種子，且讓勇者不依賴運氣暴擊與閃避（敵方則照常計算），確保玩家實戰絕不因清掃暴斃
	h_copy["disable_crit"] = true
	h_copy["dodge_chance"] = 0.0
	var sim_rng := RandomNumberGenerator.new()
	sim_rng.seed = 424242
	var sim_eng := CombatEngine.new(_elements_raw, _statuses_by_id, combat_balance, skills_by_id, items_by_id, sim_rng)
	sim_eng.apply_battle_start_relics(h_copy)
	var turns: int = 0
	for _t in range(max(1, max_turns)):
		turns += 1
		sim_eng.execute_action(h_copy, e_copy, {"type": "attack"}, mode)
		if int(e_copy.get("hp", 0)) <= 0 or int(h_copy.get("hp", 0)) <= 0:
			break
		var e_act: Dictionary = sim_eng.decide_enemy_action(e_copy, mode)
		sim_eng.execute_action(e_copy, h_copy, e_act, mode)
		if int(e_copy.get("hp", 0)) <= 0 or int(h_copy.get("hp", 0)) <= 0:
			break
	var rem_hp: int = max(0, int(h_copy.get("hp", 0)))
	var rem_mp: int = clampi(int(h_copy.get("mp", int(hero_unit.get("mp", 0)))), 0, int(h_copy.get("max_mp", 50)))
	var can_win: bool = (int(e_copy.get("hp", 0)) <= 0 and rem_hp >= 1)
	var hp_ratio: float = float(rem_hp) / float(max_hp)
	var hp_cost: int = max(0, orig_hp - rem_hp)
	# 條件 2：血量必須能承受全部傷害扣除並存活（若傳入額外安全比例門檻亦一併檢查）
	var can_survive: bool = can_win and (hp_cost < orig_hp) and (rem_hp >= 1)
	var eligible: bool = can_survive and (min_hp_ratio <= 0.0 or hp_ratio >= min_hp_ratio)
	var reason: String = "ok"
	if not can_win:
		reason = "cannot_survive_damage" if enemy_pierces_hero else "cannot_win_basic"
	elif not eligible:
		reason = "hp_below_threshold"
	return {
		"eligible": eligible,
		"can_win": can_win,
		"turns": turns,
		"remaining_hp": rem_hp,
		"remaining_mp": rem_mp,
		"hp_cost": hp_cost,
		"hp_ratio": hp_ratio,
		"reason": reason,
		"hero_atk": hero_atk,
		"enemy_def": enemy_def,
		"hero_def": hero_def,
		"enemy_atk": enemy_atk,
		"enemy_pierces_hero": enemy_pierces_hero
	}


## 無頭預估敵方下一回合行動意圖（含冰凍／暈眩跳過、蓄力預告／釋放、元素護盾、未防禦／防禦預期來傷、異常機率與頭目半血二階血線預告）。
func preview_enemy_intent(enemy_unit: Dictionary, hero_unit: Dictionary) -> Dictionary:
	var e_def: Dictionary = enemy_unit.get("_def", {})
	var max_hp: int = max(1, int(enemy_unit.get("max_hp", 1)))
	var p2_raw: Variant = e_def.get("phase2", null)
	var p2_pending: bool = (typeof(p2_raw) == TYPE_DICTIONARY and not bool(enemy_unit.get("phase2_triggered", false)))
	var p2_title: String = str((p2_raw as Dictionary).get("title_zh", "二階狂暴")) if p2_pending else ""
	var p2_thr: int = int(floor(float(max_hp) * float((p2_raw as Dictionary).get("hp_ratio_threshold", 0.50)))) if p2_pending else 0

	var on_hit_raw: Variant = enemy_unit.get("on_hit_status", e_def.get("on_hit_status", null))
	var st_id: String = ""
	var st_chance: float = 0.0
	if typeof(on_hit_raw) == TYPE_DICTIONARY:
		var oh_d: Dictionary = on_hit_raw
		st_id = str(oh_d.get("id", oh_d.get("status_id", "")))
		st_chance = clampf(float(oh_d.get("chance", 0.0)), 0.0, 1.0)

	var bar_pts: int = max(0, int(enemy_unit.get("barrier_points", 0)))
	var bar_max: int = max(0, int(enemy_unit.get("barrier_max", 0)))
	var bar_elem: String = str(enemy_unit.get("barrier_element", enemy_unit.get("element", "wood")))
	var vuln_t: int = max(0, int(enemy_unit.get("broken_vuln_turns", 0)))
	var cs: Dictionary = _get_enemy_charge_skill(enemy_unit)
	var chg_name: String = str(cs.get("name_zh", "蓄力重擊")) if not cs.is_empty() else ""
	var chg_elem: String = str(enemy_unit.get("element", cs.get("element", "physical")))

	if int(enemy_unit.get("stunned_turns", 0)) > 0:
		return {
			"frozen": false,
			"stunned": true,
			"intent_type": "stunned",
			"expected_damage": 0,
			"guard_damage": 0,
			"crit_damage": 0,
			"crit_chance": 0.0,
			"status_id": st_id,
			"status_chance": st_chance,
			"charge_name": chg_name,
			"charge_element": chg_elem,
			"barrier_points": bar_pts,
			"barrier_max": bar_max,
			"barrier_element": bar_elem,
			"broken_vuln_turns": vuln_t,
			"phase2_pending": p2_pending,
			"phase2_title": p2_title,
			"phase2_hp_threshold": p2_thr
		}

	if status_system.has_status(enemy_unit, "freeze"):
		return {
			"frozen": true,
			"stunned": false,
			"intent_type": "frozen",
			"expected_damage": 0,
			"guard_damage": 0,
			"crit_damage": 0,
			"crit_chance": 0.0,
			"status_id": st_id,
			"status_chance": st_chance,
			"charge_name": chg_name,
			"charge_element": chg_elem,
			"barrier_points": bar_pts,
			"barrier_max": bar_max,
			"barrier_element": bar_elem,
			"broken_vuln_turns": vuln_t,
			"phase2_pending": p2_pending,
			"phase2_title": p2_title,
			"phase2_hp_threshold": p2_thr
		}

	var next_act: Dictionary = decide_enemy_action(enemy_unit, "tower")
	var intent_type: String = str(next_act.get("type", "attack"))
	if intent_type == "charge_prepare":
		return {
			"frozen": false,
			"stunned": false,
			"intent_type": "charge_prepare",
			"expected_damage": 0,
			"guard_damage": 0,
			"crit_damage": 0,
			"crit_chance": float(enemy_unit.get("total_crit_chance", 0.05)),
			"status_id": st_id,
			"status_chance": st_chance,
			"charge_name": chg_name,
			"charge_element": chg_elem,
			"barrier_points": bar_pts,
			"barrier_max": bar_max,
			"barrier_element": bar_elem,
			"broken_vuln_turns": vuln_t,
			"phase2_pending": p2_pending,
			"phase2_title": p2_title,
			"phase2_hp_threshold": p2_thr
		}

	var is_charge_rel: bool = (intent_type == "charge_release")
	var atk_elem: String = chg_elem if is_charge_rel else str(enemy_unit.get("attack_element", enemy_unit.get("element", "physical")))
	var atk_mult: float = float(cs.get("damage_mult", float(tactical_cfg.get("charge_default_damage_mult", 1.85)))) if is_charge_rel else 1.0
	var normal_calc: Dictionary = calculate_damage(enemy_unit, hero_unit, atk_elem, atk_mult, false, false)
	var guard_calc: Dictionary = calculate_damage(enemy_unit, hero_unit, atk_elem, atk_mult, false, true)
	var crit_calc: Dictionary = calculate_damage(enemy_unit, hero_unit, atk_elem, atk_mult, true, false)
	return {
		"frozen": false,
		"stunned": false,
		"intent_type": intent_type,
		"expected_damage": int(normal_calc["final_damage"]),
		"guard_damage": int(guard_calc["final_damage"]),
		"crit_damage": int(crit_calc["final_damage"]),
		"crit_chance": float(enemy_unit.get("total_crit_chance", 0.05)),
		"status_id": st_id,
		"status_chance": st_chance,
		"charge_name": chg_name,
		"charge_element": chg_elem,
		"barrier_points": bar_pts,
		"barrier_max": bar_max,
		"barrier_element": bar_elem,
		"broken_vuln_turns": vuln_t,
		"phase2_pending": p2_pending,
		"phase2_title": p2_title,
		"phase2_hp_threshold": p2_thr
	}


## 無頭模擬整層弱怪順序清掃（跳過頭目、嚴守破防且由弱到強連續扣血後剩血 >= 1 存活）。
func simulate_floor_quick_sweep(
	hero_unit: Dictionary,
	candidates: Array,
	min_hp_ratio: float = 0.0
) -> Dictionary:
	var sortable: Array[Dictionary] = []
	for item_v: Variant in candidates:
		if typeof(item_v) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = item_v
		var e_unit: Dictionary = entry.get("enemy_unit", {})
		var e_def: Dictionary = e_unit.get("_def", {})
		if bool(e_unit.get("is_boss", false)) or bool(e_def.get("is_boss", false)):
			continue
		var power: int = max(1, int(e_unit.get("max_hp", 1))) * max(1, int(e_unit.get("atk", 1)))
		sortable.append({"entry": entry, "power": power})
	sortable.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["power"]) < int(b["power"]))

	var running_hero: Dictionary = hero_unit.duplicate(true)
	var orig_hp: int = max(1, int(running_hero.get("hp", 1)))
	var swept: Array[Dictionary] = []
	var total_hp_cost: int = 0
	for s: Dictionary in sortable:
		var entry: Dictionary = s["entry"]
		var e_unit: Dictionary = entry["enemy_unit"]
		var sim: Dictionary = simulate_quick_sweep(running_hero, e_unit, "tower", 40, min_hp_ratio)
		if bool(sim.get("eligible", false)):
			var hp_c: int = int(sim.get("hp_cost", 0))
			total_hp_cost += hp_c
			running_hero["hp"] = max(1, int(sim.get("remaining_hp", int(running_hero.get("hp", 1)))))
			running_hero["mp"] = int(sim.get("remaining_mp", int(running_hero.get("mp", 0))))
			swept.append({
				"id": str(entry.get("id", "")),
				"enemy_entry": entry.get("enemy_entry", {}),
				"enemy_unit": e_unit,
				"turns": int(sim.get("turns", 1)),
				"hp_cost": hp_c
			})
	return {
		"eligible_count": swept.size(),
		"total_hp_cost": max(0, orig_hp - int(running_hero.get("hp", orig_hp))),
		"accumulated_hp_cost": total_hp_cost,
		"remaining_hp": int(running_hero.get("hp", orig_hp)),
		"remaining_mp": int(running_hero.get("mp", int(hero_unit.get("mp", 0)))),
		"swept_list": swept
	}


