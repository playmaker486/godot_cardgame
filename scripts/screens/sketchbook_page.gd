extends Control

const Card = preload("res://scripts/combat/card_view.gd")
const Overlay = preload("res://scripts/screens/deck_overlay.gd")
const HERO_ART := "res://assets/art/base/hero_base.png"

var content := Control.new()
var page := Control.new()
var hud_box: StyleBoxFlat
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
	hud_box = DoodleTheme.paper_box(DoodleTheme.PAPER, 14, Vector2(2, 3))
	var deck := DoodleTheme.button("卡组 %d" % GameState.deck.size(), "butter")
	content.add_child(deck)
	deck.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	deck.offset_left = -166
	deck.offset_right = -42
	deck.offset_top = 26
	deck.offset_bottom = 66
	deck.pressed.connect(open_deck.bind("卡组", GameState.deck))
	queue_redraw()


func open_deck(caption: String, cards: Array, as_gallery := false) -> void:
	if is_instance_valid(overlay):
		return
	SfxManager.play("click")
	content.focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED
	overlay = Overlay.new()
	add_child(overlay)
	overlay.open_pile(caption, cards, as_gallery)
	overlay.closed.connect(func():
		content.focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED
		overlay = null
	)


func action(caption: String, palette: String, at: Rect2, callback: Callable) -> Button:
	var button := DoodleTheme.button(caption, palette)
	button.add_theme_font_size_override("font_size", 24)
	page.add_child(button)
	button.position = at.position
	button.size = at.size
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


func portrait(at: Vector2, width: float, angle: float) -> void:
	var frame := Panel.new()
	page.add_child(frame)
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	frame.position = at
	frame.size = Vector2.ONE * width
	frame.pivot_offset = frame.size / 2
	frame.rotation = angle
	frame.add_theme_stylebox_override("panel", DoodleTheme.paper_box(Color.WHITE, 24, Vector2(6, 7)))
	illustration(frame, HERO_ART, Rect2(Vector2.ONE * 14, frame.size - Vector2.ONE * 28))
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
	DoodleTheme.draw_paper(self)
	if hud_box:
		DoodleTheme.draw_hud(self, hud_box, GameState.hp, maxi(1, GameState.route.size()))
