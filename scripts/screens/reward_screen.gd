class_name RewardScreen
extends "res://scripts/screens/sketchbook_page.gd"

signal completed

var card_reward := true
var boss_relic_mode := false
var gold_amount := 0
var potion_id := ""
var sticker_id := ""
var finished := false
var cards: Array = []
var card_buttons: Array[Button] = []
var potion_button: Button


func _ready() -> void:
	super()
	add_hud()
	if boss_relic_mode:
		_boss_offers()
		return
	lettering(page, "冒险收获", Rect2(390, 96, 500, 66), 42)
	var loot: Array[Dictionary] = []
	if gold_amount > 0:
		loot.append({"label": "%d 金币" % gold_amount, "icon": "gold", "action": _gold})
	if potion_id != "":
		var potion: Dictionary = DataDB.potions[potion_id]
		loot.append({"label": potion.name, "icon": "potion", "color": potion.color, "action": _potion, "hint": potion.short_desc})
	if sticker_id != "":
		var sticker: Dictionary = DataDB.relics[sticker_id]
		loot.append({"label": sticker.name, "icon": sticker.icon, "action": _sticker, "hint": sticker.short_desc})
	var y := 180 if card_reward else 311
	for i in loot.size():
		var item: Dictionary = loot[i]
		var button := action("", "butter", Rect2(640 - loot.size() * 145 + i * 290 + 8, y, 274, 62))
		button.accessibility_name = item.label
		button.tooltip_text = item.get("hint", "")
		button.pressed.connect(item.action.bind(button))
		icon(button, item.icon, Vector2(40, 30), 39, Color(item.get("color", "#FFD166")))
		lettering(button, item.label, Rect2(69, 8, 193, 44), 22)
		if item.icon == "potion":
			potion_button = button
	if potion_button:
		hud.potion_discarded.connect(_potion_slots)
		_potion_slots()
	if card_reward:
		lettering(page, "卡牌奖励", Rect2(490, 260, 300, 45), 27)
		cards = GameState.roll_card_rewards()
		for i in cards.size():
			var id: String = cards[i]
			var button := card_choice(page, {"id": id, "upgraded": false}, _take_card.bind(id))
			button.position = Vector2(640 - Card.BASE.x / 2 + (i - (cards.size() - 1) / 2.0) * 202, 323)
			card_buttons.append(button)
		card_buttons.append(action("跳过卡牌", "paper", Rect2(553, 566, 174, 46), _close_cards))
	action("继续", "mint", Rect2(1011, 610, 176, 54), _finish)


func _gold(button: Button) -> void:
	if gold_amount > 0:
		GameState.add_gold(gold_amount)
		gold_amount = 0
		_claimed(button)


func _potion_slots() -> void:
	potion_button.disabled = potion_id.is_empty() or GameState.potions.size() >= GameState.max_potions
	potion_button.modulate.a = 0.5 if potion_button.disabled else 1.0


func _potion(button: Button) -> void:
	if GameState.add_potion(potion_id):
		potion_id = ""
		_claimed(button)


func _sticker(button: Button) -> void:
	if GameState.add_relic(sticker_id):
		sticker_id = ""
		_claimed(button)


func _claimed(button: Button) -> void:
	button.disabled = true
	button.modulate.a = 0.42
	hud.refresh()
	SfxManager.play("buff")


func _take_card(id: String) -> void:
	if card_reward and GameState.add_card(id):
		SfxManager.play("buff")
		_close_cards()
		hud.refresh()


func _close_cards() -> void:
	card_reward = false
	for button in card_buttons:
		button.disabled = true
		button.modulate.a = 0.45
	card_buttons.back().hide()


func _boss_offers() -> void:
	lettering(page, "首领贴纸", Rect2(390, 117, 500, 80), 46)
	var stickers := GameState.roll_boss_relics()
	for i in stickers.size():
		var id: String = stickers[i]
		var sticker: Dictionary = DataDB.relics[id]
		var tile := action("", ["pink", "butter", "mint"][i], Rect2(144 + i * 343, 247, 308, 281), _boss_pick.bind(id))
		tile.accessibility_name = sticker.name
		icon(tile, sticker.icon, Vector2(154, 74), 94)
		lettering(tile, sticker.name, Rect2(6, 131, 296, 47), 28)
		var desc := lettering(tile, sticker.short_desc, Rect2(20, 186, 268, 73), 18)
		desc.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY


func _boss_pick(id: String) -> void:
	if not finished and GameState.add_relic(id):
		SfxManager.play("buff")
		_finish()


func _finish() -> void:
	if not finished:
		finished = true
		completed.emit()
