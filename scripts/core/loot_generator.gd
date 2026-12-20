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


func generate_equipment(base_id: String = "", rarity_bonus: float = 0.0, rng: RandomNumberGenerator = null, force_rarity: String = "") -> Dictionary:
	var gen := rng if rng != null else RandomNumberGenerator.new()
	var rarity_def: Dictionary = _find_rarity(force_rarity) if not force_rarity.is_empty() else roll_rarity(rarity_bonus, gen)
	var rarity_id: String = str(rarity_def.get("id", "common"))

	if rarity_id == "unique" and not uniques.is_empty() and base_id.is_empty():
		var u: Dictionary = uniques[gen.randi_range(0, uniques.size() - 1)]
		return {
			"uid": "eq_%d_%d" % [Time.get_ticks_usec(), gen.randi()],
			"item_id": str(u.get("item_id", "element_blade")),
			"name_zh": str(u.get("name_zh", "傳說裝備")),
			"slot": str(u.get("slot", "weapon")),
			"rarity": "unique",
			"affixes": (u.get("fixed_affixes", []) as Array).duplicate(true)
		}

	var base_def: Dictionary = get_base_by_id(base_id) if not base_id.is_empty() else (equipment_bases[gen.randi_range(0, equipment_bases.size() - 1)] as Dictionary)
	var slot: String = str(base_def.get("slot", "weapon"))
	var min_a: int = int(rarity_def.get("min_affixes", 0))
	var max_a: int = int(rarity_def.get("max_affixes", min_a))
	var target_count: int = gen.randi_range(min_a, max_a) if max_a > 0 else 0
	var rolled_affixes: Array[Dictionary] = _roll_affixes_for_slot(slot, target_count, gen)

	var display_name: String = str(base_def.get("name_zh", "裝備"))
	if not rolled_affixes.is_empty():
		display_name = "%s的%s" % [str(rolled_affixes[0].get("name_zh", "")), display_name]

	return {
		"uid": "eq_%d_%d" % [Time.get_ticks_usec(), gen.randi()],
		"item_id": str(base_def.get("id", "starter_sword")),
		"name_zh": display_name,
		"slot": slot,
		"rarity": rarity_id,
		"affixes": rolled_affixes
	}


## 鐵匠鋪洗鍊詞綴：保留基底與稀有度，重新擲取詞綴。
func reroll_equipment(equipment: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var gen := rng if rng != null else RandomNumberGenerator.new()
	var copy: Dictionary = equipment.duplicate(true)
	var rarity_id: String = str(copy.get("rarity", "magic"))
	if rarity_id == "common":
		rarity_id = "magic"
		copy["rarity"] = "magic"
	var rarity_def: Dictionary = _find_rarity(rarity_id)
	var base_def: Dictionary = get_base_by_id(str(copy.get("item_id", "")))
	var slot: String = str(copy.get("slot", base_def.get("slot", "weapon")))
	var count: int = gen.randi_range(int(rarity_def.get("min_affixes", 1)), int(rarity_def.get("max_affixes", 2)))
	var new_affixes: Array[Dictionary] = _roll_affixes_for_slot(slot, count, gen)
	copy["affixes"] = new_affixes
	var base_name: String = str(base_def.get("name_zh", "裝備"))
	copy["name_zh"] = "%s的%s" % [str(new_affixes[0].get("name_zh", "")), base_name] if not new_affixes.is_empty() else base_name
	return copy


func _roll_affixes_for_slot(slot: String, count: int, gen: RandomNumberGenerator) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	for a_var: Variant in affixes_pool:
		var a: Dictionary = a_var
		var slots: Array = a.get("slots", [])
		if slots.has(slot):
			candidates.append(a)

	var picked: Array[Dictionary] = []
	var remaining: int = min(count, candidates.size())
	while remaining > 0 and not candidates.is_empty():
		var idx: int = gen.randi_range(0, candidates.size() - 1)
		var def: Dictionary = candidates[idx]
		candidates.remove_at(idx)
		var is_ratio: bool = bool(def.get("is_ratio", false))
		var val: Variant
		if is_ratio:
			val = snappedf(gen.randf_range(float(def.get("min", 0.01)), float(def.get("max", 0.05))), 0.01)
		else:
			val = gen.randi_range(int(def.get("min", 1)), int(def.get("max", 5)))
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
