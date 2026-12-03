class_name UnitView
extends Control

const Battle = preload("res://scripts/combat/combat_manager.gd")
const BASE := Vector2(240, 334)
const FEET := Vector2(120, 258)
const PINK := Color("#FF8496")
const BLUE := Color("#8BD4F0")
const MINT := Color("#97DDB7")
const BUTTER := Color("#FFE59B")
const STATUS := {"strength": BUTTER, "dexterity": MINT, "focus": BLUE, "vulnerable": PINK,
	"weak": BLUE, "frail": Color("#EDD0C3"), "poison": MINT, "doom": Color("#CCB6EB"),
	"thorns": MINT, "metallicize": Color("#CED8E3"), "artifact": BUTTER, "intangible": Color("#E1D5EF"),
	"ritual": PINK, "barricade": BLUE, "blur": BLUE}
const STATUS_COLUMNS := 5
const INTENT_ICONS := {"heal_self": "heart", "split_or_summon": "osty", "steal_gold": "gold",
	"add_status_card": "frail", "temp_strength": "strength"}

var stats: Dictionary
var intents: Array = []
var target_vulnerable := 0
var targeted := false
var is_hero := false
var is_osty := false
var active: Array = []
var actor := Control.new()
var sprite := TextureRect.new()
var flash := ShaderMaterial.new()
var motion: Tween
var hit_tween: Tween
var popup_count := 0
var thick := FontVariation.new()


func configure(id: String, slot: int, companion := false) -> void:
	is_osty = companion
	is_hero = slot < 0 and not is_osty
	size = BASE
	mouse_filter = MOUSE_FILTER_IGNORE
	actor.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(actor)
	var path: String
	if is_osty:
		path = "res://assets/art/sprites/osty_sprite.png"
		scale = Vector2.ONE * 0.62
	elif is_hero:
		path = DataDB.classes[GameState.class_id].sprite
	else:
		path = DataDB.enemies[id].art
	sprite.texture = DataDB.texture(path)
	set_process(false)
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.position = Vector2(0, 36)
	sprite.size = Vector2(240, 232)
	sprite.pivot_offset = FEET - sprite.position
	sprite.mouse_filter = MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = "shader_type canvas_item;
	uniform float whiten = 0.0;
	void fragment() { COLOR.rgb = mix(COLOR.rgb, vec3(1.0), whiten); }"
	flash.shader = shader
	sprite.material = flash
	actor.add_child(sprite)
	thick.base_font = DoodleTheme.font
	thick.variation_embolden = 0.5
	var idle := create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var beat := 0.92 + 0.11 * slot
	idle.tween_property(sprite, "scale", Vector2(0.985, 1.024), beat)
	idle.parallel().tween_property(sprite, "position:y", 33.0, beat)
	idle.tween_property(sprite, "scale", Vector2.ONE, beat)
	idle.parallel().tween_property(sprite, "position:y", 36.0, beat)


func display(values: Dictionary, upcoming: Array, vulnerability: int) -> void:
	stats = values.duplicate()
	stats.strength = int(stats.get("strength", 0)) + int(stats.get("temp_strength", 0))
	active = STATUS.keys().filter(func(key): return stats.get(key, 0) != 0)
	set_process(stats.get("doom", 0) >= stats.hp and stats.hp > 0)
	if is_osty:
		sprite.modulate.a = 1.0 if stats.hp > 0 else 0.42
	intents = upcoming
	target_vulnerable = vulnerability
	queue_redraw()


func _process(_delta: float) -> void:
	queue_redraw()


func lunge() -> void:
	if motion:
		motion.kill()
	var dir := 1 if is_hero or is_osty else -1
	motion = create_tween()
	motion.tween_property(actor, "position", Vector2(34 * dir, -8), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	motion.tween_property(actor, "position", Vector2.ZERO, 0.19).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func hit() -> void:
	if hit_tween:
		hit_tween.kill()
	flash.set_shader_parameter("whiten", 0.94)
	hit_tween = create_tween()
	for x: float in [-8, 6, -3, 0]:
		hit_tween.tween_property(sprite, "position:x", x, 0.035)
	hit_tween.parallel().tween_method(func(t: float): flash.set_shader_parameter("whiten", t), 0.94, 0.0, 0.10)
	for i in 3:
		var star := Control.new()
		star.mouse_filter = MOUSE_FILTER_IGNORE
		star.position = Vector2(122, 106)
		var radius := 9 + i * 1.5
		var tint: Color = [PINK, BUTTER, BLUE][i]
		star.draw.connect(func():
			DoodleTheme.sparkle(star, Vector2.ZERO, radius, DoodleTheme.INK)
			DoodleTheme.sparkle(star, Vector2.ZERO, radius * 0.73, tint)
		)
		add_child(star)
		var burst := star.create_tween().set_parallel()
		burst.tween_property(star, "position", star.position + Vector2.UP.rotated((i - 1) * 0.95) * 64, 0.32)
		burst.tween_property(star, "modulate:a", 0.0, 0.17).set_delay(0.15)
		burst.chain().tween_callback(star.queue_free)


func popup(kind: String, amount: int) -> void:
	if amount <= 0:
		return
	var label := Label.new()
	var prefix := "+"
	var color := BUTTER
	match kind:
		"damage":
			hit()
			prefix = "-"
			color = PINK
		"block", "absorbed":
			color = BLUE
			if kind == "absorbed":
				prefix = "-"
		"heal": color = MINT
	if kind in STATUS or kind in ["block", "absorbed"]:
		label.draw.connect(func():
			DoodleTheme.Icons.draw(label, kind, Vector2(-16, label.size.y / 2), 26)
		)
	label.text = prefix + str(amount)
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", thick)
	label.add_theme_font_size_override("font_size", 32)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", DoodleTheme.INK)
	label.add_theme_constant_override("outline_size", 6)
	label.z_index = 4
	add_child(label)
	var side := 1 if popup_count % 2 == 0 else -1
	popup_count += 1
	var start := Vector2(96 + side * 31, 100)
	label.position = start
	label.rotation = side * 0.09
	var float_up := label.create_tween().set_parallel()
	float_up.tween_method(func(t: float): label.position = start + Vector2(side * 25 * t, -70 * t - 25 * sin(PI * t)), 0.0, 1.0, 0.63)
	float_up.tween_property(label, "modulate:a", 0.0, 0.24).set_delay(0.39)
	float_up.chain().tween_callback(label.queue_free)


func _draw() -> void:
	draw_set_transform(FEET, -0.025, Vector2(1, 0.19))
	draw_circle(Vector2.ZERO, 81, Color("#DDD6C49A"), true, -1, true)
	draw_circle(Vector2(3, -4), 65, Color("#DACCBF83"), true, -1, true)
	if targeted:
		draw_arc(Vector2.ZERO, 97, 0, TAU, 80, PINK, 10.0, true)
	draw_set_transform(Vector2.ZERO)
	if stats.is_empty():
		return
	if not intents.is_empty():
		_draw_intent()
	var hp_rect := Rect2(40 if stats.get("block", 0) == 0 else 11, 273, 160, 26)
	_pill(hp_rect, Color("#F2E3D8"))
	var life := hp_rect.grow(-3)
	life.size.x *= float(stats.hp) / maxf(1, stats.max_hp)
	if life.size.x > 0:
		var fill := StyleBoxFlat.new()
		fill.bg_color = PINK
		fill.set_corner_radius_all(8)
		fill.draw(get_canvas_item(), life)
	_center("%d/%d" % [stats.hp, stats.max_hp], hp_rect, 16)
	if stats.get("block", 0) > 0:
		var shield := Rect2(176, 273, 56, 26)
		_pill(shield, BLUE)
		DoodleTheme.Icons.draw(self, "block", shield.position + Vector2(14, 13), 19)
		_center(str(stats.block), Rect2(198, 273, 30, 26), 16)
	for i in active.size():
		var key: String = active[i]
		var row := floori(float(i) / STATUS_COLUMNS)
		var count := mini(STATUS_COLUMNS, active.size() - row * STATUS_COLUMNS)
		var x := (BASE.x - count * 46 + 3) * 0.5 + (i % STATUS_COLUMNS) * 46
		var badge := Rect2(x, 305 + row * 23, 43, 20)
		var tint: Color = STATUS[key]
		if key == "doom" and is_processing():
			tint = tint.lerp(Color("#9552CE"), 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008))
		_pill(badge, tint)
		DoodleTheme.Icons.draw(self, key, badge.position + Vector2(10, 10), 16)
		var amount := str(int(stats[key]))
		_center(amount, Rect2(badge.position + Vector2(18, 0), Vector2(24, 20)), 13 if amount.length() < 3 else 10)


func _draw_intent() -> void:
	var entries := PackedStringArray()
	var widths := PackedFloat32Array()
	var total := 0.0
	for effect: Dictionary in intents:
		var amount := int(effect.get("amount", 1))
		if effect.op == "damage":
			amount = Battle.attack_damage(amount, stats.strength, stats.weak, target_vulnerable)
		var value := str(amount)
		if effect.get("hits", 1) > 1:
			value += "×%d" % int(effect.hits)
		var width := thick.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 39
		entries.append(value)
		widths.append(width)
		total += width + 5
	var x := (BASE.x - total + 5) / 2
	for i in entries.size():
		var op: String = intents[i].op
		var rect := Rect2(x, 0, widths[i], 32)
		_pill(rect, {"damage": PINK, "block": BLUE}.get(op, BUTTER))
		DoodleTheme.Icons.draw(self, INTENT_ICONS.get(op, op), rect.position + Vector2(16, 16), 23)
		_center(entries[i], Rect2(x + 28, 0, widths[i] - 34, 32), 20)
		x += widths[i] + 5


func _pill(rect: Rect2, tint: Color) -> void:
	var box := DoodleTheme.paper_box(tint, 12, Vector2(1, 2))
	box.draw(get_canvas_item(), rect)


func _center(value: String, rect: Rect2, font_size: int) -> void:
	var y := (rect.size.y - thick.get_height(font_size)) / 2 + thick.get_ascent(font_size)
	draw_string(thick, rect.position + Vector2(0, roundf(y)), value, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, DoodleTheme.INK)


func badge_bottom() -> float:
	var bottom := 299 if active.is_empty() else 302 + ceili(float(active.size()) / STATUS_COLUMNS) * 23
	return position.y + bottom * scale.y
