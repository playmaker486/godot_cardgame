class_name RewardScreen
extends "res://scripts/screens/sketchbook_page.gd"

signal completed

var card_reward := true
var sticker_id := ""
var finished := false


func _ready() -> void:
	super()
	if not sticker_id.is_empty():
		_show_sticker()
	elif card_reward:
		_show_cards()
	else:
		action("继续", "mint", Rect2(535, 430, 210, 56), _finish)


func _show_cards() -> void:
	lettering(page, "卡牌奖励", Rect2(390, 112, 500, 86), 48)
	var pool := DataDB.cards.keys().filter(func(id): return DataDB.cards[id].rarity != "starter")
	GameState.shuffle(pool)
	for i in 3:
		var id: String = pool[i]
		var button := card_choice(page, {"id": id, "upgraded": false}, _take.bind(id))
		button.pivot_offset = Card.BASE / 2
		button.scale = Vector2.ONE * 1.12
		button.position = Vector2(640 - Card.BASE.x / 2 + (i - 1) * 244, 254)
	action("跳过", "butter", Rect2(550, 559, 180, 52), _finish)


func _show_sticker() -> void:
	lettering(page, "获得贴纸", Rect2(390, 118, 500, 80), 48)
	var badge := Control.new()
	page.add_child(badge)
	badge.position = Vector2(640, 325)
	badge.scale = Vector2.ONE * 4
	badge.mouse_filter = MOUSE_FILTER_IGNORE
	badge.draw.connect(func(): DoodleTheme.draw_sticker(badge, sticker_id, Vector2.ZERO))
	lettering(page, DataDB.relics[sticker_id].name, Rect2(400, 408, 480, 66), 32)
	action("继续", "mint", Rect2(535, 538, 210, 56), _continue_sticker)


func _continue_sticker() -> void:
	if not card_reward:
		_finish()
		return
	SfxManager.play("click")
	for child in page.get_children():
		page.remove_child(child)
		child.queue_free()
	_show_cards()


func _take(id: String) -> void:
	if not finished and GameState.add_card(id):
		finished = true
		SfxManager.play("buff")
		completed.emit()


func _finish() -> void:
	if not finished:
		finished = true
		SfxManager.play("click")
		completed.emit()
