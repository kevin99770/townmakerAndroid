class_name LootGenerator
extends RefCounted
## D2 式隨機詞綴裝備生成器：依稀有度、環境稀有度加成與詞綴池生成或洗鍊裝備。

var affixes_data: Dictionary
var rarities: Array = []
var equipment_bases: Array = []
var affixes_pool: Array = []
var affix_tiers: Array = []
var set_items: Array = []
var uniques: Array = []


func _init(p_affixes_data: Dictionary = {}) -> void:
	affixes_data = p_affixes_data
	rarities = affixes_data.get("rarities", [])
	equipment_bases = affixes_data.get("equipment_bases", [])
	affixes_pool = affixes_data.get("affixes", [])
	affix_tiers = affixes_data.get("affix_tiers", [])
	set_items = affixes_data.get("set_items", [])
	uniques = affixes_data.get("uniques", [])


func get_base_by_id(base_id: String) -> Dictionary:
	for b_var: Variant in equipment_bases:
		var b: Dictionary = b_var
		if str(b.get("id", "")) == base_id:
			return b
	return equipment_bases[0] if not equipment_bases.is_empty() else {"id": "starter_sword", "name_zh": "鐵製短劍", "slot": "weapon", "base_stats": {"atk": 10}}


func roll_rarity(rarity_bonus: float, rng: RandomNumberGenerator) -> Dictionary:
	if rarities.is_empty():
		return {"id": "common", "name_zh": "普通", "min_affixes": 0, "max_affixes": 0}

	var bonus: float = maxf(0.0, rarity_bonus)
	var weighted: Array[Dictionary] = []
	var total: float = 0.0
	for r_var: Variant in rarities:
		var r: Dictionary = r_var
		var rid: String = str(r.get("id", "common"))
		var w: float = float(r.get("base_weight", 10))
		# 環境總強度越高，高階（magic / rare / set / unique）權重越提升
		if rid == "magic":
			w *= (1.0 + bonus * 0.6)
		elif rid == "rare":
			w *= (1.0 + bonus * 1.4)
		elif rid == "set":
			w *= (1.0 + bonus * 1.8)
		elif rid == "unique":
			w *= (1.0 + bonus * 2.0)
		weighted.append({"def": r, "w": w})
		total += w

	var roll: float = rng.randf() * total
	var acc: float = 0.0
	for entry: Dictionary in weighted:
		acc += float(entry["w"])
		if roll <= acc:
			return entry["def"] as Dictionary
	return rarities[0] as Dictionary


func scale_base_stats(raw_base: Dictionary, item_level: int) -> Dictionary:
	var scale_cfg: Dictionary = affixes_data.get("level_scaling", {})
	var per_lvl: float = float(scale_cfg.get("base_stat_per_level", 0.10))
	var mult: float = 1.0 + float(max(1, item_level) - 1) * per_lvl
	var out: Dictionary = {}
	for k_var: Variant in raw_base.keys():
		var k: String = str(k_var)
		var v: float = float(raw_base[k_var])
		# 武器基礎暴率與暴傷加成固定反映武器類型特性，不隨等級線性膨脹
		if k in ["base_crit_chance", "crit_chance_bonus", "crit_multiplier_bonus", "dodge_chance", "physical_lifesteal", "elemental_lifesteal"]:
			out[k] = snappedf(v, 0.01)
		elif k == "speed":
			out[k] = max(1, int(round(v + float(max(1, item_level) - 1) * 0.2)))
		else:
			out[k] = max(1, int(round(v * mult)))
	return out


func generate_equipment(base_id: String = "", rarity_bonus: float = 0.0, rng: RandomNumberGenerator = null, force_rarity: String = "", item_level: int = 1) -> Dictionary:
	var gen := rng if rng != null else RandomNumberGenerator.new()
	var scale_cfg: Dictionary = affixes_data.get("level_scaling", {})
	var max_ilvl: int = int(scale_cfg.get("max_item_level", 30))
	var ilvl: int = clampi(item_level, 1, max_ilvl)
	var req_lvl: int = max(1, ilvl)
	var rarity_def: Dictionary = _find_rarity(force_rarity) if not force_rarity.is_empty() else roll_rarity(rarity_bonus, gen)
	var rarity_id: String = str(rarity_def.get("id", "common"))

	if rarity_id == "unique" and not uniques.is_empty() and base_id.is_empty():
		var u: Dictionary = uniques[gen.randi_range(0, uniques.size() - 1)]
		var u_base: Dictionary = get_base_by_id(str(u.get("item_id", "element_blade")))
		var u_affixes: Array = _scale_fixed_affixes((u.get("fixed_affixes", []) as Array).duplicate(true), ilvl)
		return {
			"uid": "eq_%d_%d" % [Time.get_ticks_usec(), gen.randi()],
			"item_id": str(u.get("item_id", "element_blade")),
			"name_zh": str(u.get("name_zh", "傳說裝備")),
			"slot": str(u.get("slot", "weapon")),
			"rarity": "unique",
			"item_level": ilvl,
			"req_level": req_lvl,
			"base_stats": scale_base_stats(u_base.get("base_stats", {}), ilvl),
			"affixes": u_affixes
		}

	if rarity_id == "set" and not set_items.is_empty():
		var candidates: Array[Dictionary] = []
		if base_id.is_empty():
			for si_v: Variant in set_items:
				if typeof(si_v) == TYPE_DICTIONARY:
					candidates.append(si_v as Dictionary)
		else:
			for si_v2: Variant in set_items:
				if typeof(si_v2) == TYPE_DICTIONARY and str((si_v2 as Dictionary).get("item_id", "")) == base_id:
					candidates.append(si_v2 as Dictionary)
		if not candidates.is_empty():
			var si: Dictionary = candidates[gen.randi_range(0, candidates.size() - 1)]
			var s_iid: String = str(si.get("item_id", "flame_greatsword"))
			var s_base: Dictionary = get_base_by_id(s_iid)
			var s_slot: String = str(si.get("slot", s_base.get("slot", "weapon")))
			var s_affixes: Array = _scale_fixed_affixes((si.get("fixed_affixes", []) as Array).duplicate(true), ilvl)
			var excluded_ids: Array[String] = []
			for fa_v: Variant in s_affixes:
				if typeof(fa_v) == TYPE_DICTIONARY:
					excluded_ids.append(str((fa_v as Dictionary).get("id", "")))
			var bonus_rolled: Array[Dictionary] = _roll_affixes_for_slot(s_slot, 1, gen, ilvl, excluded_ids)
			for br_a: Dictionary in bonus_rolled:
				s_affixes.append(br_a)
			return {
				"uid": "eq_%d_%d" % [Time.get_ticks_usec(), gen.randi()],
				"item_id": s_iid,
				"set_id": str(si.get("set_id", "")),
				"name_zh": str(si.get("name_zh", "套裝裝備")),
				"slot": s_slot,
				"rarity": "set",
				"item_level": ilvl,
				"req_level": req_lvl,
				"base_stats": scale_base_stats(s_base.get("base_stats", {}), ilvl),
				"affixes": s_affixes
			}

	var base_def: Dictionary = get_base_by_id(base_id) if not base_id.is_empty() else (equipment_bases[gen.randi_range(0, equipment_bases.size() - 1)] as Dictionary)
	var slot: String = str(base_def.get("slot", "weapon"))
	var min_a: int = int(rarity_def.get("min_affixes", 0))
	var max_a: int = int(rarity_def.get("max_affixes", min_a))
	var target_count: int = gen.randi_range(min_a, max_a) if max_a > 0 else 0
	var rolled_affixes: Array[Dictionary] = _roll_affixes_for_slot(slot, target_count, gen, ilvl)

	var display_name: String = str(base_def.get("name_zh", "裝備"))
	if not rolled_affixes.is_empty():
		display_name = "%s的%s" % [str(rolled_affixes[0].get("name_zh", "")), display_name]

	return {
		"uid": "eq_%d_%d" % [Time.get_ticks_usec(), gen.randi()],
		"item_id": str(base_def.get("id", "starter_sword")),
		"name_zh": display_name,
		"slot": slot,
		"rarity": rarity_id,
		"item_level": ilvl,
		"req_level": req_lvl,
		"base_stats": scale_base_stats(base_def.get("base_stats", {}), ilvl),
		"affixes": rolled_affixes
	}


## 鐵匠鋪洗鍊詞綴：保留基底、裝備等級與稀有度，重新擲取詞綴。
## 支援單一 locked_affix_index >= 0 或多條 locked_affix_indices（保留原順序與 T 階級，排除重複 ID）。
func reroll_equipment(equipment: Dictionary, rng: RandomNumberGenerator = null, locked_affix_index: int = -1, locked_affix_indices: Array = []) -> Dictionary:
	var gen := rng if rng != null else RandomNumberGenerator.new()
	var copy: Dictionary = equipment.duplicate(true)
	var rarity_id: String = str(copy.get("rarity", "magic"))
	if rarity_id == "common":
		rarity_id = "magic"
		copy["rarity"] = "magic"
	var ilvl: int = max(1, int(copy.get("item_level", 1)))
	var rarity_def: Dictionary = _find_rarity(rarity_id)
	var base_def: Dictionary = get_base_by_id(str(copy.get("item_id", "")))
	var slot: String = str(copy.get("slot", base_def.get("slot", "weapon")))
	var min_a: int = int(rarity_def.get("min_affixes", 1))
	var max_a: int = int(rarity_def.get("max_affixes", 2))
	var count: int = gen.randi_range(min_a, max_a)

	var old_affixes: Array = copy.get("affixes", [])
	var raw_locks: Array = locked_affix_indices.duplicate()
	if raw_locks.is_empty() and locked_affix_index >= 0:
		raw_locks.append(locked_affix_index)

	var seen_idx: Dictionary = {}
	var valid_locks: Array[int] = []
	for lv: Variant in raw_locks:
		var li: int = int(lv)
		if li >= 0 and li < old_affixes.size() and not seen_idx.has(li) and typeof(old_affixes[li]) == TYPE_DICTIONARY:
			seen_idx[li] = true
			valid_locks.append(li)
	valid_locks.sort()

	var new_affixes: Array[Dictionary] = []
	if not valid_locks.is_empty():
		var target_total: int = max(count, valid_locks.size() + 1)
		if max_a >= valid_locks.size() + 1:
			target_total = clampi(target_total, valid_locks.size() + 1, max(max_a, old_affixes.size()))
		var extra_need: int = max(0, target_total - valid_locks.size())
		var excluded: Array[String] = []
		for li2: int in valid_locks:
			var lid: String = str((old_affixes[li2] as Dictionary).get("id", ""))
			if not lid.is_empty() and not excluded.has(lid):
				excluded.append(lid)
		var rolled: Array[Dictionary] = _roll_affixes_for_slot(slot, extra_need, gen, ilvl, excluded)
		new_affixes = rolled
		for li3: int in valid_locks:
			var locked_copy: Dictionary = (old_affixes[li3] as Dictionary).duplicate(true)
			var insert_at: int = clampi(li3, 0, new_affixes.size())
			new_affixes.insert(insert_at, locked_copy)
	else:
		new_affixes = _roll_affixes_for_slot(slot, count, gen, ilvl)

	copy["affixes"] = new_affixes
	if not copy.has("base_stats") or (copy["base_stats"] as Dictionary).is_empty():
		copy["base_stats"] = scale_base_stats(base_def.get("base_stats", {}), ilvl)
	copy["item_level"] = ilvl
	copy["req_level"] = max(1, int(copy.get("req_level", ilvl)))
	var base_name: String = str(base_def.get("name_zh", "裝備"))
	if rarity_id == "set" and str(copy.get("name_zh", "")).contains("・"):
		pass
	else:
		copy["name_zh"] = "%s的%s" % [str(new_affixes[0].get("name_zh", "")), base_name] if not new_affixes.is_empty() else base_name
	return copy


## 神聖重骰卡：不變更詞綴種類與階級，在各詞綴的 [tier_min, tier_max] 區間內重新骰取數值。
func divine_reroll_equipment(equipment: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var gen := rng if rng != null else RandomNumberGenerator.new()
	var copy: Dictionary = equipment.duplicate(true)
	var affixes: Array = copy.get("affixes", [])
	var updated_affixes: Array = []
	for a_v: Variant in affixes:
		if typeof(a_v) != TYPE_DICTIONARY:
			updated_affixes.append(a_v)
			continue
		var a: Dictionary = (a_v as Dictionary).duplicate(true)
		var is_ratio: bool = bool(a.get("is_ratio", false))
		var has_bounds: bool = a.has("tier_min") and a.has("tier_max")
		if not has_bounds:
			var def: Dictionary = _find_affix_def(str(a.get("id", "")))
			var t_def: Dictionary = _find_tier_def(int(a.get("tier", 5)))
			if not def.is_empty() and not t_def.is_empty():
				var b: Dictionary = compute_tier_bounds(def, t_def)
				a["tier"] = int(t_def.get("tier", 5))
				a["tier_label"] = str(t_def.get("label", "T5"))
				a["tier_min"] = b["min"]
				a["tier_max"] = b["max"]
				has_bounds = true
		if has_bounds:
			if is_ratio:
				var r_lo: float = float(a["tier_min"])
				var r_hi: float = float(a["tier_max"])
				if r_hi > r_lo + 0.004:
					var old_r: float = float(a.get("value", r_lo))
					var new_r: float = old_r
					for _try in range(3):
						new_r = snappedf(gen.randf_range(r_lo, r_hi), 0.01)
						if absf(new_r - old_r) > 0.004:
							break
					a["value"] = new_r
			else:
				var f_lo: int = int(a["tier_min"])
				var f_hi: int = int(a["tier_max"])
				if f_hi > f_lo:
					var old_f: int = int(a.get("value", f_lo))
					var new_f: int = old_f
					for _try in range(3):
						new_f = gen.randi_range(f_lo, f_hi)
						if new_f != old_f:
							break
					a["value"] = new_f
		updated_affixes.append(a)
	copy["affixes"] = updated_affixes
	return copy


## 昇華升階卡：未滿詞綴時新增 1 條詞綴；已滿時隨機將 1 條未達 T1 的詞綴升 1 階並重骰新階級區間數值。
func exalt_or_upgrade_equipment(equipment: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var gen := rng if rng != null else RandomNumberGenerator.new()
	var copy: Dictionary = equipment.duplicate(true)
	var rarity_id: String = str(copy.get("rarity", "common"))
	if rarity_id == "common" or rarity_id == "unique":
		return {"ok": false, "mode": "", "equipment": copy, "reason": "僅限魔法或稀有裝備使用昇華升階卡。"}
	var ilvl: int = max(1, int(copy.get("item_level", 1)))
	var rarity_def: Dictionary = _find_rarity(rarity_id)
	var base_def: Dictionary = get_base_by_id(str(copy.get("item_id", "")))
	var slot: String = str(copy.get("slot", base_def.get("slot", "weapon")))
	var max_a: int = int(rarity_def.get("max_affixes", 2))
	var affixes: Array = copy.get("affixes", [])

	var existing_ids: Array[String] = []
	var normal_count: int = 0
	var upgradeable: Array[int] = []
	for i in range(affixes.size()):
		if typeof(affixes[i]) != TYPE_DICTIONARY:
			continue
		var a: Dictionary = affixes[i]
		var aid: String = str(a.get("id", ""))
		if not aid.is_empty():
			existing_ids.append(aid)
		if not _find_affix_def(aid).is_empty():
			normal_count += 1
			if int(a.get("tier", 5)) > 1:
				upgradeable.append(i)

	if normal_count < max_a:
		var added_list: Array[Dictionary] = _roll_affixes_for_slot(slot, 1, gen, ilvl, existing_ids)
		if added_list.is_empty():
			return {"ok": false, "mode": "", "equipment": copy, "reason": "此部位已無更多可新增的詞綴。"}
		var added: Dictionary = added_list[0]
		affixes.append(added)
		copy["affixes"] = affixes
		return {
			"ok": true,
			"mode": "add_affix",
			"equipment": copy,
			"changed_affix": added.duplicate(true),
			"old_tier": 0,
			"new_tier": int(added.get("tier", 5)),
			"reason": ""
		}

	if upgradeable.is_empty():
		return {"ok": false, "mode": "", "equipment": copy, "reason": "所有詞綴皆已達最高階 T1！"}

	var pick_idx: int = upgradeable[gen.randi_range(0, upgradeable.size() - 1)]
	var target_a: Dictionary = (affixes[pick_idx] as Dictionary).duplicate(true)
	var old_tier: int = clampi(int(target_a.get("tier", 5)), 2, 5)
	var new_tier: int = old_tier - 1
	var def_u: Dictionary = _find_affix_def(str(target_a.get("id", "")))
	var t_def_u: Dictionary = _find_tier_def(new_tier)
	if def_u.is_empty() or t_def_u.is_empty():
		return {"ok": false, "mode": "", "equipment": copy, "reason": "找不到對應詞綴階級定義。"}
	var bounds: Dictionary = compute_tier_bounds(def_u, t_def_u)
	var is_ratio: bool = bool(def_u.get("is_ratio", false))
	if is_ratio:
		target_a["value"] = snappedf(gen.randf_range(float(bounds["min"]), float(bounds["max"])), 0.01)
	else:
		target_a["value"] = gen.randi_range(int(bounds["min"]), int(bounds["max"]))
	target_a["tier"] = new_tier
	target_a["tier_label"] = str(t_def_u.get("label", "T%d" % new_tier))
	target_a["tier_min"] = bounds["min"]
	target_a["tier_max"] = bounds["max"]
	affixes[pick_idx] = target_a
	copy["affixes"] = affixes
	return {
		"ok": true,
		"mode": "upgrade_tier",
		"equipment": copy,
		"changed_affix": target_a.duplicate(true),
		"old_tier": old_tier,
		"new_tier": new_tier,
		"reason": ""
	}


func _find_affix_def(affix_id: String) -> Dictionary:
	for a_var: Variant in affixes_pool:
		if typeof(a_var) == TYPE_DICTIONARY and str((a_var as Dictionary).get("id", "")) == affix_id:
			return a_var as Dictionary
	return {}


func _find_tier_def(tier_num: int) -> Dictionary:
	for t_var: Variant in affix_tiers:
		if typeof(t_var) == TYPE_DICTIONARY and int((t_var as Dictionary).get("tier", 0)) == tier_num:
			return t_var as Dictionary
	return {}


func roll_affix_tier(item_level: int, gen: RandomNumberGenerator) -> Dictionary:
	if affix_tiers.is_empty():
		return {}
	var ilvl: int = max(1, item_level)
	var eligible: Array[Dictionary] = []
	var weights: Array[float] = []
	var total: float = 0.0
	for t_var: Variant in affix_tiers:
		var t: Dictionary = t_var
		var min_ilvl: int = int(t.get("min_ilvl", 1))
		if ilvl < min_ilvl:
			continue
		var w_base: float = float(t.get("weight_base", 10.0))
		var w_per: float = float(t.get("weight_per_ilvl", 0.0))
		var w_min: float = float(t.get("min_weight", 1.0))
		var w: float = maxf(w_min, w_base + float(ilvl - min_ilvl) * w_per)
		eligible.append(t)
		weights.append(w)
		total += w
	if eligible.is_empty():
		return affix_tiers[0] as Dictionary
	var roll: float = gen.randf() * total
	var acc: float = 0.0
	for i in range(eligible.size()):
		acc += weights[i]
		if roll <= acc:
			return eligible[i]
	return eligible[0]


func compute_tier_bounds(affix_def: Dictionary, tier_def: Dictionary) -> Dictionary:
	var is_ratio: bool = bool(affix_def.get("is_ratio", false))
	var base_max: float = float(affix_def.get("max", 0.05 if is_ratio else 5.0))
	if is_ratio:
		var r_min_m: float = float(tier_def.get("ratio_min_mult", 0.6))
		var r_max_m: float = float(tier_def.get("ratio_max_mult", 1.0))
		var r_lo: float = clampf(snappedf(base_max * r_min_m, 0.01), 0.01, 0.45)
		var r_hi: float = clampf(snappedf(base_max * r_max_m, 0.01), r_lo, 0.45)
		return {"min": r_lo, "max": r_hi}
	var f_min_m: float = float(tier_def.get("flat_min_mult", 0.6))
	var f_max_m: float = float(tier_def.get("flat_max_mult", 1.0))
	var f_lo: int = max(1, int(round(base_max * f_min_m)))
	var f_hi: int = max(f_lo, int(round(base_max * f_max_m)))
	return {"min": f_lo, "max": f_hi}


func _scale_fixed_affixes(affixes: Array, item_level: int) -> Array:
	var scale_cfg: Dictionary = affixes_data.get("level_scaling", {})
	var ilvl: int = max(1, item_level)
	var mult: float = 1.0 + float(ilvl - 1) * float(scale_cfg.get("affix_scale_per_level", 0.05))
	var u_tier: int = 1 if ilvl >= 10 else (2 if ilvl >= 6 else 3)
	for a_var: Variant in affixes:
		var a: Dictionary = a_var
		if bool(a.get("is_ratio", false)):
			var rv: float = clampf(snappedf(float(a.get("value", 0.0)) * (1.0 + float(ilvl - 1) * 0.025), 0.01), 0.01, 0.45)
			a["value"] = rv
			a["tier"] = u_tier
			a["tier_label"] = "T%d" % u_tier
			a["tier_min"] = rv
			a["tier_max"] = rv
		else:
			var fv: int = max(1, int(round(float(a.get("value", 1)) * mult)))
			a["value"] = fv
			a["tier"] = u_tier
			a["tier_label"] = "T%d" % u_tier
			a["tier_min"] = fv
			a["tier_max"] = fv
	return affixes


func _roll_affixes_for_slot(slot: String, count: int, gen: RandomNumberGenerator, item_level: int = 1, excluded_ids: Array = []) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	for a_var: Variant in affixes_pool:
		var a: Dictionary = a_var
		var slots: Array = a.get("slots", [])
		var aid: String = str(a.get("id", ""))
		if slots.has(slot) and not excluded_ids.has(aid):
			candidates.append(a)

	var use_tiers: bool = not affix_tiers.is_empty()
	var scale_cfg: Dictionary = affixes_data.get("level_scaling", {})
	var flat_mult: float = 1.0 + float(max(1, item_level) - 1) * float(scale_cfg.get("affix_scale_per_level", 0.05))
	var ratio_mult: float = 1.0 + float(max(1, item_level) - 1) * 0.02

	var picked: Array[Dictionary] = []
	var remaining: int = min(count, candidates.size())
	while remaining > 0 and not candidates.is_empty():
		var idx: int = gen.randi_range(0, candidates.size() - 1)
		var def: Dictionary = candidates[idx]
		candidates.remove_at(idx)
		var is_ratio: bool = bool(def.get("is_ratio", false))
		var entry := {
			"id": str(def.get("id", "")),
			"name_zh": str(def.get("name_zh", "")),
			"stat": str(def.get("stat", "")),
			"is_ratio": is_ratio
		}
		if use_tiers:
			var t_def: Dictionary = roll_affix_tier(item_level, gen)
			var bounds: Dictionary = compute_tier_bounds(def, t_def)
			var val: Variant
			if is_ratio:
				val = snappedf(gen.randf_range(float(bounds["min"]), float(bounds["max"])), 0.01)
			else:
				val = gen.randi_range(int(bounds["min"]), int(bounds["max"]))
			entry["value"] = val
			entry["tier"] = int(t_def.get("tier", 5))
			entry["tier_label"] = str(t_def.get("label", "T5"))
			entry["tier_min"] = bounds["min"]
			entry["tier_max"] = bounds["max"]
		else:
			if is_ratio:
				entry["value"] = snappedf(gen.randf_range(float(def.get("min", 0.01)), float(def.get("max", 0.05))) * ratio_mult, 0.01)
			else:
				entry["value"] = max(1, int(round(float(gen.randi_range(int(def.get("min", 1)), int(def.get("max", 5)))) * flat_mult)))
		picked.append(entry)
		remaining -= 1
	return picked


func _find_rarity(rarity_id: String) -> Dictionary:
	for r_var: Variant in rarities:
		var r: Dictionary = r_var
		if str(r.get("id", "")) == rarity_id:
			return r
	return rarities[0] as Dictionary if not rarities.is_empty() else {"id": "common", "min_affixes": 0, "max_affixes": 0}


## 裝備淬鍊升等（iLv +1）：重算底材基礎數值並保留所有詞綴、符文、灌注與套裝屬性。
func upgrade_equipment_level(eq: Dictionary, max_ilvl: int = 30) -> Dictionary:
	if eq.is_empty():
		return {"ok": false, "reason": "找不到目標裝備。"}
	var scale_cfg: Dictionary = affixes_data.get("level_scaling", {})
	var global_max: int = max(1, int(scale_cfg.get("max_item_level", 30)))
	var cap: int = clampi(max_ilvl, 1, global_max)
	var old_ilvl: int = max(1, int(eq.get("item_level", 1)))
	if old_ilvl >= cap:
		return {"ok": false, "reason": "已達目前可淬鍊等級上限（Lv.%d）。" % cap}
	var new_ilvl: int = old_ilvl + 1
	var base_def: Dictionary = get_base_by_id(str(eq.get("item_id", "")))
	var old_base: Dictionary = (eq.get("base_stats", {}) as Dictionary).duplicate(true)
	var new_base: Dictionary = scale_base_stats(base_def.get("base_stats", {}), new_ilvl)
	var updated: Dictionary = eq.duplicate(true)
	updated["item_level"] = new_ilvl
	updated["req_level"] = new_ilvl
	updated["base_stats"] = new_base
	return {
		"ok": true,
		"equipment": updated,
		"old_ilvl": old_ilvl,
		"new_ilvl": new_ilvl,
		"old_base_stats": old_base,
		"new_base_stats": new_base
	}


## 無頭計算單件裝備綜合戰力評分（供一鍵最強配裝與裝備評比使用，不依賴 UI 或場景節點）。
static func compute_equipment_power_score(eq: Dictionary, item_def: Dictionary = {}) -> float:
	if eq.is_empty():
		return 0.0
	var score: float = float(max(1, int(eq.get("item_level", 1)))) * 2.0
	var rid: String = str(eq.get("rarity", "common"))
	match rid:
		"magic":
			score += 8.0
		"rare":
			score += 18.0
		"set":
			score += 28.0
		"unique":
			score += 34.0

	var bstats: Dictionary = eq.get("base_stats", {})
	if bstats.is_empty() and not item_def.is_empty():
		bstats = item_def.get("base_stats", {})
	for k_v: Variant in bstats.keys():
		var k: String = str(k_v)
		var v: float = float(bstats[k_v])
		score += _score_stat_entry(k, v, k.contains("chance") or k.contains("bonus") or k.contains("lifesteal") or k.contains("resistance") or k.contains("ratio"))

	for a_v: Variant in eq.get("affixes", []):
		if typeof(a_v) != TYPE_DICTIONARY:
			continue
		var a: Dictionary = a_v
		score += _score_stat_entry(str(a.get("stat", "")), float(a.get("value", 0.0)), bool(a.get("is_ratio", false)))

	var runes: Array = eq.get("socketed_runes", [])
	score += float(runes.size()) * 12.0

	var inf_v: Variant = eq.get("infusion", eq.get("element_infusions", null))
	if typeof(inf_v) == TYPE_ARRAY:
		score += float((inf_v as Array).size()) * 10.0
	elif typeof(inf_v) == TYPE_DICTIONARY:
		score += float((inf_v as Dictionary).size()) * 10.0

	if not str(item_def.get("granted_skill_id", eq.get("granted_skill_id", ""))).is_empty():
		score += 15.0

	return snappedf(score, 0.1)


static func _score_stat_entry(stat_name: String, val: float, is_ratio: bool) -> float:
	match stat_name:
		"atk":
			return val * 4.0
		"def":
			return val * 3.5
		"max_hp":
			return val * 0.45
		"max_mp":
			return val * 0.50
		"speed":
			return val * 2.5
		"hp_regen_per_turn":
			return val * 2.8
		"mp_regen_per_turn":
			return val * 2.4
		"thorns_damage":
			return val * 1.8
		"base_crit_chance", "crit_chance", "crit_chance_increased":
			return val * 260.0
		"crit_damage", "crit_damage_bonus":
			return val * 110.0
		"dodge_chance":
			return val * 240.0
		"physical_lifesteal", "elemental_lifesteal":
			return val * 280.0
		"all_elemental_damage", "all_elemental_resistance":
			return val * 200.0
		_:
			return val * (140.0 if is_ratio else 1.5)


## 無頭計算單條詞綴於其 T 階級 [tier_min, tier_max] 區間內的 Roll 百分比（0.0～1.0；無區間回傳 -1.0）。
static func compute_affix_roll_ratio(a: Dictionary) -> float:
	if not a.has("tier_min") or not a.has("tier_max"):
		return -1.0
	var lo: float = float(a["tier_min"])
	var hi: float = float(a["tier_max"])
	if hi <= lo + 0.00001:
		return -1.0
	return clampf((float(a.get("value", lo)) - lo) / (hi - lo), 0.0, 1.0)


## 無頭評估裝備詞綴綜合品質評等（S+ / S / A / B / C）與神聖重骰空間提示。
static func evaluate_equipment_roll_quality(eq: Dictionary) -> Dictionary:
	var affixes: Array = eq.get("affixes", [])
	if affixes.is_empty():
		return {
			"has_quality": false,
			"grade": "-",
			"grade_zh": "無詞綴",
			"score_pct": 0.0,
			"within_tier_pct": 0.0,
			"max_roll_count": 0,
			"ranged_count": 0,
			"color_hex": "#90A4AE",
			"divine_hint": ""
		}
	var overall_sum: float = 0.0
	var counted: int = 0
	var within_sum: float = 0.0
	var ranged_cnt: int = 0
	var max_roll_cnt: int = 0
	for a_v: Variant in affixes:
		if typeof(a_v) != TYPE_DICTIONARY:
			continue
		var a: Dictionary = a_v
		var tier_n: int = clampi(int(a.get("tier", 3)), 1, 5)
		var tier_pct: float = clampf(1.20 - float(tier_n) * 0.20, 0.20, 1.0)
		var roll_r: float = compute_affix_roll_ratio(a)
		if roll_r >= 0.0:
			ranged_cnt += 1
			within_sum += roll_r
			if roll_r >= 0.999:
				max_roll_cnt += 1
			overall_sum += 0.65 * tier_pct + 0.35 * roll_r
		else:
			overall_sum += tier_pct
		counted += 1
	if counted == 0:
		return {
			"has_quality": false,
			"grade": "-",
			"grade_zh": "無詞綴",
			"score_pct": 0.0,
			"within_tier_pct": 0.0,
			"max_roll_count": 0,
			"ranged_count": 0,
			"color_hex": "#90A4AE",
			"divine_hint": ""
		}
	var score_pct: float = snappedf((overall_sum / float(counted)) * 100.0, 0.1)
	var within_pct: float = snappedf((within_sum / float(ranged_cnt)) * 100.0, 0.1) if ranged_cnt > 0 else 100.0
	var grade: String = "C"
	var grade_zh: String = "常品"
	var col_hex: String = "#B0BEC5"
	if score_pct >= 90.0:
		grade = "S+"
		grade_zh = "神品"
		col_hex = "#FFD54F"
	elif score_pct >= 78.0:
		grade = "S"
		grade_zh = "極品"
		col_hex = "#FFB74D"
	elif score_pct >= 62.0:
		grade = "A"
		grade_zh = "上乘"
		col_hex = "#CE93D8"
	elif score_pct >= 45.0:
		grade = "B"
		grade_zh = "優良"
		col_hex = "#81D4FA"
	var hint: String = ""
	if ranged_cnt > 0:
		if within_pct >= 90.0:
			hint = "✨ 區間近頂值（%.0f%%）" % within_pct
		elif within_pct < 65.0:
			hint = "✦ 適合神聖重骰（區間 %.0f%%）" % within_pct
		else:
			hint = "區間均值 %.0f%%" % within_pct
	return {
		"has_quality": true,
		"grade": grade,
		"grade_zh": grade_zh,
		"score_pct": score_pct,
		"within_tier_pct": within_pct,
		"max_roll_count": max_roll_cnt,
		"ranged_count": ranged_cnt,
		"color_hex": col_hex,
		"divine_hint": hint
	}


## 無頭比對候選裝備與目前穿戴裝備之裝評差值與可穿戴狀態（飾品自動對比空槽或較弱槽位）。
static func compare_equipment_against_equipped(candidate: Dictionary, equipped: Dictionary, items_by_id: Dictionary, player_level: int = 1) -> Dictionary:
	if candidate.is_empty():
		return {"valid": false}
	var cand_iid: String = str(candidate.get("item_id", ""))
	var cand_def: Dictionary = items_by_id.get(cand_iid, {})
	var slot_type: String = str(candidate.get("slot", cand_def.get("slot", "weapon")))
	var target_slot: String = slot_type
	if slot_type == "accessory":
		var a1: Variant = equipped.get("accessory_1", null)
		var a2: Variant = equipped.get("accessory_2", null)
		if typeof(a1) != TYPE_DICTIONARY or (a1 as Dictionary).is_empty():
			target_slot = "accessory_1"
		elif typeof(a2) != TYPE_DICTIONARY or (a2 as Dictionary).is_empty():
			target_slot = "accessory_2"
		else:
			var s1: float = compute_equipment_power_score(a1 as Dictionary, items_by_id.get(str((a1 as Dictionary).get("item_id", "")), {}))
			var s2: float = compute_equipment_power_score(a2 as Dictionary, items_by_id.get(str((a2 as Dictionary).get("item_id", "")), {}))
			target_slot = "accessory_1" if s1 <= s2 else "accessory_2"

	var cand_score: float = compute_equipment_power_score(candidate, cand_def)
	var curr_eq: Variant = equipped.get(target_slot, null)
	var has_curr: bool = (typeof(curr_eq) == TYPE_DICTIONARY and not (curr_eq as Dictionary).is_empty())
	var curr_score: float = 0.0
	if has_curr:
		var curr_d: Dictionary = curr_eq
		curr_score = compute_equipment_power_score(curr_d, items_by_id.get(str(curr_d.get("item_id", "")), {}))
	var score_delta: float = snappedf(cand_score - curr_score, 0.1)
	var is_upgrade: bool = (not has_curr) or (score_delta > 0.05)
	var req_lvl: int = max(1, int(candidate.get("req_level", 1)))
	var can_equip_now: bool = (player_level >= req_lvl)
	var quality: Dictionary = evaluate_equipment_roll_quality(candidate)
	var best_tier: int = 0
	for a_v: Variant in candidate.get("affixes", []):
		if typeof(a_v) != TYPE_DICTIONARY:
			continue
		var tn: int = int((a_v as Dictionary).get("tier", 0))
		if tn > 0 and (best_tier == 0 or tn < best_tier):
			best_tier = tn
	return {
		"valid": true,
		"target_slot": target_slot,
		"has_equipped": has_curr,
		"cand_score": cand_score,
		"curr_score": curr_score,
		"score_delta": score_delta,
		"is_upgrade": is_upgrade,
		"can_equip_now": can_equip_now,
		"req_level": req_lvl,
		"quality": quality,
		"best_tier": best_tier
	}


## 無頭依指定規則回傳排序後的背包原始索引陣列（絕不更動原背包陣列）。
static func sort_equipment_indices(inv: Array, items_by_id: Dictionary, sort_mode: String = "default") -> Array[int]:
	var out: Array[int] = []
	var entries: Array[Dictionary] = []
	var rarity_ranks := {"unique": 5, "set": 4, "rare": 3, "magic": 2, "common": 1}
	for i in range(inv.size()):
		if typeof(inv[i]) != TYPE_DICTIONARY:
			continue
		var eq: Dictionary = inv[i]
		if sort_mode == "default" or sort_mode.is_empty():
			out.append(i)
			continue
		var idef: Dictionary = items_by_id.get(str(eq.get("item_id", "")), {})
		var q: Dictionary = evaluate_equipment_roll_quality(eq)
		entries.append({
			"idx": i,
			"score": compute_equipment_power_score(eq, idef),
			"quality_pct": float(q.get("score_pct", 0.0)),
			"ilvl": max(1, int(eq.get("item_level", 1))),
			"rarity_rank": int(rarity_ranks.get(str(eq.get("rarity", "common")), 1))
		})
	if sort_mode == "default" or sort_mode.is_empty():
		return out
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		match sort_mode:
			"power_desc":
				if absf(float(a["score"]) - float(b["score"])) > 0.001:
					return float(a["score"]) > float(b["score"])
			"quality_desc":
				if absf(float(a["quality_pct"]) - float(b["quality_pct"])) > 0.001:
					return float(a["quality_pct"]) > float(b["quality_pct"])
				if absf(float(a["score"]) - float(b["score"])) > 0.001:
					return float(a["score"]) > float(b["score"])
			"ilvl_desc":
				if int(a["ilvl"]) != int(b["ilvl"]):
					return int(a["ilvl"]) > int(b["ilvl"])
				if absf(float(a["score"]) - float(b["score"])) > 0.001:
					return float(a["score"]) > float(b["score"])
			"rarity_desc":
				if int(a["rarity_rank"]) != int(b["rarity_rank"]):
					return int(a["rarity_rank"]) > int(b["rarity_rank"])
				if absf(float(a["score"]) - float(b["score"])) > 0.001:
					return float(a["score"]) > float(b["score"])
		return int(a["idx"]) < int(b["idx"])
	)
	for ent: Dictionary in entries:
		out.append(int(ent["idx"]))
	return out




