class_name TitleScreen
extends "res://scripts/screens/sketchbook_page.gd"

signal start_requested
signal continue_requested


func _ready() -> void:
	super()
	var poses := {
		"origami_ninja": [Vector2(80, 115), -0.09],
		"block_bot": [Vector2(361, 97), 0.09],
		"star_sovereign": [Vector2(96, 372), -0.055],
		"ghost_puppeteer": [Vector2(363, 367), 0.085]
	}
	for id: String in poses:
		portrait(poses[id][0], 204, poses[id][1], DataDB.classes[id].sprite)
	portrait(Vector2(208, 221), 243, -0.04, DataDB.classes.crayon_knight.sprite)
	var title := lettering(page, "涂鸦尖塔 2", Rect2(620, 148, 570, 115), 78, Color("#FF99AE"))
	title.add_theme_constant_override("outline_size", 9)
	title.add_theme_color_override("font_outline_color", DoodleTheme.INK)
	title.rotation = -0.035
	var resume := GameState.has_save()
	if resume:
		action("继续冒险", "pink", Rect2(757, 326, 287, 58), continue_requested.emit)
	action("新冒险", "butter" if resume else "pink", Rect2(757, 408 if resume else 344, 287, 58), start_requested.emit)
	action("全图鉴", "mint", Rect2(779, 490 if resume else 437, 243, 52), _catalog)
	page.draw.connect(_flourishes)


func _catalog() -> void:
	if begin_overlay():
		overlay.open_compendium()


func _flourishes() -> void:
	DoodleTheme.sparkle(page, Vector2(76, 86), 18, Color("#E9BD55"))
	DoodleTheme.sparkle(page, Vector2(585, 562), 20, Color("#EE92A8"))
	DoodleTheme.sparkle(page, Vector2(1147, 156), 15, Color("#9CD3BF"))
	page.draw_line(Vector2(742, 269), Vector2(1067, 253), Color("#FFB7C3"), 7, true)
	page.draw_line(Vector2(762, 278), Vector2(1047, 264), Color("#FFD8DC"), 3, true)
