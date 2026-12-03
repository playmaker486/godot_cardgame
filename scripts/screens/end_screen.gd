class_name EndScreen
extends "res://scripts/screens/sketchbook_page.gd"

signal restart_requested
signal title_requested

var victory: bool


func _ready() -> void:
	super()
	if victory:
		page.draw.connect(_confetti)
	portrait(Vector2(519, 75), 242, 0.04 if victory else -0.06, DataDB.classes[GameState.class_id].sprite)
	var title := lettering(page, "通关成功" if victory else "挑战失败",
			Rect2(370, 320, 540, 105), 66, Color("#FF9CB2") if victory else Color("#BDD8D2"))
	title.add_theme_constant_override("outline_size", 8)
	title.add_theme_color_override("font_outline_color", DoodleTheme.INK)
	lettering(page, "第%d幕 · %s   %d/15层   A%d" % [GameState.act_index,
			DataDB.acts[GameState.biome_id].name, GameState.route.size(), GameState.ascension],
			Rect2(330, 424, 620, 39), 22)
	action("再来一局", "pink", Rect2(509, 485, 262, 61), restart_requested.emit)
	action("返回标题", "mint", Rect2(535, 569, 210, 49), title_requested.emit)


func _confetti() -> void:
	var colors := [Color("#F4A0AF"), Color("#89CDB2"), Color("#EEC867"), Color("#9CCFDF")]
	for i in 54:
		var side := -1 if i % 2 == 0 else 1
		var at := Vector2(640 + side * (183 + i * 73 % 377), 66 + i * 127 % 566)
		if i % 4 == 0:
			DoodleTheme.sparkle(page, at, 6 + i % 7, colors[i % 3])
		else:
			page.draw_line(at, at + Vector2(5 * side, 9).rotated(i), colors[i % 4], 5, true)
