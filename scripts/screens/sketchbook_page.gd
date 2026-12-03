extends Control

const Card = preload("res://scripts/combat/card_view.gd")
const Overlay = preload("res://scripts/screens/deck_overlay.gd")
const HERO_ART := "res://assets/art/base/hero_base.png"

var content := Control.new()
var page := Control.new()
var hud: RunHUD
var overlay: Overlay


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(content)
	content.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	content.add_child(page)
	page.set_anchors_and_offsets_preset(PRESET_CENTER)
	page.offset_left = -640
	page.offset_right = 640
	page.offset_top = -360
	page.offset_bottom = 360
	page.mouse_filter = MOUSE_FILTER_IGNORE


func add_hud() -> void:
	hud = RunHUD.new()
	content.add_child(hud)
	hud.deck_requested.connect(func(): open_deck("卡组", GameState.deck))
	queue_redraw()


func open_deck(caption: String, cards: Array, as_gallery := false) -> void:
	if begin_overlay():
		overlay.open_pile(caption, cards, as_gallery)


func pick_card(caption: String, indices: Array, picked: Callable) -> void:
	if begin_overlay():
		overlay.open_picker(caption, indices, picked)


func begin_overlay() -> bool:
	if is_instance_valid(overlay):
		return false
	SfxManager.play("click")
	var previous_focus := get_viewport().gui_get_focus_owner()
	content.focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED
	content.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	overlay = Overlay.new()
	add_child(overlay)
	overlay.closed.connect(func():
		content.focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED
		content.mouse_behavior_recursive = MOUSE_BEHAVIOR_INHERITED
		overlay = null
		if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree():
			previous_focus.grab_focus()
	)
	return true


func icon(parent: Control, kind: String, at: Vector2, diameter: float, tint := Color("#91D8EB")) -> void:
	var drawing := Control.new()
	parent.add_child(drawing)
	drawing.mouse_filter = MOUSE_FILTER_IGNORE
	drawing.position = at - Vector2.ONE * diameter / 2
	drawing.size = Vector2.ONE * diameter
	drawing.draw.connect(func(): DoodleTheme.Icons.draw(drawing, kind, drawing.size / 2, diameter, tint))


func choice_row(caption: String, hint: String, kind: String, palette: String, at: Rect2, callback: Callable) -> Button:
	var row := action("", palette, at, callback)
	row.accessibility_name = caption + " · " + hint
	icon(row, kind, Vector2(45, at.size.y / 2), 43)
	var name_label := lettering(row, caption, Rect2(86, 8, at.size.x - 99, 40), 25)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var effect := lettering(row, hint, Rect2(86, 47, at.size.x - 99, 29), 17)
	effect.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return row


func action(caption: String, palette: String, at: Rect2, callback := Callable()) -> Button:
	var button := DoodleTheme.button(caption, palette)
	button.add_theme_font_size_override("font_size", 24)
	page.add_child(button)
	button.position = at.position
	button.size = at.size
	if callback.is_valid():
		button.pressed.connect(callback)
	return button


func lettering(parent: Control, caption: String, at: Rect2, points: int, color := DoodleTheme.INK) -> Label:
	var label := Label.new()
	label.text = caption
	var face := FontVariation.new()
	face.base_font = DoodleTheme.font
	face.variation_embolden = 0.65
	label.add_theme_font_override("font", face)
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(label)
	label.position = at.position
	label.size = at.size
	return label


func illustration(parent: Control, path: String, at: Rect2) -> TextureRect:
	var image := TextureRect.new()
	image.texture = DataDB.texture(path)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(image)
	image.position = at.position
	image.size = at.size
	return image


func portrait(at: Vector2, width: float, angle: float, art := HERO_ART) -> void:
	var frame := Panel.new()
	page.add_child(frame)
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	frame.position = at
	frame.size = Vector2.ONE * width
	frame.pivot_offset = frame.size / 2
	frame.rotation = angle
	frame.add_theme_stylebox_override("panel", DoodleTheme.paper_box(Color.WHITE, 24, Vector2(6, 7)))
	illustration(frame, art, Rect2(Vector2.ONE * 14, frame.size - Vector2.ONE * 28))
	frame.draw.connect(func():
		var tape := PackedVector2Array([Vector2(-15, 31), Vector2(38, -13),
				Vector2(53, 1), Vector2(0, 46)])
		frame.draw_colored_polygon(tape, Color("#A7E7CA"))
		for i in 5:
			var p := Vector2(-6 + 10 * i, 28 - 8 * i)
			frame.draw_line(p, p + Vector2(9, 9), Color("#DDF8E7"), 3, true)
	)


func card_choice(parent: Control, copy: Dictionary, callback: Callable) -> Button:
	var button := Button.new()
	button.flat = true
	button.custom_minimum_size = Card.BASE
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.accessibility_name = DataDB.get_card(copy.id, copy.upgraded).name
	parent.add_child(button)
	var view := Card.new()
	button.add_child(view)
	view.configure(copy)
	var pose := func():
		var raised := button.is_hovered() or button.has_focus()
		view.pose(Vector2(0, -12 if raised else 0), 0, 1.05 if raised else 1.0, raised)
		button.z_index = 1 if raised else 0
	button.mouse_entered.connect(pose)
	button.mouse_exited.connect(pose)
	button.focus_entered.connect(pose)
	button.focus_exited.connect(pose)
	button.pressed.connect(callback)
	return button


func _draw() -> void:
	DoodleTheme.draw_paper(self, GameState.biome_id if hud else "")


class RunHUD extends Panel:
	signal deck_requested
	signal potion_requested(slot: int)
	signal potion_discarded

	var in_combat := false
	var deck: Button
	var hp_label: Label
	var gold_label: Label
	var ascension: Label
	var chapter: Label
	var relic_row := HBoxContainer.new()
	var rack := HBoxContainer.new()
	var tip := PanelContainer.new()
	var tip_row := HBoxContainer.new()
	var tip_text := Label.new()
	var discard: Button
	var pinned := false
	var inspected := -1
	var anchor_button: Button
	var last_relics: Array = []
	var last_potions: Array = []
	var last_slots := -1
	var locked := false


	func _ready() -> void:
		set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
		offset_left = 28
		offset_right = -28
		offset_top = 15
		offset_bottom = 75
		z_index = 105
		add_theme_stylebox_override("panel", DoodleTheme.paper_box())
		var left := HBoxContainer.new()
		add_child(left)
		left.anchor_right = 0.5
		left.offset_right = -145
		left.offset_left = 15
		left.offset_top = 8
		left.offset_bottom = 52
		left.add_theme_constant_override("separation", 7)
		hp_label = _counter(left, "heart")
		gold_label = _counter(left, "gold")
		ascension = _label(16)
		ascension.add_theme_stylebox_override("normal", DoodleTheme.paper_box(Color("#E3D6F1"), 8, Vector2.ZERO))
		ascension.size_flags_vertical = SIZE_SHRINK_CENTER
		left.add_child(ascension)
		var scroll := ScrollContainer.new()
		scroll.size_flags_horizontal = SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true
		scroll.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
				scroll.scroll_horizontal += 38 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -38
				scroll.accept_event()
		)
		left.add_child(scroll)
		scroll.add_child(relic_row)
		chapter = _label(20)
		add_child(chapter)
		chapter.set_anchors_and_offsets_preset(PRESET_CENTER)
		chapter.offset_left = -145
		chapter.offset_right = 145
		chapter.offset_top = -22
		chapter.offset_bottom = 22
		var right := HBoxContainer.new()
		add_child(right)
		right.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT)
		right.offset_left = -333
		right.offset_right = -14
		right.offset_top = -19
		right.offset_bottom = 19
		right.alignment = BoxContainer.ALIGNMENT_END
		right.add_theme_constant_override("separation", 12)
		right.add_child(rack)
		rack.add_theme_constant_override("separation", 2)
		deck = DoodleTheme.button("", "butter")
		deck.custom_minimum_size.x = 100
		deck.add_theme_font_size_override("font_size", 19)
		right.add_child(deck)
		deck.pressed.connect(func():
			_close_tip()
			deck_requested.emit()
		)
		var paper := DoodleTheme.paper_box(DoodleTheme.PAPER, 11, Vector2(1, 2))
		paper.content_margin_left = 10
		paper.content_margin_right = 10
		paper.content_margin_top = 5
		paper.content_margin_bottom = 5
		tip.add_theme_stylebox_override("panel", paper)
		add_child(tip)
		tip.add_child(tip_row)
		tip_row.add_child(tip_text)
		tip_text.add_theme_font_size_override("font_size", 15)
		tip_text.add_theme_color_override("font_color", DoodleTheme.INK)
		discard = DoodleTheme.button("丢弃", "pink")
		discard.add_theme_font_size_override("font_size", 15)
		tip_row.add_child(discard)
		discard.pressed.connect(func():
			if inspected >= 0 and GameState.remove_potion(inspected):
				_close_tip()
				refresh()
				potion_discarded.emit()
		)
		tip.hide()
		refresh()


	func _label(points: int) -> Label:
		var label := Label.new()
		label.add_theme_font_override("font", DoodleTheme.button_font)
		label.add_theme_font_size_override("font_size", points)
		label.add_theme_color_override("font_color", DoodleTheme.INK)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		return label


	func _counter(row: HBoxContainer, kind: String) -> Label:
		var icon := Control.new()
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		icon.custom_minimum_size.x = 25
		row.add_child(icon)
		icon.draw.connect(func(): DoodleTheme.Icons.draw(icon, kind, icon.size / 2, 25))
		var label := _label(19)
		row.add_child(label)
		return label


	func refresh(hp := GameState.hp) -> void:
		hp_label.text = "%d/%d" % [hp, GameState.max_hp]
		gold_label.text = str(GameState.gold)
		ascension.visible = GameState.ascension > 0
		ascension.text = " A%d " % GameState.ascension
		chapter.text = "第%d幕·%s  %d/15层" % [GameState.act_index,
				DataDB.acts[GameState.biome_id].name, maxi(1, GameState.route.size())]
		deck.text = "卡组 %d" % GameState.deck.size()
		if last_relics != GameState.relics:
			_clear_row(relic_row)
			last_relics = GameState.relics.duplicate()
			for id in GameState.relics:
				_slot(relic_row, DataDB.relics[id], -1)
		if last_potions != GameState.potions or last_slots != GameState.max_potions:
			_clear_row(rack)
			last_potions = GameState.potions.duplicate()
			last_slots = GameState.max_potions
			for i in last_slots:
				var entry: Dictionary = DataDB.potions[GameState.potions[i]] if i < GameState.potions.size() else {}
				_slot(rack, entry, i)
		set_locked(locked)


	func _clear_row(row: HBoxContainer) -> void:
		_close_tip()
		for child in row.get_children():
			row.remove_child(child)
			child.queue_free()


	func _slot(row: HBoxContainer, entry: Dictionary, slot: int) -> void:
		var item := Button.new()
		row.add_child(item)
		item.flat = true
		item.custom_minimum_size = Vector2(34, 34)
		item.size_flags_vertical = SIZE_SHRINK_CENTER
		item.draw.connect(func():
			if slot < 0:
				DoodleTheme.draw_sticker(item, entry.id, item.size / 2)
			else:
				DoodleTheme.Icons.draw(item, "potion", item.size / 2, 30, Color(entry.get("color", "#F4EFE5")))
		)
		if entry.is_empty():
			item.modulate.a = 0.32
			item.disabled = true
			return
		item.accessibility_name = "%s · %s" % [entry.name, entry.short_desc]
		item.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		item.mouse_entered.connect(func():
			if not pinned and not locked:
				_show_tip(item, slot, false)
		)
		item.mouse_exited.connect(func():
			if not pinned and anchor_button == item:
				_close_tip()
		)
		item.pressed.connect(func():
			if in_combat and slot >= 0:
				_close_tip()
				potion_requested.emit(slot)
			elif pinned and anchor_button == item:
				_close_tip()
			else:
				_show_tip(item, slot, true)
		)


	func _show_tip(item: Button, slot: int, pin: bool) -> void:
		pinned = pin
		inspected = slot
		anchor_button = item
		tip_text.text = item.accessibility_name
		discard.visible = pin and slot >= 0 and not in_combat
		tip.show()
		tip.reset_size()
		tip.position = Vector2(clampf(item.global_position.x - global_position.x, 0, size.x - tip.size.x), size.y + 4)


	func _close_tip() -> void:
		tip.hide()
		pinned = false
		inspected = -1
		anchor_button = null


	func _input(event: InputEvent) -> void:
		if not pinned:
			return
		if event.is_action_pressed("ui_cancel"):
			_close_tip()
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed:
			if not tip.get_global_rect().has_point(event.position) and not anchor_button.get_global_rect().has_point(event.position):
				_close_tip()


	func set_locked(value: bool) -> void:
		locked = value
		deck.disabled = locked
		for item: Button in rack.get_children() + relic_row.get_children():
			item.disabled = locked or item.accessibility_name.is_empty()
		if locked:
			_close_tip()
