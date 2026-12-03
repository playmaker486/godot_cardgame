extends "res://scripts/screens/sketchbook_page.gd"

signal back_requested
signal start_requested(class_id: String, ascension: int, biome: String)

const BIOMES := {"": "随机", "overgrowth": "涂鸦密林", "underdocks": "墨水地下港"}
var chosen := "crayon_knight"
var biome := ""
var level := 0
var heroes := {}
var routes := {}
var minus: Button
var plus: Button
var rank_label: Label


func _ready() -> void:
	super()
	lettering(page, "选择小莓", Rect2(390, 34, 500, 78), 48)
	for hero: Dictionary in DataDB.classes.values():
		var x := 52 + heroes.size() * 239
		var tile := action("", "paper", Rect2(x, 137, 218, 336), _select.bind(hero.id))
		heroes[hero.id] = tile
		tile.accessibility_name = hero.name
		illustration(tile, hero.sprite, Rect2(16, 13, 186, 165))
		lettering(tile, hero.name, Rect2(0, 177, 218, 40), 25)
		lettering(tile, hero.subtitle, Rect2(0, 216, 218, 28), 16)
		icon(tile, "heart", Vector2(86, 265), 25)
		lettering(tile, str(int(hero.max_hp)), Rect2(102, 248, 40, 34), 20)
		var sticker: Dictionary = DataDB.relics[hero.starter_relic]
		icon(tile, sticker.icon, Vector2(36, 307), 30)
		lettering(tile, sticker.name, Rect2(55, 290, 147, 34), 18)
	lettering(page, "第一幕", Rect2(93, 510, 85, 48), 22)
	for id: String in BIOMES:
		routes[id] = action(BIOMES[id], "paper", Rect2(190 + routes.size() * 162, 510, 150, 48), _route.bind(id))
	lettering(page, "进阶", Rect2(780, 510, 86, 48), 22)
	minus = action("−", "butter", Rect2(880, 510, 54, 48), _level.bind(-1))
	rank_label = lettering(page, "", Rect2(942, 510, 74, 48), 24)
	plus = action("+", "butter", Rect2(1020, 510, 54, 48), _level.bind(1))
	action("返回", "paper", Rect2(80, 619, 150, 52), back_requested.emit)
	action("开始冒险", "pink", Rect2(956, 606, 246, 65), func(): start_requested.emit(chosen, level, biome))
	_select(chosen)
	_route(biome)
	_level(0)


func _select(id: String) -> void:
	chosen = id
	for key: String in heroes:
		var accent := Color(DataDB.classes[key].theme_color)
		var fill := accent.lightened(0.51 if key == id else 0.91)
		var button: Button = heroes[key]
		button.add_theme_stylebox_override("normal", DoodleTheme.paper_box(fill, 16))
		button.add_theme_stylebox_override("hover", DoodleTheme.paper_box(accent.lightened(0.66), 16))
		button.position.y = 124 if key == id else 137


func _route(id: String) -> void:
	biome = id
	for key: String in routes:
		routes[key].add_theme_stylebox_override("normal", DoodleTheme.button_box("mint" if key == id else "paper"))


func _level(delta: int) -> void:
	level = clampi(level + delta, 0, 10)
	rank_label.text = "A%d" % level
	minus.disabled = level == 0
	plus.disabled = level == 10
	minus.modulate.a = 0.5 if minus.disabled else 1.0
	plus.modulate.a = 0.5 if plus.disabled else 1.0
