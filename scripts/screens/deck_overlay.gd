class_name DeckOverlay
extends Control

const Card = preload("res://scripts/combat/card_view.gd")
const GRID_PADDING := 14
const COLUMN_GAP := 20
const GALLERY_SCALE := 0.8

signal closed

var sheet := Panel.new()
var grid := GridContainer.new()
var scroll := ScrollContainer.new()
var close_button: Button
var gallery := false


func open_pile(caption: String, cards: Array, as_gallery := false) -> void:
	gallery = as_gallery
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	z_index = 200
	sheet.add_theme_stylebox_override("panel", DoodleTheme.paper_box(DoodleTheme.PAPER, 18, Vector2(6, 7)))
	add_child(sheet)
	var title := Label.new()
	title.text = "%s %d" % [caption, cards.size()]
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", DoodleTheme.INK)
	title.position = Vector2(28, 15)
	sheet.add_child(title)
	close_button = DoodleTheme.button("关闭", "mint")
	sheet.add_child(close_button)
	close_button.pressed.connect(_close)
	close_button.grab_focus()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sheet.add_child(scroll)
	var padding := MarginContainer.new()
	for side in ["top", "bottom", "left", "right"]:
		padding.add_theme_constant_override("margin_" + side, GRID_PADDING)
	scroll.add_child(padding)
	padding.add_child(grid)
	grid.add_theme_constant_override("h_separation", COLUMN_GAP)
	grid.add_theme_constant_override("v_separation", 14 if gallery else 19)
	for copy: Dictionary in cards:
		var view := Card.new()
		if gallery:
			var slot := Control.new()
			slot.custom_minimum_size = (Card.BASE * GALLERY_SCALE).ceil()
			slot.mouse_filter = MOUSE_FILTER_IGNORE
			grid.add_child(slot)
			slot.add_child(view)
		else:
			grid.add_child(view)
		view.configure(copy)
		if gallery:
			view.pivot_offset = Vector2.ZERO
			view.scale = Vector2.ONE * GALLERY_SCALE
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	sheet.size = Vector2(minf(size.x - 64, 960), minf(size.y - 72, 600))
	if gallery:
		sheet.size.y = minf(size.y - 28, 690)
	sheet.position = (size - sheet.size) / 2
	close_button.position = Vector2(sheet.size.x - 105, 15)
	close_button.size = Vector2(78, 38)
	scroll.position = Vector2(30, 70)
	scroll.size = sheet.size - Vector2(55, 92)
	var cell_width := ceilf(Card.BASE.x * GALLERY_SCALE) if gallery else Card.BASE.x
	var inner_width := scroll.size.x - 2 * GRID_PADDING - scroll.get_v_scroll_bar().get_combined_minimum_size().x
	grid.columns = maxi(1, floori((inner_width + COLUMN_GAP) / (cell_width + COLUMN_GAP)))


func _close() -> void:
	SfxManager.play("click")
	closed.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
