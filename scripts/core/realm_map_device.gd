class_name RealmMapDevice
extends RefCounted
## 無頭地圖裝置詞條邏輯：驗證上限、計算總消耗與聚合風險／報酬倍率。


static func get_max_active(realm_rules: Dictionary) -> int:
	return max(1, int(realm_rules.get("map_device_max_active", 2)))


static func get_modifiers(realm_rules: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry_v: Variant in realm_rules.get("map_device_modifiers", []):
		if typeof(entry_v) == TYPE_DICTIONARY:
			out.append(entry_v as Dictionary)
	return out


static func get_modifier_by_id(realm_rules: Dictionary, mod_id: String) -> Dictionary:
	for entry: Dictionary in get_modifiers(realm_rules):
		if str(entry.get("id", "")) == mod_id:
			return entry
	return {}


static func sanitize_selected_ids(realm_rules: Dictionary, raw_ids: Array) -> Array[String]:
	var max_n: int = get_max_active(realm_rules)
	var out: Array[String] = []
	for raw_v: Variant in raw_ids:
		var mid: String = str(raw_v)
		if mid.is_empty() or out.has(mid):
			continue
		if get_modifier_by_id(realm_rules, mid).is_empty():
			continue
		out.append(mid)
		if out.size() >= max_n:
			break
	return out


static func aggregate_cost(realm_rules: Dictionary, selected_ids: Array) -> Dictionary:
	var cost_sum: Dictionary = {}
	for mid: String in sanitize_selected_ids(realm_rules, selected_ids):
		var def: Dictionary = get_modifier_by_id(realm_rules, mid)
		var c: Dictionary = def.get("cost", {})
		for k_v: Variant in c.keys():
			var k: String = str(k_v)
			var amt: int = int(c[k_v])
			if amt > 0:
				cost_sum[k] = int(cost_sum.get(k, 0)) + amt
	return cost_sum


static func aggregate_effects(realm_rules: Dictionary, selected_ids: Array) -> Dictionary:
	var eff := {
		"enemy_hp_mult": 1.0,
		"enemy_atk_mult": 1.0,
		"enemy_def_mult": 1.0,
		"enemy_crit_inc_add": 0.0,
		"drop_mult": 1.0,
		"exp_mult": 1.0,
		"rarity_bonus": 0.0,
		"equip_drop_bonus": 0.0,
		"elite_chance_bonus": 0.0,
		"extra_elites": 0,
		"force_gold_boss": false,
		"extra_gold_boss_chance": 0.0,
		"gold_boss_gem_bonus": 0,
		"extra_events": 0,
		"extra_chests": 0,
		"hero_crit_mult_bonus": 0.0,
		"set_drop_bonus": 0.0,
		"extra_card_drop_bonus": 0.0
	}
	for mid: String in sanitize_selected_ids(realm_rules, selected_ids):
		var def: Dictionary = get_modifier_by_id(realm_rules, mid)
		var m: Dictionary = def.get("effects", {})
		eff["enemy_hp_mult"] = float(eff["enemy_hp_mult"]) * float(m.get("enemy_hp_mult", 1.0))
		eff["enemy_atk_mult"] = float(eff["enemy_atk_mult"]) * float(m.get("enemy_atk_mult", 1.0))
		eff["enemy_def_mult"] = float(eff["enemy_def_mult"]) * float(m.get("enemy_def_mult", 1.0))
		eff["enemy_crit_inc_add"] = float(eff["enemy_crit_inc_add"]) + float(m.get("enemy_crit_inc_add", 0.0))
		eff["drop_mult"] = float(eff["drop_mult"]) * float(m.get("drop_mult", 1.0))
		eff["exp_mult"] = float(eff["exp_mult"]) * float(m.get("exp_mult", 1.0))
		eff["rarity_bonus"] = float(eff["rarity_bonus"]) + float(m.get("rarity_bonus", 0.0))
		eff["equip_drop_bonus"] = float(eff["equip_drop_bonus"]) + float(m.get("equip_drop_bonus", 0.0))
		eff["elite_chance_bonus"] = float(eff["elite_chance_bonus"]) + float(m.get("elite_chance_bonus", 0.0))
		eff["extra_elites"] = int(eff["extra_elites"]) + int(m.get("extra_elites", 0))
		if bool(m.get("force_gold_boss", false)):
			eff["force_gold_boss"] = true
		eff["extra_gold_boss_chance"] = float(eff["extra_gold_boss_chance"]) + float(m.get("extra_gold_boss_chance", 0.0))
		eff["gold_boss_gem_bonus"] = int(eff["gold_boss_gem_bonus"]) + int(m.get("gold_boss_gem_bonus", 0))
		eff["extra_events"] = int(eff["extra_events"]) + int(m.get("extra_events", 0))
		eff["extra_chests"] = int(eff["extra_chests"]) + int(m.get("extra_chests", 0))
		eff["hero_crit_mult_bonus"] = float(eff["hero_crit_mult_bonus"]) + float(m.get("hero_crit_mult_bonus", 0.0))
		eff["set_drop_bonus"] = float(eff["set_drop_bonus"]) + float(m.get("set_drop_bonus", 0.0))
		eff["extra_card_drop_bonus"] = float(eff["extra_card_drop_bonus"]) + float(m.get("extra_card_drop_bonus", 0.0))
	return eff


static func format_mod_names(realm_rules: Dictionary, selected_ids: Array) -> String:
	var names: PackedStringArray = []
	for mid: String in sanitize_selected_ids(realm_rules, selected_ids):
		var def: Dictionary = get_modifier_by_id(realm_rules, mid)
		names.append(str(def.get("name_zh", mid)))
	return "、".join(names) if not names.is_empty() else "無"
