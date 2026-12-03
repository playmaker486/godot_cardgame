class_name CardView
extends Control

const BASE := Vector2(156, 224)
const FRAME := Rect2(30, 23, 102, 102)
const GOLD := Color("#E6AE38")

var card: Dictionary
var upgraded := false
var affordable := true
var highlighted := false
var motion: Tween
const KEYWORDS := {"exhaust": "消耗", "ethereal": "虚无", "retain": "保留", "innate": "固有",
	"sly": "狡黠", "replay": "重演", "unplayable": "禁用"}

var art: Texture2D
var copy_id := -1
var description := ""
var body: StyleBoxFlat
var ribbon: StyleBoxFlat
var capsule: StyleBoxFlat
var bold := FontVariation.new()


func configure(copy: Dictionary) -> void:
	custom_minimum_size = BASE
	size = BASE
	pivot_offset = BASE / 2
	mouse_filter = MOUSE_FILTER_IGNORE
	body = DoodleTheme.paper_box()
	capsule = DoodleTheme.paper_box(DoodleTheme.PAPER, 7, Vector2.ZERO)
	capsule.set_border_width_all(1)
	capsule.shadow_size = 0
	bold.base_font = DoodleTheme.font
	bold.variation_embolden = 0.45
	update_copy(copy)


func update_copy(copy: Dictionary) -> void:
	copy_id = copy.get("instance_id", -1)
	upgraded = copy.get("upgraded", false)
	card = DataDB.get_card(copy.id, upgraded, copy.get("enchantment", ""))
	card.cost = copy.get("display_cost", card.cost)
	art = DataDB.texture(card.art)
	ribbon = DoodleTheme.paper_box(DoodleTheme.CARD_COLORS.get(card.type, DoodleTheme.PAPER), 9, Vector2.ZERO)
	ribbon.set_border_width_all(0)
	ribbon.shadow_size = 0
	ribbon.corner_radius_bottom_left = 0
	ribbon.corner_radius_bottom_right = 0
	description = str(card.short_desc).get_slice("\n", 0)
	for effect: Dictionary in card.effects:
		if effect.get("forged_power", false) and copy.has("forged_power"):
			description = "伤害%d" % (int(effect.amount) + int(copy.forged_power))
		elif effect.has("claw_scale") and copy.has("claw_bonus"):
			var hits := "×%d" % int(effect.hits) if effect.get("hits", 1) > 1 else ""
			description = "伤害%d%s / 本战爪击+%d" % [int(effect.amount) + int(copy.claw_bonus), hits, int(effect.claw_scale)]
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
	if art:
		draw_texture_rect(art, FRAME, false)
	if int(card.cost) >= -1 and "unplayable" not in card.keywords:
		var at := Vector2(14, 15)
		draw_circle(at, 16, ink, true, -1, true)
		draw_circle(at, 13.5, ribbon.bg_color if affordable else Color("#C6ACAA"), true, -1, true)
		var cost := "X" if int(card.cost) == -1 else str(int(card.cost))
		draw_string(bold, Vector2(-2,22), cost, HORIZONTAL_ALIGNMENT_CENTER, 32, 18, ink)
	if card.star_cost > 0:
		var badge := Rect2(3, 35, 24, 32)
		_capsule(badge, Color("#FFE4A1"))
		DoodleTheme.Icons.draw(self, "star", badge.position + Vector2(12,9), 15)
		draw_string(bold, Vector2(3,62), str(int(card.star_cost)), HORIZONTAL_ALIGNMENT_CENTER, 24, 13, ink)
	var stamp: Dictionary = DataDB.enchantments.get(card.get("enchantment", ""), {})
	if not stamp.is_empty():
		var tint := Color(stamp.color)
		_capsule(Rect2(99, 22, 53, 20), tint.lightened(0.65))
		DoodleTheme.Icons.draw(self, "enchant", Vector2(109,32), 13, tint)
		draw_string(bold, Vector2(117,37), stamp.name, HORIZONTAL_ALIGNMENT_LEFT, 32, 13, ink)
	var title := str(card.name)
	var points := 21
	while points > 14 and bold.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > 146:
		points -= 1
	draw_string(bold, Vector2(4, 150), title, HORIZONTAL_ALIGNMENT_CENTER, 148, points, ink)
	var lines := description.split(" / ")
	var baseline := 178 - (lines.size() - 1) * 8
	for line in lines:
		var text_size := 14
		while text_size > 10 and DoodleTheme.font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x > 146:
			text_size -= 1
		draw_string(DoodleTheme.font, Vector2(5, baseline), line, HORIZONTAL_ALIGNMENT_CENTER, 146, text_size, ink)
		baseline += 16
	var keys: Array = card.keywords.filter(func(key): return KEYWORDS.has(key))
	var x := (BASE.x - keys.size() * 35 + 3) * 0.5
	for key in keys:
		_capsule(Rect2(x, 200, 32, 17), ribbon.bg_color.lightened(0.72))
		draw_string(bold, Vector2(x,213), KEYWORDS[key], HORIZONTAL_ALIGNMENT_CENTER, 32, 12, ink)
		x += 35


func _capsule(rect: Rect2, tint: Color) -> void:
	capsule.bg_color = tint
	draw_style_box(capsule, rect)
