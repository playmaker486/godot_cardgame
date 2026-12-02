class_name TitleScreen
extends "res://scripts/screens/sketchbook_page.gd"

signal start_requested


func _ready() -> void:
	super()
	portrait(Vector2(138, 148), 424, -0.065)
	var title := lettering(page, "涂鸦小莓", Rect2(603, 137, 517, 108), 82, Color("#FF99AE"))
	title.add_theme_constant_override("outline_size", 9)
	title.add_theme_color_override("font_outline_color", DoodleTheme.INK)
	title.rotation = -0.035
	lettering(page, "大冒险", Rect2(640, 236, 450, 100), 74)
	action("开始冒险", "pink", Rect2(708, 389, 305, 66), start_requested.emit)
	action("卡牌图鉴", "butter", Rect2(735, 480, 251, 54), _catalog)
	page.draw.connect(_flourishes)


func _catalog() -> void:
	var copies := []
	for id: String in DataDB.cards:
		copies.append({"id": id, "upgraded": false})
	open_deck("卡牌图鉴", copies, true)


func _flourishes() -> void:
	DoodleTheme.sparkle(page, Vector2(110, 130), 22, Color("#E9BD55"))
	DoodleTheme.sparkle(page, Vector2(578, 534), 17, Color("#EE92A8"))
	DoodleTheme.sparkle(page, Vector2(1106, 241), 15, Color("#9CD3BF"))
	page.draw_line(Vector2(752, 346), Vector2(973, 339), Color("#FFB7C3"), 7, true)
	page.draw_line(Vector2(773, 352), Vector2(962, 346), Color("#FFD8DC"), 3, true)
