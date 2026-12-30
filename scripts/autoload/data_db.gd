extends Node
## 啟動時載入並索引 data/*.json 的資料驅動資料庫。

const DATA_DIR := "res://data/"

var is_loaded: bool = false
var load_errors: PackedStringArray = PackedStringArray()

var elements_raw: Dictionary = {}
var statuses_raw: Dictionary = {}
var combat_balance: Dictionary = {}
var realm_rules: Dictionary = {}
var items_raw: Dictionary = {}
var enemies_raw: Dictionary = {}
var buildings_raw: Dictionary = {}
var skills_raw: Dictionary = {}
var affixes_data: Dictionary = {}
var recipes_data: Dictionary = {}
var talent_tree_data: Dictionary = {}
var runes_raw: Dictionary = {}
var relics_raw: Dictionary = {}
var residents_raw: Dictionary = {}
var sets_raw: Dictionary = {}
var expeditions_raw: Dictionary = {}
var gacha_data: Dictionary = {}
var cosmetics_data: Dictionary = {}
var realm_events_raw: Dictionary = {}
var craft_cards_raw: Dictionary = {}
var achievements_raw: Dictionary = {}
var tutorial_quests_raw: Dictionary = {}
var realm_boons_raw: Dictionary = {}
var bounties_raw: Dictionary = {}

var elements_by_id: Dictionary = {}
var statuses_by_id: Dictionary = {}
var items_by_id: Dictionary = {}
var enemies_by_id: Dictionary = {}
var buildings_by_id: Dictionary = {}
var skills_by_id: Dictionary = {}
var runes_by_id: Dictionary = {}
var relics_by_id: Dictionary = {}
var residents_by_id: Dictionary = {}
var sets_by_id: Dictionary = {}
var expeditions_by_id: Dictionary = {}
var cosmetics_by_id: Dictionary = {}
var realm_events_by_id: Dictionary = {}
var craft_cards_by_id: Dictionary = {}
var achievements_by_id: Dictionary = {}
var realm_boons_by_id: Dictionary = {}
var bounties_by_id: Dictionary = {}
var tower_floors_by_number: Dictionary = {}


func _ready() -> void:
	load_all()


func load_all() -> bool:
	load_errors.clear()
	elements_raw = _load_json("elements.json")
	statuses_raw = _load_json("statuses.json")
	combat_balance = _load_json("combat_balance.json")
	realm_rules = _load_json("realm_rules.json")
	items_raw = _load_json("items.json")
	enemies_raw = _load_json("enemies.json")
	buildings_raw = _load_json("buildings.json")
	skills_raw = _load_json("skills.json")
	affixes_data = _load_json("affixes.json")
	recipes_data = _load_json("recipes.json")
	talent_tree_data = _load_json("talent_tree.json")
	runes_raw = _load_json("runes.json")
	relics_raw = _load_json("relics.json")
	residents_raw = _load_json("residents.json")
	sets_raw = _load_json("sets.json")
	expeditions_raw = _load_json("expeditions.json")
	gacha_data = _load_json("gacha.json")
	cosmetics_data = _load_json("cosmetics.json")
	realm_events_raw = _load_json("realm_events.json")
	craft_cards_raw = _load_json("craft_cards.json")
	achievements_raw = _load_json("achievements.json")
	tutorial_quests_raw = _load_json("tutorial_quests.json")
	realm_boons_raw = _load_json("realm_boons.json")
	bounties_raw = _load_json("bounties.json")

	elements_by_id = _index_array(elements_raw.get("elements", []))
	statuses_by_id = _index_array(statuses_raw.get("statuses", []))
	items_by_id = _index_array(items_raw.get("items", []))
	enemies_by_id = _index_array(enemies_raw.get("enemies", []))
	buildings_by_id = _index_array(buildings_raw.get("buildings", []))
	skills_by_id = _index_array(skills_raw.get("skills", []))
	runes_by_id = _index_array(runes_raw.get("runes", []))
	relics_by_id = _index_array(relics_raw.get("relics", []))
	residents_by_id = _index_array(residents_raw.get("residents", []))
	sets_by_id = _index_array(sets_raw.get("sets", []))
	expeditions_by_id = _index_array(expeditions_raw.get("expeditions", []))
	cosmetics_by_id = _index_array(cosmetics_data.get("items", []))
	realm_events_by_id = _index_array(realm_events_raw.get("events", []))
	craft_cards_by_id = _index_array(craft_cards_raw.get("cards", []))
	achievements_by_id = _index_array(achievements_raw.get("achievements", []))
	realm_boons_by_id = _index_array(realm_boons_raw.get("boons", []))
	bounties_by_id = _index_array(bounties_raw.get("bounties", []))
	tower_floors_by_number = _load_tower_floors()

	is_loaded = load_errors.is_empty()
	if not is_loaded:
		push_error("DataDB 載入失敗：%s" % ", ".join(load_errors))
	return is_loaded


func get_element(element_id: String) -> Dictionary:
	return elements_by_id.get(element_id, {})


func get_element_ids(elemental_only: bool = false) -> Array[String]:
	var result: Array[String] = []
	for element_id: String in elements_by_id.keys():
		var elem: Dictionary = elements_by_id[element_id]
		if elemental_only and not bool(elem.get("is_elemental", false)):
			continue
		result.append(element_id)
	return result


func get_element_display_name(element_id: String) -> String:
	var elem: Dictionary = get_element(element_id)
	return str(elem.get("name_zh", element_id))


func get_status(status_id: String) -> Dictionary:
	return statuses_by_id.get(status_id, {})


func get_item(item_id: String) -> Dictionary:
	return items_by_id.get(item_id, {})


func get_enemy(enemy_id: String) -> Dictionary:
	return enemies_by_id.get(enemy_id, {})


func get_building(building_id: String) -> Dictionary:
	return buildings_by_id.get(building_id, {})


func get_skill(skill_id: String) -> Dictionary:
	return skills_by_id.get(skill_id, {})


func get_rune(rune_id: String) -> Dictionary:
	return runes_by_id.get(rune_id, {})


func get_relic(relic_id: String) -> Dictionary:
	return relics_by_id.get(relic_id, {})


func get_socket_limit(rarity_id: String) -> int:
	var limits: Dictionary = runes_raw.get("socket_limits_by_rarity", {})
	return int(limits.get(rarity_id, 1))


func get_resident(resident_id: String) -> Dictionary:
	return residents_by_id.get(resident_id, {})


func get_all_residents() -> Array:
	return residents_raw.get("residents", [])


func get_base_housing_capacity() -> int:
	return int(residents_raw.get("base_housing_capacity", 3))


func get_set(set_id: String) -> Dictionary:
	return sets_by_id.get(set_id, {})


func get_all_sets() -> Array:
	return sets_raw.get("sets", [])


func get_expedition(exp_id: String) -> Dictionary:
	return expeditions_by_id.get(exp_id, {})


func get_all_expeditions() -> Array:
	return expeditions_raw.get("expeditions", [])


func get_cosmetic(cosmetic_id: String) -> Dictionary:
	return cosmetics_by_id.get(cosmetic_id, {})


func get_cosmetic_categories() -> Array:
	return cosmetics_data.get("categories", [])


func get_cosmetics_by_category(category: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item_v: Variant in cosmetics_data.get("items", []):
		if typeof(item_v) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item_v
		if str(d.get("category", "")) == category:
			result.append(d)
	return result


func get_cosmetic_rewards() -> Dictionary:
	return cosmetics_data.get("rewards", {})


func get_realm_event(event_id: String) -> Dictionary:
	return realm_events_by_id.get(event_id, {})


func get_all_realm_events() -> Array:
	return realm_events_raw.get("events", [])


func get_skill_upgrade_config() -> Dictionary:
	return combat_balance.get("skill_upgrade", {
		"max_level": 5,
		"damage_mult_per_level": 0.12,
		"heal_shield_ratio_per_level": 0.18,
		"mp_reduction_levels": [3, 5],
		"base_gold_cost": 35,
		"gold_per_level": 25,
		"shard_per_level": 1
	})


func get_item_range(item_id: String) -> int:
	var item_def: Dictionary = get_item(item_id)
	return max(1, int(item_def.get("range", 1)))


func get_skill_range(skill_id: String) -> int:
	var sk_def: Dictionary = get_skill(skill_id)
	if str(sk_def.get("target", "enemy")) == "self":
		return 0
	return max(1, int(sk_def.get("range", 1)))


func get_dual_element_rules() -> Dictionary:
	return realm_rules.get("dual_element_rules", {})


func get_ranged_combat_rules() -> Dictionary:
	return realm_rules.get("ranged_combat_rules", {})


func get_rarity_def(rarity_id: String) -> Dictionary:
	for r_var: Variant in affixes_data.get("rarities", []):
		var r: Dictionary = r_var
		if str(r.get("id", "")) == rarity_id:
			return r
	return {"id": rarity_id, "name_zh": rarity_id, "color_hex": "#ECEFF1", "sell_value": 10}


func get_rarity_display_name(rarity_id: String) -> String:
	return str(get_rarity_def(rarity_id).get("name_zh", rarity_id))


func get_rarity_color(rarity_id: String) -> Color:
	return Color(str(get_rarity_def(rarity_id).get("color_hex", "#ECEFF1")))


func get_equipment_base_stats(eq: Dictionary) -> Dictionary:
	var stored: Variant = eq.get("base_stats", null)
	if typeof(stored) == TYPE_DICTIONARY and not (stored as Dictionary).is_empty():
		return stored as Dictionary
	var item_def: Dictionary = get_item(str(eq.get("item_id", "")))
	return item_def.get("base_stats", {})


func get_stat_display_name(stat_key: String) -> String:
	var map := {
		"str": "力量",
		"agi": "敏捷",
		"int": "智力",
		"vit": "體質",
		"atk": "攻擊",
		"def": "防禦",
		"max_hp": "HP上限",
		"max_mp": "MP上限",
		"speed": "速度",
		"base_crit_chance": "基礎暴率",
		"crit_chance_bonus": "固定暴率",
		"crit_chance_increased_ratio": "暴率增加",
		"crit_vs_burn_bonus": "對灼傷暴率",
		"crit_multiplier_bonus": "暴傷倍率",
		"dodge_chance": "閃避率",
		"hp_regen_per_turn": "回合回血",
		"mp_regen_per_turn": "回合回魔",
		"disable_hp_regen": "禁用自然回血",
		"physical_lifesteal": "物理吸血",
		"elemental_lifesteal": "元素吸血",
		"damage_bonus_ratio": "總傷害",
		"damage_reduction_ratio": "減傷",
		"double_strike_bonus": "疾速連擊率",
		"thorns_reflect_ratio": "荊棘反傷",
		"crit_shield_gain": "暴擊護盾",
		"skill_mp_discount": "技能耗魔減免",
		"status_damage_bonus": "異常目標增傷",
		"dodge_counter_ratio": "閃避反擊",
		"cannot_be_dodged": "攻擊必中",
		"disable_crit": "無法暴擊",
		"shield_on_defend": "防禦獲盾",
		"all_elem_dmg": "全元素增傷",
		"first_turn_shield": "開戰護盾",
		"start_mp_bonus": "開戰MP",
		"res_wood": "木抗性",
		"res_water": "水抗性",
		"res_fire": "火抗性",
		"res_earth": "土抗性",
		"elem_dmg_wood": "木傷加成",
		"elem_dmg_water": "水傷加成",
		"elem_dmg_fire": "火傷加成",
		"elem_dmg_earth": "土傷加成",
		"reaction_damage_bonus": "元素反應增幅",
		"execute_damage_bonus": "斬殺增傷",
		"barrier_extra_shred": "額外破盾"
	}
	return str(map.get(stat_key, stat_key))


func is_ratio_stat(stat_key: String) -> bool:
	return stat_key in [
		"base_crit_chance", "crit_chance_bonus", "crit_chance_increased_ratio", "crit_vs_burn_bonus", "crit_multiplier_bonus",
		"dodge_chance", "physical_lifesteal", "elemental_lifesteal",
		"damage_bonus_ratio", "damage_reduction_ratio",
		"double_strike_bonus", "thorns_reflect_ratio", "status_damage_bonus", "dodge_counter_ratio", "all_elem_dmg",
		"res_wood", "res_water", "res_fire", "res_earth",
		"elem_dmg_wood", "elem_dmg_water", "elem_dmg_fire", "elem_dmg_earth",
		"reaction_damage_bonus", "execute_damage_bonus"
	]


func format_stat_entry(stat_key: String, value: float) -> String:
	var label: String = get_stat_display_name(stat_key)
	if stat_key == "base_crit_chance":
		return "%s %.0f%%" % [label, value * 100.0]
	if is_ratio_stat(stat_key):
		return "%s +%.0f%%" % [label, value * 100.0]
	return "%s +%d" % [label, int(round(value))]


func get_equipment_sell_value(eq: Dictionary) -> int:
	var r_def: Dictionary = get_rarity_def(str(eq.get("rarity", "common")))
	var base_val: int = int(r_def.get("sell_value", 12))
	var affix_bonus: int = (eq.get("affixes", []) as Array).size() * 6
	var per_lvl: int = int(affixes_data.get("level_scaling", {}).get("sell_value_per_level", 4))
	var lvl_bonus: int = max(0, int(eq.get("item_level", 1)) - 1) * per_lvl
	return base_val + affix_bonus + lvl_bonus


func get_leveling_config() -> Dictionary:
	return combat_balance.get("leveling", {
		"base_exp": 40,
		"exp_per_level": 30,
		"max_level": 30,
		"hp_per_level": 16,
		"mp_per_level": 6,
		"atk_per_level": 3,
		"def_per_level": 2,
		"speed_every_n_levels": 2,
		"full_heal_on_level_up": true
	})


func get_all_skills() -> Array:
	return skills_raw.get("skills", [])


## 將材料字典轉為易讀的中文整數文字（避免 JSON.stringify 出現 .0 浮點數）。
func format_materials(mats: Dictionary) -> String:
	if mats.is_empty():
		return "無"
	var keys: Array[String] = []
	for k: Variant in mats.keys():
		keys.append(str(k))
	keys.sort()
	var parts: PackedStringArray = []
	for item_id: String in keys:
		var amt: int = int(mats[item_id])
		if amt == 0:
			continue
		var item_def: Dictionary = get_item(item_id)
		var label: String = str(item_def.get("name_zh", item_id))
		parts.append("%s×%d" % [label, amt])
	return "、".join(parts) if not parts.is_empty() else "無"


func get_theme_for_floor(floor_number: int) -> Dictionary:
	var tower_rules: Dictionary = combat_balance.get("tower_rules", {})
	var themes: Array = tower_rules.get("themes", [])
	for theme_variant: Variant in themes:
		var theme: Dictionary = theme_variant
		if floor_number >= int(theme.get("start_floor", 1)) and floor_number <= int(theme.get("end_floor", 1)):
			return theme
	return themes[0] if not themes.is_empty() else {"id": "forest", "name_zh": "森林之層", "element": "wood", "start_floor": 1, "end_floor": 5}


func _load_json(file_name: String) -> Dictionary:
	var path: String = DATA_DIR + file_name
	if not FileAccess.file_exists(path):
		load_errors.append("找不到檔案: %s" % path)
		return {}

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		load_errors.append("無法開啟檔案: %s" % path)
		return {}

	var text: String = file.get_as_text()
	file.close()

	var json := JSON.new()
	var err: Error = json.parse(text)
	if err != OK:
		load_errors.append("JSON 解析錯誤 (%s line %d): %s" % [path, json.get_error_line(), json.get_error_message()])
		return {}

	if typeof(json.data) != TYPE_DICTIONARY:
		load_errors.append("JSON 根節點必須為 Dictionary: %s" % path)
		return {}

	return json.data as Dictionary


func get_tower_floor(floor_number: int) -> Dictionary:
	return tower_floors_by_number.get(floor_number, {})


func _load_tower_floors() -> Dictionary:
	var indexed: Dictionary = {}
	var dir_path := DATA_DIR + "tower_floors/"
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return indexed
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir() and file_name.ends_with(".json"):
			var floor_data: Dictionary = _load_json("tower_floors/" + file_name)
			var floor_num: int = int(floor_data.get("floor", 0))
			if floor_num > 0:
				indexed[floor_num] = floor_data
		file_name = dir.get_next()
	dir.list_dir_end()
	return indexed


func get_craft_card(card_id: String) -> Dictionary:
	return craft_cards_by_id.get(card_id, {})


func get_all_craft_cards() -> Array:
	return craft_cards_raw.get("cards", [])


func format_craft_cards(card_counts: Dictionary) -> String:
	if card_counts.is_empty():
		return "無"
	var parts: PackedStringArray = []
	for cid_var: Variant in card_counts.keys():
		var cid: String = str(cid_var)
		var amt: int = int(card_counts[cid_var])
		if amt <= 0:
			continue
		var cdef: Dictionary = get_craft_card(cid)
		var nm: String = str(cdef.get("short_zh", cdef.get("name_zh", cid)))
		parts.append("%s×%d" % [nm, amt])
	return "、".join(parts) if not parts.is_empty() else "無"


func get_achievement(ach_id: String) -> Dictionary:
	return achievements_by_id.get(ach_id, {})


func get_all_achievements() -> Array:
	return achievements_raw.get("achievements", [])


func get_elemental_reactions() -> Array:
	return elements_raw.get("reactions", [])


func get_realm_boon(boon_id: String) -> Dictionary:
	return realm_boons_by_id.get(boon_id, {})


func get_all_realm_boons() -> Array:
	return realm_boons_raw.get("boons", [])


func get_bounty(bounty_id: String) -> Dictionary:
	return bounties_by_id.get(bounty_id, {})


func get_all_bounties() -> Array:
	return bounties_raw.get("bounties", [])


func _index_array(entries: Array) -> Dictionary:
	var indexed: Dictionary = {}
	for entry_variant: Variant in entries:
		if typeof(entry_variant) == TYPE_DICTIONARY:
			var entry: Dictionary = entry_variant
			var entry_id: String = str(entry.get("id", ""))
			if not entry_id.is_empty():
				indexed[entry_id] = entry
	return indexed
