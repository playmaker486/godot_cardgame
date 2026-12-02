class_name RestScreen
extends "res://scripts/screens/sketchbook_page.gd"

signal completed

var choices: Array[Control] = []
var finished := false


func _ready() -> void:
	super()
	add_hud()
	choices.append(lettering(page, "休息茶会", Rect2(390, 105, 500, 84), 48))
	var gain := GameState.rest_heal_amount()
	_option("回复生命  +%d" % gain, "milk_tea", 338, "pink", _heal)
	var upgrade := _option("升级卡牌", "quick_sketch", 672, "mint", _show_upgrades)
	upgrade.disabled = GameState.deck.all(func(copy): return copy.upgraded)
	if upgrade.disabled:
		upgrade.modulate = Color("#BFBFBF")


func _option(caption: String, card_id: String, x: float, palette: String, callback: Callable) -> Button:
	var button := action("", palette, Rect2(x, 223, 270, 323), callback)
	button.accessibility_name = caption
	choices.append(button)
	var frame := Panel.new()
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	button.add_child(frame)
	frame.position = Vector2(24, 22)
	frame.size = Vector2(222, 222)
	frame.add_theme_stylebox_override("panel", DoodleTheme.paper_box(Color.WHITE, 12, Vector2(1, 2)))
	illustration(frame, DataDB.get_card(card_id).art, Rect2(8, 8, 206, 206))
	lettering(button, caption, Rect2(0, 253, 270, 51), 27)
	return button


func _heal() -> void:
	if finished:
		return
	finished = true
	GameState.rest_heal()
	SfxManager.play("heal")
	completed.emit()


func _show_upgrades() -> void:
	SfxManager.play("click")
	for item in choices:
		item.hide()
	var heading := lettering(page, "升级卡牌", Rect2(390, 86, 500, 75), 38)
	var scroll := ScrollContainer.new()
	page.add_child(scroll)
	scroll.position = Vector2(191, 168)
	scroll.size = Vector2(898, 459)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	var margin := MarginContainer.new()
	for side in ["top", "bottom", "left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	scroll.add_child(margin)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 26)
	margin.add_child(grid)
	for i in GameState.deck.size():
		if not GameState.deck[i].upgraded:
			card_choice(grid, GameState.deck[i], _upgrade.bind(i))
	var back := action("返回", "butter", Rect2(560, 646, 160, 46), func():
		for item in choices:
			item.show()
		heading.queue_free()
		scroll.queue_free()
	)
	back.pressed.connect(back.queue_free)


func _upgrade(index: int) -> void:
	if not finished and GameState.upgrade_card(index):
		finished = true
		SfxManager.play("buff")
		completed.emit()
