class_name DeckOverlay
extends Control

signal closed

const Card = preload("res://scripts/combat/card_view.gd")
const GAP := 16
const CATEGORIES := {"shared": "无色与衍生", "relics": "贴纸遗物", "potions": "颜料药水", "enchantments": "涂鸦附魔"}

var sheet := Panel.new()
var grid := GridContainer.new()
var scroll := ScrollContainer.new()
var heading := Label.new()
var tabs := HBoxContainer.new()
var close_button: Button
var cell_width := Card.BASE.x
var catalog := false
var closing := false


func open_pile(caption: String, cards: Array, as_gallery := false) -> void:
	_prepare("%s  ·  %d" % [caption, cards.size()], false)
	for copy in cards:
		_card(copy, 0.84 if as_gallery else 1.0)
	_layout()


func open_picker(caption: String, deck_indices_or_cards: Array, on_picked: Callable) -> void:
	_prepare(caption, true)
	var used := []
	for item in deck_indices_or_cards:
		var index := -1
		if item is int:
			index = item
		elif item is Dictionary or item is String:
			# Prefer the actual copy when several deck entries have identical values.
			for i in GameState.deck.size():
				if i not in used and is_same(GameState.deck[i], item):
					index = i
					break
			if index == -1:
				for i in GameState.deck.size():
					var copy := GameState.deck[i]
					if i not in used and (copy == item if item is Dictionary else copy.id == item):
						index = i
						break
		if index >= 0 and index < GameState.deck.size() and index not in used:
			used.append(index)
			_card(GameState.deck[index], 1.0, _pick.bind(on_picked, index))
	_layout()


func open_entries(caption: String, category: String, ids: Array, picked: Callable) -> void:
	_prepare(caption, true)
	for id: String in ids:
		_entry(category, id, _pick.bind(picked, id))
	_layout()


func open_compendium() -> void:
	catalog = true
	_prepare("全图鉴", false)
	var categories := {}
	for hero: Dictionary in DataDB.classes.values():
		categories[hero.id] = hero.name
	categories.merge(CATEGORIES)
	for id: String in categories:
		var tab := DoodleTheme.button(categories[id], "paper")
		tab.add_theme_font_size_override("font_size", 17)
		tab.custom_minimum_size = Vector2(107, 40)
		tab.set_meta("category", id)
		tabs.add_child(tab)
		tab.pressed.connect(_browse.bind(id))
	_browse(categories.keys()[0])


func _prepare(caption: String, picking: bool) -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	z_index = 200
	sheet.add_theme_stylebox_override("panel", DoodleTheme.paper_box(DoodleTheme.PAPER, 18, Vector2(5, 6)))
	add_child(sheet)
	heading.text = caption
	heading.add_theme_font_size_override("font_size", 28)
	heading.add_theme_font_override("font", DoodleTheme.button_font)
	heading.add_theme_color_override("font_color", DoodleTheme.INK)
	heading.position = Vector2(28, 14)
	sheet.add_child(heading)
	sheet.add_child(tabs)
	tabs.position = Vector2(28, 69)
	tabs.add_theme_constant_override("separation", 10)
	close_button = DoodleTheme.button("取消" if picking else "关闭", "mint")
	sheet.add_child(close_button)
	close_button.pressed.connect(_close)
	close_button.grab_focus()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	sheet.add_child(scroll)
	var margin := MarginContainer.new()
	for side in ["top", "bottom", "left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	scroll.add_child(margin)
	margin.add_child(grid)
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	resized.connect(_layout)


func _browse(category: String) -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	for tab: Button in tabs.get_children():
		var selected: bool = tab.get_meta("category") == category
		var palette := "butter" if selected else "paper"
		tab.add_theme_stylebox_override("normal", DoodleTheme.button_box(palette))
		tab.add_theme_stylebox_override("hover", DoodleTheme.button_box(palette))
	if category in ["relics", "potions", "enchantments"]:
		for id: String in DataDB.get(category):
			_entry(category, id)
	else:
		for card: Dictionary in DataDB.cards.values():
			if card.class_id == category or (category == "shared" and card.class_id not in DataDB.classes):
				_card({"id": card.id}, 1.0)
	heading.text = "全图鉴  ·  %d" % grid.get_child_count()
	scroll.scroll_vertical = 0
	_layout()


func _card(copy: Dictionary, zoom: float, picked := Callable()) -> void:
	var slot: Control
	if picked.is_valid():
		var button := Button.new()
		button.flat = true
		button.accessibility_name = DataDB.get_card(copy.id, copy.get("upgraded", false)).name
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		button.pressed.connect(picked)
		slot = button
	else:
		slot = Control.new()
		slot.mouse_filter = MOUSE_FILTER_IGNORE
	slot.custom_minimum_size = (Card.BASE * zoom).ceil()
	cell_width = slot.custom_minimum_size.x
	grid.add_child(slot)
	var view := Card.new()
	slot.add_child(view)
	view.configure(copy)
	view.pivot_offset = Vector2.ZERO
	view.scale = Vector2.ONE * zoom
	if slot is Button:
		var highlight := func():
			view.highlighted = slot.has_focus() or slot.is_hovered()
			view.queue_redraw()
		slot.mouse_entered.connect(highlight)
		slot.mouse_exited.connect(highlight)
		slot.focus_entered.connect(highlight)
		slot.focus_exited.connect(highlight)


func _entry(category: String, id: String, picked := Callable()) -> void:
	var entry: Dictionary = DataDB.get(category)[id]
	var tile := DoodleTheme.button("", "paper")
	tile.custom_minimum_size = Vector2(244, 135)
	cell_width = 244
	grid.add_child(tile)
	tile.accessibility_name = entry.name + " · " + entry.short_desc
	if picked.is_valid():
		tile.pressed.connect(picked)
	else:
		tile.mouse_filter = MOUSE_FILTER_IGNORE
		tile.focus_mode = FOCUS_NONE
	var kind: String = entry.get("icon", "potion" if category == "potions" else "enchant")
	tile.draw.connect(func(): DoodleTheme.Icons.draw(tile, kind, Vector2(34, 35), 39, Color(entry.get("color", "#FFE39A"))))
	var name_label := Label.new()
	name_label.text = entry.name
	name_label.position = Vector2(63, 17)
	name_label.add_theme_font_override("font", DoodleTheme.button_font)
	name_label.add_theme_font_size_override("font_size", 21)
	name_label.add_theme_color_override("font_color", DoodleTheme.INK)
	tile.add_child(name_label)
	var desc := Label.new()
	desc.text = entry.short_desc
	desc.position = Vector2(15, 60)
	desc.size = Vector2(213, 65)
	desc.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	desc.add_theme_font_size_override("font_size", 16)
	desc.add_theme_color_override("font_color", DoodleTheme.INK)
	tile.add_child(desc)


func _layout() -> void:
	sheet.size = Vector2(minf(size.x - 50, 1140 if catalog else 980), minf(size.y - 48, 664 if catalog else 610))
	sheet.position = (size - sheet.size) / 2
	close_button.position = Vector2(sheet.size.x - 110, 16)
	close_button.size = Vector2(82, 38)
	scroll.position = Vector2(24, 126 if catalog else 68)
	scroll.size = sheet.size - scroll.position - Vector2(20, 15)
	var usable := scroll.size.x - 24 - scroll.get_v_scroll_bar().get_combined_minimum_size().x
	grid.columns = maxi(1, floori((usable + GAP) / (cell_width + GAP)))


func _pick(callback: Callable, value: Variant) -> void:
	if not closing:
		_close()
		callback.call(value)


func _close() -> void:
	if closing:
		return
	closing = true
	hide()
	SfxManager.play("click")
	closed.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	if not closing and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
