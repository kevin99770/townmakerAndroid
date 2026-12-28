class_name CraftCardSystem
extends RefCounted
## 無頭裝備調整功能卡規則模組：處理卡片掉落、多條詞綴鎖定洗鍊校验、神聖重骰與昇華升階條件判斷。

const CARD_LOCK_REROLL := "card_lock_reroll"
const CARD_DIVINE_ROLL := "card_divine_roll"
const CARD_EXALT_TIER := "card_exalt_tier"


static func get_card_def(cards_data: Dictionary, card_id: String) -> Dictionary:
	for c_var: Variant in cards_data.get("cards", []):
		if typeof(c_var) == TYPE_DICTIONARY and str((c_var as Dictionary).get("id", "")) == card_id:
			return c_var as Dictionary
	return {}


static func roll_card_drop(cards_data: Dictionary, source_type: String, rng: RandomNumberGenerator, extra_chance: float = 0.0) -> String:
	var rates: Dictionary = cards_data.get("drop_rates", {})
	var chance: float = clampf(float(rates.get(source_type, 0.0)) + extra_chance, 0.0, 1.0)
	if chance <= 0.0:
		return ""
	var gen := rng if rng != null else RandomNumberGenerator.new()
	if chance < 1.0 and gen.randf() >= chance:
		return ""
	var cards: Array = cards_data.get("cards", [])
	if cards.is_empty():
		return ""
	var total_w: float = 0.0
	for c_var: Variant in cards:
		if typeof(c_var) == TYPE_DICTIONARY:
			total_w += maxf(0.0, float((c_var as Dictionary).get("drop_weight", 10.0)))
	if total_w <= 0.0:
		return str((cards[0] as Dictionary).get("id", CARD_LOCK_REROLL))
	var r: float = gen.randf() * total_w
	var acc: float = 0.0
	for c_var: Variant in cards:
		if typeof(c_var) != TYPE_DICTIONARY:
			continue
		var cd: Dictionary = c_var
		acc += maxf(0.0, float(cd.get("drop_weight", 10.0)))
		if r <= acc:
			return str(cd.get("id", CARD_LOCK_REROLL))
	return str((cards[0] as Dictionary).get("id", CARD_LOCK_REROLL))


static func sanitize_locked_indices(affix_count: int, locked_indices: Array) -> Array[int]:
	var seen: Dictionary = {}
	var out: Array[int] = []
	for v: Variant in locked_indices:
		var idx: int = int(v)
		if idx >= 0 and idx < affix_count and not seen.has(idx):
			seen[idx] = true
			out.append(idx)
	out.sort()
	return out


static func compute_lock_reroll_material_cost(base_reroll_cost: Dictionary, cards_data: Dictionary, locked_count: int) -> Dictionary:
	var out: Dictionary = {}
	for k_var: Variant in base_reroll_cost.keys():
		var k: String = str(k_var)
		out[k] = int(base_reroll_cost[k_var])
	if locked_count <= 0:
		return out
	var per_lock: Dictionary = cards_data.get("lock_extra_cost_per_affix", {"gold": 15, "stone_chunk": 1})
	for pk_var: Variant in per_lock.keys():
		var pk: String = str(pk_var)
		out[pk] = int(out.get(pk, 0)) + int(per_lock[pk_var]) * locked_count
	return out


static func get_card_material_cost(cards_data: Dictionary, card_id: String) -> Dictionary:
	var cdef: Dictionary = get_card_def(cards_data, card_id)
	var raw: Dictionary = cdef.get("extra_cost", {})
	var out: Dictionary = {}
	for k_var: Variant in raw.keys():
		out[str(k_var)] = int(raw[k_var])
	return out


static func can_reroll_with_locks(equipment: Dictionary, locked_indices: Array, owned_lock_cards: int) -> Dictionary:
	var rarity_id: String = str(equipment.get("rarity", "common"))
	if rarity_id == "unique":
		return {
			"ok": false,
			"reason": "傳說裝備具專屬固定詞綴，不可洗鍊（可使用神聖重骰卡微調有區間詞綴）。",
			"sanitized_indices": [],
			"cards_needed": 0
		}
	var affixes: Array = equipment.get("affixes", [])
	var safe: Array[int] = sanitize_locked_indices(affixes.size(), locked_indices)
	if safe.is_empty():
		return {
			"ok": true,
			"reason": "",
			"sanitized_indices": safe,
			"cards_needed": 0
		}
	if owned_lock_cards < safe.size():
		return {
			"ok": false,
			"reason": "鎖定洗鍊卡不足（需 %d 張，目前 %d 張）；無卡時只能全部重洗。" % [safe.size(), owned_lock_cards],
			"sanitized_indices": safe,
			"cards_needed": safe.size()
		}
	if affixes.size() <= 1 or safe.size() >= affixes.size():
		return {
			"ok": false,
			"reason": "至少須保留 1 條未鎖定詞綴進行重洗。",
			"sanitized_indices": safe,
			"cards_needed": safe.size()
		}
	return {
		"ok": true,
		"reason": "",
		"sanitized_indices": safe,
		"cards_needed": safe.size()
	}


static func can_divine_reroll(equipment: Dictionary, affixes_data: Dictionary, owned_divine_cards: int) -> Dictionary:
	if owned_divine_cards <= 0:
		return {"ok": false, "reason": "缺少神聖重骰卡。"}
	var affixes: Array = equipment.get("affixes", [])
	if affixes.is_empty():
		return {"ok": false, "reason": "此裝備目前無詞綴可重骰。"}
	var pool: Array = affixes_data.get("affixes", [])
	var pool_ids: Dictionary = {}
	for a_var: Variant in pool:
		if typeof(a_var) == TYPE_DICTIONARY:
			pool_ids[str((a_var as Dictionary).get("id", ""))] = true
	var rollable_count: int = 0
	for a_v: Variant in affixes:
		if typeof(a_v) != TYPE_DICTIONARY:
			continue
		var a: Dictionary = a_v
		if a.has("tier_min") and a.has("tier_max"):
			if bool(a.get("is_ratio", false)):
				if float(a["tier_max"]) > float(a["tier_min"]) + 0.004:
					rollable_count += 1
			else:
				if int(a["tier_max"]) > int(a["tier_min"]):
					rollable_count += 1
		elif pool_ids.has(str(a.get("id", ""))):
			rollable_count += 1
	if rollable_count <= 0:
		return {"ok": false, "reason": "此裝備詞綴皆為固定數值（無區間可重骰）。"}
	return {"ok": true, "reason": "", "rollable_count": rollable_count}


static func can_exalt_or_upgrade(equipment: Dictionary, affixes_data: Dictionary, owned_exalt_cards: int) -> Dictionary:
	if owned_exalt_cards <= 0:
		return {"ok": false, "mode": "", "reason": "缺少昇華升階卡。"}
	var rarity_id: String = str(equipment.get("rarity", "common"))
	if rarity_id == "common":
		return {"ok": false, "mode": "", "reason": "普通白裝請先洗鍊升級為魔法裝備後再使用昇華卡。"}
	if rarity_id == "unique":
		return {"ok": false, "mode": "", "reason": "傳說裝備詞綴固定，不可使用昇華升階卡。"}

	var max_a: int = 2
	for r_var: Variant in affixes_data.get("rarities", []):
		if typeof(r_var) == TYPE_DICTIONARY and str((r_var as Dictionary).get("id", "")) == rarity_id:
			max_a = int((r_var as Dictionary).get("max_affixes", 2))
			break

	var affixes: Array = equipment.get("affixes", [])
	# 計算非灌注詞綴數，若尚低於稀有度上限則為裝備新增詞綴
	var pool_ids: Dictionary = {}
	for p_var: Variant in affixes_data.get("affixes", []):
		if typeof(p_var) == TYPE_DICTIONARY:
			pool_ids[str((p_var as Dictionary).get("id", ""))] = true

	var normal_count: int = 0
	var upgradeable_indices: Array[int] = []
	for i in range(affixes.size()):
		if typeof(affixes[i]) != TYPE_DICTIONARY:
			continue
		var a: Dictionary = affixes[i]
		var aid: String = str(a.get("id", ""))
		if pool_ids.has(aid):
			normal_count += 1
			var t_val: int = int(a.get("tier", 5))
			if t_val > 1:
				upgradeable_indices.append(i)

	if normal_count < max_a:
		return {"ok": true, "mode": "add_affix", "reason": "", "upgradeable_indices": upgradeable_indices}
	if not upgradeable_indices.is_empty():
		return {"ok": true, "mode": "upgrade_tier", "reason": "", "upgradeable_indices": upgradeable_indices}
	return {"ok": false, "mode": "", "reason": "此裝備詞綴已滿且全部皆達最高階 T1！"}
