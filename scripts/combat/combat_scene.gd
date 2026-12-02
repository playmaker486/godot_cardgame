class_name CombatScene
extends Control

const Card = preload("res://scripts/combat/card_view.gd")
const Unit = preload("res://scripts/combat/unit_view.gd")
const Battle = preload("res://scripts/combat/combat_manager.gd")
const Overlay = preload("res://scripts/screens/deck_overlay.gd")

signal battle_finished(victory: bool)

var combat := Battle.new()
var hero := Unit.new()
var foes: Array[Unit] = []
var hand: Array[Card] = []
var homes: Array[Vector2] = []
var selected: Card
var hovered: Card
var pressed: Card
var press_at := Vector2.ZERO
var dragging := false
var deselect_on_release := false
var aim := Vector2.ZERO
var aim_layer := Control.new()
var overlay: Overlay
var draw_button: Button
var discard_button: Button
var deck_button: Button
var end_button: Button
var sequence: Tween
var shown_hp := 0
var shown_energy := 0
var shown_capacity := 3
var floor_number := 1
var hud_box: StyleBoxFlat
var bold := FontVariation.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(combat)
	hud_box = DoodleTheme.paper_box(DoodleTheme.PAPER, 14, Vector2(2, 3))
	bold.base_font = DoodleTheme.font
	bold.variation_embolden = 0.5
	if GameState.floors.is_empty():
		GameState.new_run()
	if GameState.route.is_empty():
		GameState.enter_node(GameState.available_nodes()[0].id)
	var node := GameState.current_node()
	floor_number = node.floor
	var ids := GameState.encounter_for(floor_number, node.type)
	add_child(hero)
	hero.configure("hero_battle", -1)
	for i in ids.size():
		var unit := Unit.new()
		add_child(unit)
		unit.configure(ids[i], i)
		foes.append(unit)
	aim_layer.mouse_filter = MOUSE_FILTER_IGNORE
	aim_layer.z_index = 100
	add_child(aim_layer)
	aim_layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	aim_layer.draw.connect(_draw_aim)
	deck_button = _button("卡组 %d" % GameState.deck.size(), "butter", _inspect.bind("卡组"))
	draw_button = _button("抽牌 0", "mint", _inspect.bind("抽牌"))
	discard_button = _button("弃牌 0", "pink", _inspect.bind("弃牌"))
	end_button = _button("结束回合", "butter", _end_turn)
	end_button.add_theme_font_size_override("font_size", 24)
	resized.connect(_layout)
	mouse_exited.connect(_mouse_exit)
	_layout()
	combat.turn_started.connect(_turn_started)
	combat.turn_ended.connect(func(): _enqueue(_discard_hand, 0.18))
	combat.card_drawn.connect(_card_drawn)
	combat.card_played.connect(_card_played)
	combat.reshuffled.connect(func(): _enqueue(_shuffle_animation, 0.24))
	combat.attacked.connect(func(i: int): _enqueue(_unit(i).lunge, 0.09))
	combat.unit_effect.connect(_unit_effect)
	combat.won.connect(_result.bind(true))
	combat.lost.connect(_result.bind(false))
	combat.start_battle(GameState, ids)


func _button(caption: String, tint: String, action: Callable) -> Button:
	var item := DoodleTheme.button(caption, tint)
	add_child(item)
	item.pressed.connect(action)
	return item


func _layout() -> void:
	var stage_y := (size.y - 720) * 0.5 + 84
	hero.position = Vector2(size.x * 0.255 - Unit.BASE.x / 2, stage_y)
	for i in foes.size():
		var fraction := 0.73 if foes.size() == 1 else 0.60 + 0.23 * i
		foes[i].position = Vector2(size.x * fraction - Unit.BASE.x / 2, stage_y)
	deck_button.position = Vector2(size.x - 166, 26)
	deck_button.size = Vector2(124, 40)
	draw_button.position = Vector2(35, size.y - 73)
	draw_button.size = Vector2(122, 42)
	discard_button.position = Vector2(size.x - 156, size.y - 73)
	discard_button.size = Vector2(122, 42)
	end_button.position = Vector2(size.x - 173, size.y - 153)
	end_button.size = Vector2(146, 53)
	_fan()
	queue_redraw()


func _unit(index: int) -> Unit:
	return hero if index < 0 else foes[index]


# The model resolves synchronously. Capture values at signal time for each animated beat.
func _enqueue(action: Callable, seconds: float) -> void:
	if not sequence:
		sequence = create_tween()
		sequence.finished.connect(_settled)
		_set_buttons(false)
	sequence.tween_callback(action)
	sequence.tween_interval(seconds)


func _settled() -> void:
	sequence = null
	_refresh()
	_set_buttons(true)
	_update_hover(get_local_mouse_position())


func _set_buttons(enabled: bool) -> void:
	end_button.disabled = not enabled or combat.phase != Battle.Phase.PLAYER
	for item in [deck_button, draw_button, discard_button]:
		item.disabled = not enabled


func _turn_started() -> void:
	var capacity := combat.energy
	_enqueue(func():
		shown_capacity = capacity
		shown_energy = capacity
		queue_redraw()
	, 0.04)
	_queue_stats(-1)
	for i in foes.size():
		_queue_stats(i)


func _queue_stats(index: int) -> void:
	var values := _values(index)
	var intents := combat.intent_for(index)
	var vuln := maxi(0, int(combat.player.vulnerable) - 1)
	_enqueue(_display.bind(index, values, intents, vuln), 0.0)


func _values(index: int) -> Dictionary:
	if index >= 0:
		return combat.enemies[index].duplicate()
	var values := combat.player.duplicate()
	values.hp = GameState.hp
	values.max_hp = GameState.MAX_HP
	return values


func _display(index: int, values: Dictionary, intents: Array, vuln: int) -> void:
	_unit(index).display(values, intents, vuln)
	if index < 0:
		shown_hp = values.hp
		queue_redraw()


func _refresh() -> void:
	if combat.player.is_empty():
		return
	var vuln := maxi(0, int(combat.player.vulnerable) - 1)
	for i in range(-1, foes.size()):
		_display(i, _values(i), combat.intent_for(i), vuln)
		if i >= 0 and combat.enemies[i].hp <= 0:
			foes[i].create_tween().tween_property(foes[i], "modulate:a", 0.0, 0.28)
	shown_energy = combat.energy
	draw_button.text = "抽牌 %d" % combat.draw_pile.size()
	discard_button.text = "弃牌 %d" % combat.discard_pile.size()
	for card in hand:
		card.affordable = combat.energy >= card.card.cost
		card.queue_redraw()
	queue_redraw()


func _card_drawn(copy: Dictionary) -> void:
	_enqueue(_deal.bind(copy, combat.draw_pile.size()), 0.055)


func _deal(copy: Dictionary, remaining: int) -> void:
	var view := Card.new()
	add_child(view)
	view.configure(copy)
	view.position = draw_button.position - Card.BASE / 2
	view.rotation = -0.36
	view.scale = Vector2.ONE * 0.32
	hand.append(view)
	draw_button.text = "抽牌 %d" % remaining
	SfxManager.play("card_draw")
	_fan()


func _card_played(index: int) -> void:
	var destination := aim - Card.BASE / 2
	_enqueue(_play_animation.bind(index, destination, combat.energy), 0.10)


func _play_animation(index: int, destination: Vector2, energy: int) -> void:
	var card: Card = hand.pop_at(index)
	card.z_index = 55
	card.fly_to(destination)
	shown_energy = energy
	queue_redraw()
	SfxManager.play("card_play")
	_fan()


func _discard_hand() -> void:
	SfxManager.play("turn_end")
	for card in hand:
		card.fly_to(discard_button.position - Card.BASE / 2)
	hand.clear()
	homes.clear()


func _shuffle_animation() -> void:
	var back := Panel.new()
	back.mouse_filter = MOUSE_FILTER_IGNORE
	back.size = Vector2(36, 48)
	back.pivot_offset = back.size / 2
	back.position = discard_button.position
	back.rotation = 0.18
	back.add_theme_stylebox_override("panel", DoodleTheme.paper_box(Color("#BDEBD7"), 5))
	add_child(back)
	SfxManager.play("card_draw")
	var toss := back.create_tween().set_parallel()
	toss.tween_property(back, "position", draw_button.position, 0.24)
	toss.tween_property(back, "rotation", -0.25, 0.24)
	toss.chain().tween_callback(back.queue_free)


func _unit_effect(index: int, kind: String, amount: int) -> void:
	_queue_stats(index)
	_enqueue(func():
		_unit(index).popup(kind, amount)
		SfxManager.play({"damage": "hit", "absorbed": "block", "block": "block", "heal": "heal"}.get(kind, "buff"))
	, 0.18)


func _result(victory: bool) -> void:
	_enqueue(func():
		SfxManager.play("victory" if victory else "defeat")
		battle_finished.emit(victory)
	, 0.24)


func _end_turn() -> void:
	if not _can_input():
		return
	_cancel()
	combat.end_turn()


func _inspect(caption: String) -> void:
	if overlay or sequence:
		return
	_cancel()
	var pile: Array = GameState.deck
	if caption == "抽牌":
		pile = combat.draw_pile.duplicate()
		pile.reverse()
	elif caption == "弃牌":
		pile = combat.discard_pile
	SfxManager.play("click")
	overlay = Overlay.new()
	_set_buttons(false)
	add_child(overlay)
	overlay.open_pile(caption, pile)
	overlay.closed.connect(func():
		overlay = null
		_set_buttons(true)
	)


func _fan() -> void:
	var count := hand.size()
	var gap := minf(145, (size.x - 555) / maxf(1, count - 1))
	var lifted := selected if selected else hovered
	var focus := hand.find(lifted)
	homes.clear()
	for i in count:
		var spread := i - (count - 1) * 0.5
		var arc := spread / maxf(2.5, (count - 1) * 0.5)
		var at := Vector2(size.x / 2 - Card.BASE.x / 2 + spread * gap, size.y - 278 + arc * arc * 20)
		homes.append(at)
		var card := hand[i]
		var raised := card == lifted
		card.z_index = 50 if raised else 10 + i
		if dragging and card == selected:
			continue
		var angle := arc * 0.105
		if raised:
			at.y -= 46
			# Scaling about the card center raises its top by another 9%.
			var bounds := Rect2(at - Card.BASE * 0.09, Card.BASE * 1.18)
			for unit: Unit in [hero] + foes:
				if bounds.end.x > unit.position.x and bounds.position.x < unit.position.x + Unit.BASE.x:
					at.y = maxf(at.y, unit.badge_bottom() + Card.BASE.y * 0.09 + 6)
			angle = 0
		elif focus >= 0 and absi(i - focus) == 1:
			at.x += signi(i - focus) * 15
		card.pose(at, angle, 1.18 if raised else 1.0, raised)


func _card_at(point: Vector2) -> Card:
	var best: Card
	for card in hand:
		if Rect2(Vector2.ZERO, Card.BASE).has_point(card.get_transform().affine_inverse() * point):
			if not best or card.z_index > best.z_index:
				best = card
	if not best and hovered and hand.has(hovered):
		var slot := hand.find(hovered)
		if Rect2(homes[slot], Card.BASE).has_point(point):
			return hovered
	return best


func _can_input() -> bool:
	return not overlay and not sequence and combat.phase == Battle.Phase.PLAYER


func _update_hover(point: Vector2) -> void:
	if not _can_input() or selected:
		return
	var card := _card_at(point)
	if card != hovered:
		hovered = card
		_fan()
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if hovered else CURSOR_ARROW


func _mouse_exit() -> void:
	if hovered and not selected:
		hovered = null
		_fan()


func _target_at(point: Vector2) -> int:
	for i in foes.size():
		if combat.enemies[i].hp > 0 and foes[i].get_rect().has_point(point):
			return i
	return -1


func _update_aim(point: Vector2) -> void:
	aim = point
	var target_type: String = selected.card.target if selected else ""
	var target := _target_at(point) if target_type == "enemy" else -1
	var area := target_type == "all_enemies" and _in_play_zone(point)
	for i in foes.size():
		var active: bool = i == target or (area and combat.enemies[i].hp > 0)
		if foes[i].targeted != active:
			foes[i].targeted = active
			foes[i].queue_redraw()
	aim_layer.queue_redraw()


func _cancel() -> void:
	selected = null
	hovered = null
	pressed = null
	dragging = false
	deselect_on_release = false
	_update_aim(aim)
	_fan()


func _in_play_zone(point: Vector2) -> bool:
	return point.y >= 82 and point.y <= size.y - 235


func _try_play(point: Vector2) -> bool:
	var target := _target_at(point)
	if not selected or (target < 0 and not _in_play_zone(point)):
		return false
	if selected.card.target == "enemy" and target < 0:
		for i in foes.size():
			if combat.enemies[i].hp > 0:
				if target >= 0:
					return false
				target = i
	aim = point
	if not combat.play_card(hand.find(selected), target):
		return false
	_cancel()
	return true


func _gui_input(event: InputEvent) -> void:
	if not _can_input():
		return
	if event is InputEventMouseMotion:
		_update_hover(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var card := _card_at(event.position)
		if card:
			if not card.affordable:
				_cancel()
				return
			pressed = card
			press_at = event.position
			deselect_on_release = selected == card
			selected = card
			hovered = null
			SfxManager.play("click")
			_fan()
			_update_aim(press_at)
		elif selected:
			if not _try_play(event.position):
				_cancel()
		accept_event()


func _input(event: InputEvent) -> void:
	if not selected or overlay:
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed):
		_cancel()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		if pressed and point.distance_to(press_at) > 8:
			if not dragging:
				dragging = true
				selected.stop_motion()
				selected.rotation = 0
				selected.scale = Vector2.ONE * 1.08
			selected.position = homes[hand.find(selected)].lerp(point - Card.BASE / 2, 0.56)
		_update_aim(point)
	elif pressed and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		var point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		if dragging:
			if not _try_play(point):
				_cancel()
		elif deselect_on_release:
			_cancel()
		pressed = null
		get_viewport().set_input_as_handled()


func _draw_aim() -> void:
	if not selected:
		return
	var start := selected.get_transform() * Vector2(Card.BASE.x / 2, 8)
	var bend := (start + aim) * 0.5 + Vector2(-18, -minf(95, start.distance_to(aim) * 0.32))
	var steps := maxi(2, ceili((start.distance_to(bend) + bend.distance_to(aim)) / 12))
	for i in range(1, steps):
		var t := float(i) / steps
		var p := start.lerp(bend, t).lerp(bend.lerp(aim, t), t)
		aim_layer.draw_circle(p, 3.6, DoodleTheme.INK, true, -1, true)
		aim_layer.draw_circle(p, 2.1, Color("#FF8D9D"), true, -1, true)
	DoodleTheme.sparkle(aim_layer, aim, 9, DoodleTheme.INK)
	DoodleTheme.sparkle(aim_layer, aim, 5, Color("#FFD166"))


func _draw() -> void:
	DoodleTheme.draw_paper(self)
	if not hud_box:
		return
	DoodleTheme.draw_hud(self, hud_box, shown_hp, floor_number)
	_energy_orb(Vector2(95, size.y - 150))


func _energy_orb(at: Vector2) -> void:
	draw_circle(at + Vector2(3, 5), 47, DoodleTheme.INK, true, -1, true)
	draw_circle(at, 47, DoodleTheme.INK, true, -1, true)
	draw_circle(at, 43, Color("#FFCC77"), true, -1, true)
	draw_arc(at, 36, 0.3, 1.9, 28, Color("#F0AA67"), 4, true)
	draw_arc(at, 35, 3.35, 4.27, 20, Color.WHITE, 4, true)
	draw_set_transform(at + Vector2(-32, -30), -0.63)
	var crayon := PackedVector2Array([Vector2(-5,13), Vector2(-5,-8), Vector2(0,-16), Vector2(5,-8), Vector2(5,13)])
	draw_colored_polygon(crayon, Color("#FF91A4"))
	crayon.append(crayon[0])
	draw_polyline(crayon, DoodleTheme.INK, 2, true)
	draw_line(Vector2(-4, 4), Vector2(4, 4), Color.WHITE, 4)
	draw_set_transform(Vector2.ZERO)
	draw_string(bold, at + Vector2(-42, 10), "%d/%d" % [shown_energy, shown_capacity], HORIZONTAL_ALIGNMENT_CENTER, 84, 27, DoodleTheme.INK)
