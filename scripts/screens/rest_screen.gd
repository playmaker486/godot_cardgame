class_name RestScreen
extends "res://scripts/screens/sketchbook_page.gd"

signal completed

var finished := false


func _ready() -> void:
	super()
	add_hud()
	lettering(page, "休息茶会", Rect2(390, 105, 500, 84), 48)
	var gain := GameState.rest_heal_amount()
	var heal := _option("回复生命  +%d" % gain, "milk_tea", 338, "pink", _heal)
	heal.disabled = gain <= 0
	var upgrade := _option("升级卡牌 +", "quick_sketch", 672, "mint", _show_upgrades)
	upgrade.disabled = GameState.eligible_cards("upgrade_card").is_empty()
	for option in [heal, upgrade]:
		if option.disabled:
			option.modulate.a = 0.55
	action("离开", "paper", Rect2(557, 602, 166, 48), _finish)


func _option(caption: String, card_id: String, x: float, palette: String, callback: Callable) -> Button:
	var button := action("", palette, Rect2(x, 216, 270, 323), callback)
	button.accessibility_name = caption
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
	if not finished and GameState.rest_heal_amount() > 0:
		GameState.rest_heal()
		SfxManager.play("heal")
		_finish()


func _show_upgrades() -> void:
	pick_card("升级卡牌 +", GameState.eligible_cards("upgrade_card"), func(index: int):
		if not finished and GameState.upgrade_card(index):
			SfxManager.play("buff")
			_finish()
	)


func _finish() -> void:
	if not finished:
		finished = true
		completed.emit()
