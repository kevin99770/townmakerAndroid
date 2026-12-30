class_name RealmBoonSystem
extends RefCounted
## 無頭隨機秘境聖印（Run Boons）引擎：負責稀有度加權三選一、聚合加成與套用至勇者戰鬥單位。


static func get_all_boons(boons_data: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for v: Variant in boons_data.get("boons", []):
		if typeof(v) == TYPE_DICTIONARY:
			out.append(v as Dictionary)
	return out


static func get_boon(boons_data: Dictionary, boon_id: String) -> Dictionary:
	for b: Dictionary in get_all_boons(boons_data):
		if str(b.get("id", "")) == boon_id:
			return b
	return {}


static func get_archetype_label(boons_data: Dictionary, arch_id: String) -> String:
	var arches: Dictionary = boons_data.get("archetypes", {})
	return str(arches.get(arch_id, arch_id))


static func get_rarity_weights(boons_data: Dictionary, floor_index: int) -> Dictionary:
	var best: Dictionary = {"common": 60, "rare": 30, "epic": 10}
	var best_min: int = -1
	for row_v: Variant in boons_data.get("rarity_weights_by_floor", []):
		if typeof(row_v) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = row_v
		var min_f: int = int(row.get("min_floor", 1))
		if floor_index >= min_f and min_f >= best_min:
			best_min = min_f
			best = {
				"common": max(0, int(row.get("common", 60))),
				"rare": max(0, int(row.get("rare", 30))),
				"epic": max(0, int(row.get("epic", 10)))
			}
	return best


static func roll_boon_choices(
	boons_data: Dictionary,
	owned_ids: Array,
	floor_index: int,
	rng: RandomNumberGenerator,
	count: int = 3
) -> Array[Dictionary]:
	var owned_counts: Dictionary = {}
	for oid_v: Variant in owned_ids:
		var oid: String = str(oid_v)
		owned_counts[oid] = int(owned_counts.get(oid, 0)) + 1

	var avail_by_rar: Dictionary = {"common": [], "rare": [], "epic": []}
	for b: Dictionary in get_all_boons(boons_data):
		var bid: String = str(b.get("id", ""))
		var max_s: int = max(1, int(b.get("max_stacks", 1)))
		if int(owned_counts.get(bid, 0)) >= max_s:
			continue
		var rar: String = str(b.get("rarity", "common"))
		if not avail_by_rar.has(rar):
			avail_by_rar[rar] = []
		(avail_by_rar[rar] as Array).append(b.duplicate(true))

	var weights: Dictionary = get_rarity_weights(boons_data, max(1, floor_index))
	var picks: Array[Dictionary] = []
	for _i in range(max(1, count)):
		var non_empty: Array[String] = []
		var total_w: int = 0
		for rk: String in ["common", "rare", "epic"]:
			if not (avail_by_rar.get(rk, []) as Array).is_empty():
				non_empty.append(rk)
				total_w += max(1, int(weights.get(rk, 10)))
		if non_empty.is_empty():
			break
		var roll: int = rng.randi_range(1, total_w)
		var chosen_rar: String = non_empty[0]
		var acc: int = 0
		for rk2: String in non_empty:
			acc += max(1, int(weights.get(rk2, 10)))
			if roll <= acc:
				chosen_rar = rk2
				break
		var bucket: Array = avail_by_rar[chosen_rar]
		var pick_idx: int = rng.randi_range(0, bucket.size() - 1)
		picks.append(bucket[pick_idx] as Dictionary)
		bucket.remove_at(pick_idx)
	return picks


static func aggregate_boon_effects(boons_data: Dictionary, owned_ids: Array) -> Dictionary:
	var one_shot_keys := {"grant_shield": true, "instant_heal_hp_pct": true, "instant_heal_mp_pct": true}
	var agg: Dictionary = {}
	for oid_v: Variant in owned_ids:
		var def: Dictionary = get_boon(boons_data, str(oid_v))
		if def.is_empty():
			continue
		var eff: Dictionary = def.get("effects", {})
		for k_v: Variant in eff.keys():
			var k: String = str(k_v)
			if one_shot_keys.has(k):
				continue
			agg[k] = float(agg.get(k, 0.0)) + float(eff[k_v])
	return agg


static func apply_boon_effects_to_hero(
	hero_unit: Dictionary,
	agg: Dictionary,
	max_dodge: float = 0.60,
	max_ls: float = 0.50,
	max_crit: float = 0.85
) -> void:
	if agg.is_empty():
		return

	# 先處理倍率型上限與攻擊（如琉璃盟約 HP-15%、嗜血獵印 攻+12%）
	if agg.has("max_hp_ratio"):
		var new_max_hp: int = max(30, int(round(float(hero_unit.get("max_hp", 120)) * (1.0 + float(agg["max_hp_ratio"])))))
		hero_unit["max_hp"] = new_max_hp
		hero_unit["hp"] = clampi(int(hero_unit.get("hp", new_max_hp)), 1, new_max_hp)
	if agg.has("atk_ratio"):
		hero_unit["atk"] = max(1, int(round(float(hero_unit.get("atk", 10)) * (1.0 + float(agg["atk_ratio"])))))

	var elem_map: Dictionary = (hero_unit.get("element_damage_bonus", {}) as Dictionary).duplicate(true)
	for ek: String in ["wood", "water", "fire", "earth"]:
		var ekey: String = "elem_dmg_" + ek
		if agg.has(ekey):
			elem_map[ek] = float(elem_map.get(ek, 0.0)) + float(agg[ekey])
	hero_unit["element_damage_bonus"] = elem_map

	var int_keys := [
		"def", "hp_regen_per_turn", "mp_regen_per_turn", "skill_mp_discount",
		"crit_shield_gain", "shield_on_defend", "barrier_extra_shred",
		"reaction_refund_mp", "reaction_cd_reduce", "on_kill_mp", "on_floor_shield"
	]
	for ik: String in int_keys:
		if agg.has(ik):
			hero_unit[ik] = max(0, int(hero_unit.get(ik, 0)) + int(round(float(agg[ik]))))

	var float_keys := [
		"damage_bonus_ratio", "damage_reduction_ratio", "crit_chance_bonus",
		"crit_chance_increased_ratio", "crit_multiplier_bonus", "dodge_chance",
		"physical_lifesteal", "elemental_lifesteal", "double_strike_bonus",
		"thorns_reflect_ratio", "status_damage_bonus", "dodge_counter_ratio",
		"reaction_damage_bonus", "execute_damage_bonus", "on_kill_heal_pct"
	]
	for fk: String in float_keys:
		if agg.has(fk):
			hero_unit[fk] = float(hero_unit.get(fk, 0.0)) + float(agg[fk])

	if int(round(float(agg.get("cannot_be_dodged", 0.0)))) > 0:
		hero_unit["cannot_be_dodged"] = true

	hero_unit["dodge_chance"] = clampf(float(hero_unit.get("dodge_chance", 0.0)), 0.0, max_dodge)
	hero_unit["physical_lifesteal"] = clampf(float(hero_unit.get("physical_lifesteal", 0.0)), 0.0, max_ls)
	hero_unit["elemental_lifesteal"] = clampf(float(hero_unit.get("elemental_lifesteal", 0.0)), 0.0, max_ls)
	hero_unit["thorns_reflect_ratio"] = clampf(float(hero_unit.get("thorns_reflect_ratio", 0.0)), 0.0, 1.0)
	hero_unit["dodge_counter_ratio"] = clampf(float(hero_unit.get("dodge_counter_ratio", 0.0)), 0.0, 1.5)

	if bool(hero_unit.get("disable_hp_regen", false)):
		hero_unit["hp_regen_per_turn"] = 0

	var base_c: float = float(hero_unit.get("base_crit_chance", 0.05))
	var inc_c: float = float(hero_unit.get("crit_chance_increased_ratio", 0.0))
	var flat_c: float = float(hero_unit.get("crit_chance_bonus", 0.0))
	hero_unit["total_crit_chance"] = 0.0 if bool(hero_unit.get("disable_crit", false)) else clampf(base_c * (1.0 + inc_c) + flat_c, 0.0, max_crit)
	hero_unit["total_crit_multiplier"] = maxf(1.1, 1.5 + float(hero_unit.get("crit_multiplier_bonus", 0.0)))


static func format_boon_names(boons_data: Dictionary, owned_ids: Array) -> String:
	if owned_ids.is_empty():
		return "無"
	var parts: PackedStringArray = []
	for oid_v: Variant in owned_ids:
		var def: Dictionary = get_boon(boons_data, str(oid_v))
		parts.append(str(def.get("name_zh", str(oid_v))))
	return "、".join(parts)
