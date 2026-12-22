class_name SlotMachine
extends RefCounted
## 無頭幸運拉霸機規則引擎：依 data/gacha.json 擲出三軸符號，支援稀有／傳說雙重保底與完全決定性測試。

const LootGeneratorRef = preload("res://scripts/core/loot_generator.gd")

var gacha_cfg: Dictionary
var symbols: Array
var symbols_by_id: Dictionary = {}
var total_weight: int = 0


func _init(p_gacha_cfg: Dictionary) -> void:
	gacha_cfg = p_gacha_cfg
	symbols = gacha_cfg.get("symbols", [])
	total_weight = 0
	for s_var: Variant in symbols:
		if typeof(s_var) == TYPE_DICTIONARY:
			var sd: Dictionary = s_var
			symbols_by_id[str(sd.get("id", ""))] = sd
			total_weight += max(1, int(sd.get("weight", 1)))


func get_symbol_def(sym_id: String) -> Dictionary:
	return symbols_by_id.get(sym_id, {"id": sym_id, "icon": "✦", "name_zh": sym_id, "color_hex": "#FFD54F"})


func roll_symbol(rng: RandomNumberGenerator) -> String:
	if symbols.is_empty() or total_weight <= 0:
		return "shard"
	var pick: int = rng.randi_range(1, total_weight)
	var acc: int = 0
	for s_var: Variant in symbols:
		var sd: Dictionary = s_var
		acc += max(1, int(sd.get("weight", 1)))
		if pick <= acc:
			return str(sd.get("id", "shard"))
	return str((symbols[0] as Dictionary).get("id", "shard"))


## 執行單次拉霸判定；回傳三軸符號、保底狀態與獎勵清單（不直接改動存檔，由 GameState 套用）。
func evaluate_spin(
	pity_state: Dictionary,
	base_ilvl: int,
	rarity_bonus: float,
	rng: RandomNumberGenerator,
	loot_gen: LootGeneratorRef
) -> Dictionary:
	var pity_cfg: Dictionary = gacha_cfg.get("pity", {})
	var rare_thr: int = max(1, int(pity_cfg.get("rare_pity_threshold", 5)))
	var leg_thr: int = max(1, int(pity_cfg.get("legendary_pity_threshold", 15)))
	var since_rare: int = int(pity_state.get("spins_since_rare", 0))
	var since_leg: int = int(pity_state.get("spins_since_legendary", 0))

	var triggered_pity: String = ""
	var reels: Array[String] = []
	if since_leg + 1 >= leg_thr:
		reels = ["crown", "crown", "crown"]
		triggered_pity = "legendary"
	elif since_rare + 1 >= rare_thr:
		reels = ["gem", "gem", "gem"]
		triggered_pity = "rare"
	else:
		reels = [roll_symbol(rng), roll_symbol(rng), roll_symbol(rng)]

	var counts: Dictionary = {}
	for r_id: String in reels:
		counts[r_id] = int(counts.get(r_id, 0)) + 1

	var best_sym: String = ""
	var best_cnt: int = 0
	for sym_id: String in counts.keys():
		var c: int = int(counts[sym_id])
		if c > best_cnt:
			best_cnt = c
			best_sym = sym_id
		elif c == best_cnt:
			# 同為 2 顆時理論上不可能（共 3 軸）；若全不同則取最稀有符號作展示
			if int(get_symbol_def(sym_id).get("weight", 99)) < int(get_symbol_def(best_sym).get("weight", 99)):
				best_sym = sym_id

	var rule: Dictionary = {}
	if best_cnt == 3:
		rule = gacha_cfg.get("triple_rewards", {}).get(best_sym, {})
	elif best_cnt == 2:
		rule = gacha_cfg.get("pair_rewards", {}).get(best_sym, {})
	else:
		rule = gacha_cfg.get("consolation", {})

	var tier: String = str(rule.get("tier", "consolation"))
	var label_zh: String = str(rule.get("label_zh", "安慰獎！"))
	var bonus_gold: int = int(rule.get("bonus_gold", 0))
	var mats: Dictionary = {}
	var cons: Dictionary = {}
	var eq_out: Dictionary = {}
	var got_rare_or_higher: bool = false
	var got_leg: bool = false

	var shard_pool: Array[String] = ["wood_shard", "water_shard", "fire_shard", "earth_shard"]
	if int(rule.get("all_shards", 0)) > 0:
		var each_n: int = int(rule["all_shards"])
		for sh_id: String in shard_pool:
			mats[sh_id] = int(mats.get(sh_id, 0)) + each_n
	if int(rule.get("bonus_shards", 0)) > 0:
		for _i in range(int(rule["bonus_shards"])):
			var sh_pick: String = shard_pool[rng.randi_range(0, shard_pool.size() - 1)]
			mats[sh_pick] = int(mats.get(sh_pick, 0)) + 1
	if int(rule.get("basic_mat_amount", 0)) > 0:
		var b_mat: String = "wood_log" if rng.randf() < 0.5 else "stone_chunk"
		mats[b_mat] = int(mats.get(b_mat, 0)) + int(rule["basic_mat_amount"])
	if bonus_gold > 0:
		mats["gold"] = int(mats.get("gold", 0)) + bonus_gold

	var cons_cfg: Dictionary = rule.get("consumables", {})
	for cid_v: Variant in cons_cfg.keys():
		cons[str(cid_v)] = int(cons_cfg[cid_v])

	var req_rar: String = str(rule.get("equip_rarity", ""))
	if not req_rar.is_empty():
		var final_rar: String = req_rar
		if req_rar == "common_or_magic":
			final_rar = "magic" if rng.randf() < 0.55 else "common"
		var ilvl: int = max(1, base_ilvl + int(rule.get("bonus_ilvl", 0)))
		eq_out = loot_gen.generate_equipment("", rarity_bonus, rng, final_rar, ilvl)
		var out_rar: String = str(eq_out.get("rarity", "common"))
		if out_rar == "unique" or out_rar == "legendary":
			got_leg = true
			got_rare_or_higher = true
		elif out_rar == "rare":
			got_rare_or_higher = true

	var next_since_leg: int = 0 if got_leg else (since_leg + 1)
	var next_since_rare: int = 0 if got_rare_or_higher else (since_rare + 1)

	return {
		"reels": reels,
		"match_count": best_cnt,
		"tier": tier,
		"label_zh": label_zh,
		"pity_triggered": triggered_pity,
		"materials": mats,
		"consumables": cons,
		"equipment": eq_out,
		"bonus_gems": int(rule.get("bonus_gems", 0)),
		"next_spins_since_rare": next_since_rare,
		"next_spins_since_legendary": next_since_leg
	}
