class_name CardView
extends Control

const BASE := Vector2(156, 224)
const FRAME := Rect2(20, 23, 116, 116)
const GOLD := Color("#E6AE38")

var card: Dictionary
var upgraded := false
var affordable := true
var highlighted := false
var motion: Tween
var art := TextureRect.new()
var body: StyleBoxFlat
var ribbon: StyleBoxFlat
var exhaust_badge: StyleBoxFlat
var bold := FontVariation.new()


func configure(copy: Dictionary) -> void:
	upgraded = copy.upgraded
	card = DataDB.get_card(copy.id, upgraded)
	custom_minimum_size = BASE
	size = BASE
	pivot_offset = BASE / 2
	mouse_filter = MOUSE_FILTER_IGNORE
	body = DoodleTheme.paper_box()
	ribbon = DoodleTheme.paper_box(DoodleTheme.CARD_COLORS[card.type], 9, Vector2.ZERO)
	ribbon.set_border_width_all(0)
	ribbon.shadow_size = 0
	ribbon.corner_radius_bottom_left = 0
	ribbon.corner_radius_bottom_right = 0
	if card.exhaust:
		exhaust_badge = DoodleTheme.paper_box(Color("#DFD1F3"), 7, Vector2.ZERO)
		exhaust_badge.set_border_width_all(2)
		exhaust_badge.shadow_size = 0
	bold.base_font = DoodleTheme.font
	bold.variation_embolden = 0.45
	art.texture = DataDB.texture(card.art)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.position = FRAME.position
	art.size = FRAME.size
	art.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(art)
	queue_redraw()


func pose(at: Vector2, angle: float, zoom: float, raised: bool) -> void:
	stop_motion()
	highlighted = raised
	queue_redraw()
	motion = create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	motion.tween_property(self, "position", at, 0.20)
	motion.tween_property(self, "rotation", angle, 0.20)
	motion.tween_property(self, "scale", Vector2.ONE * zoom, 0.20)


func stop_motion() -> void:
	if motion:
		motion.kill()


func fly_to(destination: Vector2) -> void:
	stop_motion()
	var start := position
	var middle := (start + destination) * 0.5 + Vector2(0, -70)
	motion = create_tween().set_parallel()
	motion.tween_method(func(t: float): position = start.bezier_interpolate(middle, middle, destination, t), 0.0, 1.0, 0.28)
	motion.tween_property(self, "rotation", rotation + 0.18, 0.28)
	motion.tween_property(self, "scale", Vector2.ONE * 0.28, 0.28)
	motion.tween_property(self, "modulate:a", 0.0, 0.15).set_delay(0.13)
	motion.chain().tween_callback(queue_free)


func _draw() -> void:
	if card.is_empty():
		return
	var ink := DoodleTheme.INK
	body.draw(get_canvas_item(), Rect2(Vector2.ZERO, BASE))
	if upgraded or highlighted:
		var edge := GOLD if upgraded else Color("#FFE6A4")
		draw_rect(Rect2(4, 7, 148, 210), edge, false, 3, true)
	ribbon.draw(get_canvas_item(), Rect2(4, 3, 148, 18))
	draw_line(Vector2(5, 21), Vector2(150, 20), ink, 2, true)
	draw_rect(FRAME.grow(2), ink)
	draw_rect(FRAME, Color.WHITE)
	# Keep the cost medallion clear of the square illustration.
	draw_circle(Vector2(13, 12), 18, ink, true, -1, true)
	draw_circle(Vector2(13, 11), 15, Color("#BB777C") if not affordable else ribbon.bg_color, true, -1, true)
	var cost := str(int(card.cost))
	draw_string_outline(bold, Vector2(-5, 19), cost, HORIZONTAL_ALIGNMENT_CENTER, 36, 21, 4, ink)
	draw_string(bold, Vector2(-5, 19), cost, HORIZONTAL_ALIGNMENT_CENTER, 36, 21, Color.WHITE)
	if card.exhaust:
		exhaust_badge.draw(get_canvas_item(), Rect2(110, 2, 39, 19))
		draw_string(bold, Vector2(110, 16), "消耗", HORIZONTAL_ALIGNMENT_CENTER, 39, 12, ink)
	else:
		for x in [117, 135]:
			DoodleTheme.sparkle(self, Vector2(x, 11), 5 if upgraded else 3, Color.WHITE)
	var title: String = card.name.trim_suffix("+")
	var width := bold.get_string_size(str(card.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
	var origin := Vector2(roundf((BASE.x - width) / 2), 162)
	draw_string(bold, origin, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, ink)
	if upgraded:
		origin.x += bold.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
		draw_string(bold, origin, "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color("#54814B"))
	var lines := str(card.short_desc).split(" / ", true, 1)
	var baseline := 194 if lines.size() == 1 else 185
	for line in lines:
		draw_string(DoodleTheme.font, Vector2(3, baseline), line, HORIZONTAL_ALIGNMENT_CENTER, 150, 14, ink)
		baseline += 18
