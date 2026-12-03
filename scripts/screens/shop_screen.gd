extends "res://scripts/screens/sketchbook_page.gd"

signal completed

const CARD_PRICE := {"common": 55, "uncommon": 80, "rare": 145}
const RELIC_PRICE := {"common": 130, "uncommon": 170, "rare": 220, "shop": 150}
const POTION_PRICE := {"common": 40, "uncommon": 55, "rare": 75}

var offers: Array[Dictionary] = []
var remove_button: Button
var stamp_button: Button


func _ready() -> void:
	super()
	add_hud()
	hud.potion_discarded.connect(_refresh)
	lettering(page, "文具杂货铺", Rect2(28, 128, 229, 54), 35)
	illustration(page, "npc_shopkeeper.png", Rect2(20, 200, 240, 297))
	action("离开", "mint", Rect2(65, 598, 153, 52), completed.emit)
	var cards := DataDB.cards_for_class(GameState.class_id, CARD_PRICE.keys())
	var shared := DataDB.cards_for_class("colorless", CARD_PRICE.keys())
	GameState.shuffle(cards)
	GameState.shuffle(shared)
	var stock := cards.slice(0, 5) + shared.slice(0, 2)
	var sale := GameState.rng.randi_range(0, stock.size() - 1)
	for i in stock.size():
		var id: String = stock[i]
		var price := int(CARD_PRICE[DataDB.cards[id].rarity])
		if i == sale:
			price = roundi(price * 0.5)
		_offer("card", id, price, Rect2(270 + i * 140, 105, 130, 213), i == sale)
	var relics := GameState.relic_pool("shop")
	GameState.shuffle(relics)
	var ordinary := GameState.relic_pool("common") + GameState.relic_pool("uncommon") + GameState.relic_pool("rare")
	GameState.shuffle(ordinary)
	if not relics.is_empty():
		ordinary.push_front(relics.pop_back())
	ordinary.append_array(relics)
	for i in mini(3, ordinary.size()):
		var id: String = ordinary[i]
		_offer("relic", id, RELIC_PRICE[DataDB.relics[id].tier], Rect2(270 + i * 325, 351, 306, 78))
	var potions := DataDB.potions.keys().filter(func(id): return DataDB.potions[id].get("class_id", GameState.class_id) == GameState.class_id)
	GameState.shuffle(potions)
	for i in mini(3, potions.size()):
		var id: String = potions[i]
		_offer("potion", id, POTION_PRICE[DataDB.potions[id].rarity], Rect2(270 + i * 325, 452, 306, 78))
	remove_button = action("", "pink", Rect2(310, 590, 405, 57), _service.bind("remove_card"))
	stamp_button = action("", "butter", Rect2(773, 590, 405, 57), _service.bind("enchant_card"))
	_refresh()


func _offer(kind: String, id: String, base: int, at: Rect2, sale := false) -> void:
	var offer := {"kind": kind, "id": id, "base": base, "sold": false}
	var tile := action("", "paper", at, _buy.bind(offer))
	offer.button = tile
	var entry: Dictionary
	var price_rect: Rect2
	if kind == "card":
		entry = DataDB.cards[id]
		var view := Card.new()
		tile.add_child(view)
		view.configure({"id": id})
		view.pivot_offset = Vector2.ZERO
		view.position = Vector2(5, 4)
		view.scale = Vector2.ONE * 0.77
		price_rect = Rect2(4, 177, 122, 31)
		if sale:
			var tag := lettering(tile, "5折", Rect2(81, -10, 49, 28), 17)
			tag.add_theme_stylebox_override("normal", DoodleTheme.paper_box(Color("#FFA8B8"), 8, Vector2(1, 2)))
			tag.rotation = 0.09
	else:
		entry = (DataDB.relics if kind == "relic" else DataDB.potions)[id]
		icon(tile, entry.get("icon", "potion"), Vector2(36, 36), 44, Color(entry.get("color", "#F1C96D")))
		lettering(tile, entry.name, Rect2(66, 9, 222, 31), 20)
		price_rect = Rect2(66, 39, 222, 28)
	offer.price_label = lettering(tile, "", price_rect, 17)
	tile.tooltip_text = entry.short_desc
	tile.accessibility_name = entry.name
	offers.append(offer)


func _refresh() -> void:
	hud.refresh()
	for offer in offers:
		var price := GameState.shop_price(offer.base)
		var full: bool = offer.kind == "potion" and GameState.potions.size() >= GameState.max_potions
		offer.button.disabled = offer.sold or GameState.gold < price or full
		offer.button.modulate.a = 0.42 if offer.sold else (0.74 if offer.button.disabled else 1.0)
		offer.price_label.text = "售罄" if offer.sold else "%d 金" % price
	var removal := GameState.shop_price(75 + GameState.remove_count * 25, "remove_card")
	var stamp := GameState.shop_price(90)
	remove_button.text = "删牌服务   %d 金" % removal
	stamp_button.text = "涂鸦附魔服务   %d 金" % stamp
	remove_button.disabled = GameState.gold < removal or GameState.deck.is_empty()
	stamp_button.disabled = GameState.gold < stamp or GameState.eligible_cards("enchant_card").is_empty()
	for service in [remove_button, stamp_button]:
		service.modulate.a = 0.63 if service.disabled else 1.0


func _buy(offer: Dictionary) -> void:
	if offer.sold or GameState.gold < GameState.shop_price(offer.base):
		return
	if offer.kind == "relic":
		for effect: Dictionary in GameState.relic_effects(offer.id, "pickup"):
			if effect.op in ["copy_card", "enchant_card"]:
				pick_card(DataDB.relics[offer.id].name, GameState.eligible_cards(effect.op, effect),
						func(index: int): _purchase(offer, index))
				return
	_purchase(offer)


func _purchase(offer: Dictionary, index := -1) -> void:
	var price := GameState.shop_price(offer.base)
	if offer.sold or GameState.gold < price:
		return
	var success := false
	match offer.kind:
		"card": success = GameState.add_card(offer.id)
		"potion": success = GameState.add_potion(offer.id)
		"relic": success = GameState.add_relic(offer.id, index)
	if success:
		GameState.spend_gold(price)
		offer.sold = true
		SfxManager.play("buff")
	_refresh()


func _service(op: String) -> void:
	var caption := "删牌服务" if op == "remove_card" else "涂鸦附魔服务"
	pick_card(caption, GameState.eligible_cards(op), func(index: int):
		if op == "remove_card":
			if GameState.remove_at_shop(index):
				SfxManager.play("click")
		else:
			var price := GameState.shop_price(90)
			var stamps := GameState.eligible_stamps(index)
			if GameState.gold >= price and not stamps.is_empty() and GameState.enchant_card(index, GameState.pick(stamps)):
				GameState.spend_gold(price)
				SfxManager.play("buff")
		_refresh()
	)
