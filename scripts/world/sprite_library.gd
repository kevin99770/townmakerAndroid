class_name SpriteLibrary
extends RefCounted
## 共用美術精靈載入與快取器：優先載入 assets/ 下正式 PNG，缺圖或無頭環境時安全回傳 null。

const BUILDING_SPRITES := {
	"forge": "res://assets/homeland/homeland_forge_lv1.png",
	"alchemy_lab": "res://assets/homeland/homeland_alchemy_lv1.png",
	"shop_stall": "res://assets/homeland/homeland_shop_lv1.png",
	"talent_monument": "res://assets/homeland/homeland_talent_monument.png",
	"citizen_house": "res://assets/homeland/homeland_shop_lv1.png",
	"env_spirit_tree": "res://assets/homeland/env_spirit_tree_wood.png",
	"env_water_spring": "res://assets/homeland/env_water_spring_water.png",
	"env_fire_crystal": "res://assets/homeland/env_fire_crystal_fire.png",
	"env_earth_pillar": "res://assets/homeland/env_earth_pillar_earth.png"
}

const TILE_SPRITES := {
	"homeland_grass": "res://assets/tiles/tile_homeland_grass.png",
	"homeland_path": "res://assets/tiles/tile_homeland_path.png",
	"tower_stone": "res://assets/tiles/tile_tower_stone.png"
}

const TOWER_PROP_SPRITES := {
	"wall_stone": "res://assets/tower/tower_wall_stone.png",
	"door_gold": "res://assets/tower/tower_door_gold.png",
	"chest_closed": "res://assets/tower/tower_chest_closed.png",
	"stairs_up": "res://assets/tower/tower_stairs_up.png"
}

const ICON_SPRITES := {
	"hp": "res://assets/icons/icon_hp.png",
	"mp": "res://assets/icons/icon_mp.png",
	"gold": "res://assets/icons/icon_gold.png",
	"wood_log": "res://assets/icons/icon_wood_log.png",
	"stone_chunk": "res://assets/icons/icon_stone_chunk.png",
	"wood_shard": "res://assets/icons/icon_shard_wood.png",
	"water_shard": "res://assets/icons/icon_shard_water.png",
	"fire_shard": "res://assets/icons/icon_shard_fire.png",
	"earth_shard": "res://assets/icons/icon_shard_earth.png",
	"eq_flame_greatsword": "res://assets/icons/icon_eq_flame_greatsword.png",
	"eq_frost_spear": "res://assets/icons/icon_eq_frost_spear.png",
	"eq_sylvan_robe": "res://assets/icons/icon_eq_sylvan_robe.png",
	"eq_obsidian_plate": "res://assets/icons/icon_eq_obsidian_plate.png",
	"eq_emerald_pendant": "res://assets/icons/icon_eq_emerald_pendant.png",
	"eq_ruby_signet": "res://assets/icons/icon_eq_ruby_signet.png"
}

static var _cache: Dictionary = {}


static func get_texture(res_path: String) -> Texture2D:
	if res_path.is_empty():
		return null
	if _cache.has(res_path):
		return _cache[res_path] as Texture2D
	if not ResourceLoader.exists(res_path):
		_cache[res_path] = null
		return null
	var tex: Resource = load(res_path)
	if tex is Texture2D:
		_cache[res_path] = tex
		return tex
	_cache[res_path] = null
	return null


static func get_tile(tile_key: String) -> Texture2D:
	return get_texture(str(TILE_SPRITES.get(tile_key, "")))


static func get_tower_prop(prop_key: String) -> Texture2D:
	return get_texture(str(TOWER_PROP_SPRITES.get(prop_key, "")))


static func get_building(building_id: String) -> Texture2D:
	return get_texture(str(BUILDING_SPRITES.get(building_id, "")))


static func get_hero() -> Texture2D:
	return get_texture("res://assets/characters/char_hero.png")


static func get_enemy(sprite_hint: String) -> Texture2D:
	if sprite_hint.is_empty():
		return null
	return get_texture("res://assets/characters/%s.png" % sprite_hint)


static func get_icon(icon_key: String) -> Texture2D:
	return get_texture(str(ICON_SPRITES.get(icon_key, "")))


static func get_item_icon(item_def: Dictionary) -> Texture2D:
	var icon_key: String = str(item_def.get("icon_key", ""))
	if not icon_key.is_empty():
		return get_icon(icon_key)
	var item_id: String = str(item_def.get("id", ""))
	return get_icon(item_id)


static func clear_cache() -> void:
	_cache.clear()


## 以地塊底座中心點對齊繪製 2.5D 等角立體物件精靈圖（含等比縮放、底部留白補償與選用水平鏡像翻轉）。
static func draw_bottom_aligned(
	canvas: CanvasItem,
	tex: Texture2D,
	anchor_bottom_center: Vector2,
	target_width: float,
	tint: Color = Color(1, 1, 1, 1),
	bottom_offset_ratio: float = 0.04,
	flip_h: bool = false
) -> void:
	if tex == null:
		return
	var ts: Vector2 = tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0:
		return
	var draw_w: float = target_width
	var draw_h: float = target_width * (ts.y / ts.x)
	if flip_h:
		canvas.draw_set_transform(anchor_bottom_center, 0.0, Vector2(-1.0, 1.0))
		var local_dest := Rect2(
			-draw_w * 0.5,
			-draw_h * (1.0 - bottom_offset_ratio),
			draw_w,
			draw_h
		)
		canvas.draw_texture_rect(tex, local_dest, false, tint)
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var dest := Rect2(
		anchor_bottom_center.x - draw_w * 0.5,
		anchor_bottom_center.y - draw_h * (1.0 - bottom_offset_ratio),
		draw_w,
		draw_h
	)
	canvas.draw_texture_rect(tex, dest, false, tint)


## 以地塊中心點對齊繪製 2:1 等角菱形地面磚塊（自動保留底部薄厚度邊緣）。
static func draw_diamond_tile(
	canvas: CanvasItem,
	tex: Texture2D,
	center_pos: Vector2,
	tile_w: float,
	tile_h: float,
	tint: Color = Color(1, 1, 1, 1)
) -> void:
	if tex == null:
		return
	var ts: Vector2 = tex.get_size()
	var draw_w: float = tile_w + 1.0
	var draw_h: float = draw_w * (ts.y / ts.x) if ts.x > 0.0 else tile_h
	var dest := Rect2(
		center_pos.x - draw_w * 0.5,
		center_pos.y - tile_h * 0.5,
		draw_w,
		draw_h
	)
	canvas.draw_texture_rect(tex, dest, false, tint)
