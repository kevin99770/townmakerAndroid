class_name LootGenerator
extends RefCounted
## D2 式隨機詞綴裝備生成器：依稀有度、環境稀有度加成與詞綴池生成或洗鍊裝備。

var affixes_data: Dictionary
var rarities: Array = []
var equipment_bases: Array = []
var affixes_pool: Array = []
var uniques: Array = []


func _init(p_affixes_data: Dictionary = {}) -> void:
	affixes_data = p_affixes_data
	rarities = affixes_data.get("rarities", [])
	equipment_bases = affixes_data.get("equipment_bases", [])
	affixes_pool = affixes_data.get("affixes", [])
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
		# 環境總強度越高，高階（magic / rare / unique）權重越提升
		if rid == "magic":
			w *= (1.0 + bonus * 0.6)
		elif rid == "rare":
			w *= (1.0 + bonus * 1.4)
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


## 鐵匠鋪洗鍊詞綴：保留基底、裝備等級與稀有度，重新擲取詞綴；傳入 locked_affix_index >= 0 可保留該條詞綴並維持原索引。
func reroll_equipment(equipment: Dictionary, rng: RandomNumberGenerator = null, locked_affix_index: int = -1) -> Dictionary:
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
	var new_affixes: Array[Dictionary] = []
	if locked_affix_index >= 0 and locked_affix_index < old_affixes.size() and typeof(old_affixes[locked_affix_index]) == TYPE_DICTIONARY:
		var locked: Dictionary = (old_affixes[locked_affix_index] as Dictionary).duplicate(true)
		var locked_id: String = str(locked.get("id", ""))
		if max_a >= 2:
			count = max(count, 2)
		var extra_need: int = max(0, count - 1)
		var excluded: Array[String] = []
		if not locked_id.is_empty():
			excluded.append(locked_id)
		var rolled: Array[Dictionary] = _roll_affixes_for_slot(slot, extra_need, gen, ilvl, excluded)
		new_affixes = rolled
		var insert_at: int = clampi(locked_affix_index, 0, new_affixes.size())
		new_affixes.insert(insert_at, locked)
	else:
		new_affixes = _roll_affixes_for_slot(slot, count, gen, ilvl)

	copy["affixes"] = new_affixes
	if not copy.has("base_stats") or (copy["base_stats"] as Dictionary).is_empty():
		copy["base_stats"] = scale_base_stats(base_def.get("base_stats", {}), ilvl)
	copy["item_level"] = ilvl
	copy["req_level"] = max(1, int(copy.get("req_level", ilvl)))
	var base_name: String = str(base_def.get("name_zh", "裝備"))
	copy["name_zh"] = "%s的%s" % [str(new_affixes[0].get("name_zh", "")), base_name] if not new_affixes.is_empty() else base_name
	return copy


func _scale_fixed_affixes(affixes: Array, item_level: int) -> Array:
	var scale_cfg: Dictionary = affixes_data.get("level_scaling", {})
	var mult: float = 1.0 + float(max(1, item_level) - 1) * float(scale_cfg.get("affix_scale_per_level", 0.05))
	for a_var: Variant in affixes:
		var a: Dictionary = a_var
		if bool(a.get("is_ratio", false)):
			a["value"] = snappedf(float(a.get("value", 0.0)) * (1.0 + float(max(1, item_level) - 1) * 0.02), 0.01)
		else:
			a["value"] = max(1, int(round(float(a.get("value", 1)) * mult)))
	return affixes


func _roll_affixes_for_slot(slot: String, count: int, gen: RandomNumberGenerator, item_level: int = 1, excluded_ids: Array = []) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	for a_var: Variant in affixes_pool:
		var a: Dictionary = a_var
		var slots: Array = a.get("slots", [])
		var aid: String = str(a.get("id", ""))
		if slots.has(slot) and not excluded_ids.has(aid):
			candidates.append(a)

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
		var val: Variant
		if is_ratio:
			val = snappedf(gen.randf_range(float(def.get("min", 0.01)), float(def.get("max", 0.05))) * ratio_mult, 0.01)
		else:
			val = max(1, int(round(float(gen.randi_range(int(def.get("min", 1)), int(def.get("max", 5)))) * flat_mult)))
		picked.append({
			"id": str(def.get("id", "")),
			"name_zh": str(def.get("name_zh", "")),
			"stat": str(def.get("stat", "")),
			"value": val,
			"is_ratio": is_ratio
		})
		remaining -= 1
	return picked


func _find_rarity(rarity_id: String) -> Dictionary:
	for r_var: Variant in rarities:
		var r: Dictionary = r_var
		if str(r.get("id", "")) == rarity_id:
			return r
	return rarities[0] as Dictionary if not rarities.is_empty() else {"id": "common", "min_affixes": 0, "max_affixes": 0}
