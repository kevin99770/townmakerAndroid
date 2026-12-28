class_name ElementInfusion
extends RefCounted
## 無頭多元素碎片注入鍛造邏輯：支援 0～4 種碎片同時注入、計算風險失敗率與依部位賦予元素詞綴。

const VALID_ELEMENTS: Array[String] = ["wood", "water", "fire", "earth"]
const ELEM_NAMES := {
	"wood": "木",
	"water": "水",
	"fire": "火",
	"earth": "土"
}
const WEAPON_AFFIX_NAMES := {
	"wood": "森脈增幅",
	"water": "霜潮增幅",
	"fire": "烈焰增幅",
	"earth": "磐岩增幅"
}


static func sanitize_elements(raw_elems: Array) -> Array[String]:
	var out: Array[String] = []
	for e_v: Variant in raw_elems:
		var e: String = str(e_v)
		if VALID_ELEMENTS.has(e) and not out.has(e):
			out.append(e)
	return out


static func get_fail_chance(rules: Dictionary, elem_count: int) -> float:
	var table: Dictionary = rules.get("fail_chance_by_count", {})
	var key: String = str(clampi(elem_count, 0, 4))
	return clampf(float(table.get(key, 0.0)), 0.0, 0.90)


static func build_total_cost(base_cost: Dictionary, rules: Dictionary, raw_elems: Array) -> Dictionary:
	var cost: Dictionary = base_cost.duplicate(true)
	var per_elem: int = max(1, int(rules.get("shards_per_element", 2)))
	var shard_map: Dictionary = rules.get("shard_item_map", {
		"wood": "wood_shard", "water": "water_shard", "fire": "fire_shard", "earth": "earth_shard"
	})
	for e: String in sanitize_elements(raw_elems):
		var sid: String = str(shard_map.get(e, e + "_shard"))
		cost[sid] = int(cost.get(sid, 0)) + per_elem
	return cost


static func build_infused_affixes(slot: String, rules: Dictionary, raw_elems: Array) -> Array[Dictionary]:
	var elems: Array[String] = sanitize_elements(raw_elems)
	var out: Array[Dictionary] = []
	if elems.is_empty():
		return out
	var cnt_key: String = str(elems.size())
	var w_val: float = float((rules.get("weapon_elem_dmg_by_count", {}) as Dictionary).get(cnt_key, 0.10))
	var a_val: float = float((rules.get("armor_res_by_count", {}) as Dictionary).get(cnt_key, 0.12))
	var acc_map: Dictionary = rules.get("accessory_secondary_bonus", {})
	var inf_tier: int = 1 if elems.size() >= 3 else 2

	for e: String in elems:
		if slot == "weapon":
			out.append({
				"id": "inf_weapon_%s" % e,
				"name_zh": str(WEAPON_AFFIX_NAMES.get(e, "元素增幅")),
				"stat": "elem_dmg_%s" % e,
				"value": snappedf(w_val, 0.01),
				"is_ratio": true,
				"infused": true,
				"tier": inf_tier,
				"tier_label": "印",
				"tier_min": snappedf(w_val, 0.01),
				"tier_max": snappedf(w_val, 0.01)
			})
		elif slot == "armor":
			out.append({
				"id": "inf_armor_%s" % e,
				"name_zh": "抗%s" % str(ELEM_NAMES.get(e, e)),
				"stat": "res_%s" % e,
				"value": snappedf(a_val, 0.01),
				"is_ratio": true,
				"infused": true,
				"tier": inf_tier,
				"tier_label": "印",
				"tier_min": snappedf(a_val, 0.01),
				"tier_max": snappedf(a_val, 0.01)
			})
		else:
			var bonus_def: Dictionary = acc_map.get(e, {})
			if not bonus_def.is_empty():
				var copy_b: Dictionary = bonus_def.duplicate(true)
				copy_b["infused"] = true
				copy_b["tier"] = inf_tier
				copy_b["tier_label"] = "印"
				copy_b["tier_min"] = copy_b.get("value", 0)
				copy_b["tier_max"] = copy_b.get("value", 0)
				out.append(copy_b)
	return out


static func resolve_craft_attempt(
	equipment: Dictionary,
	slot: String,
	rules: Dictionary,
	raw_elems: Array,
	base_cost: Dictionary,
	rng: RandomNumberGenerator
) -> Dictionary:
	var elems: Array[String] = sanitize_elements(raw_elems)
	var fail_chance: float = get_fail_chance(rules, elems.size())
	if fail_chance > 0.0 and rng.randf() < fail_chance:
		var refund := {}
		var base_stone: int = int(base_cost.get("stone_chunk", 0))
		if base_stone > 0:
			var ratio: float = float(rules.get("fail_refund_stone_ratio", 0.5))
			refund["stone_chunk"] = max(1, int(floor(float(base_stone) * ratio)))
		return {
			"ok": true,
			"success": false,
			"fail_chance": fail_chance,
			"infused_elements": Array(elems),
			"refund": refund,
			"equipment": {}
		}

	var result_eq: Dictionary = equipment.duplicate(true)
	if not elems.is_empty():
		var inf_affixes: Array[Dictionary] = build_infused_affixes(slot, rules, elems)
		var existing: Array = result_eq.get("affixes", [])
		for inf_a: Dictionary in inf_affixes:
			existing.append(inf_a)
		result_eq["affixes"] = existing
		result_eq["infused_elements"] = Array(elems)
		if elems.size() == 1:
			result_eq["element"] = elems[0]
		var el_tags: PackedStringArray = []
		for e: String in elems:
			el_tags.append(str(ELEM_NAMES.get(e, e)))
		result_eq["name_zh"] = "%s・%s" % ["".join(el_tags), str(result_eq.get("name_zh", "裝備"))]
	return {
		"ok": true,
		"success": true,
		"fail_chance": fail_chance,
		"infused_elements": Array(elems),
		"refund": {},
		"equipment": result_eq
	}
