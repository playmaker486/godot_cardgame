class_name CombatScene
extends Control

const Card = preload("res://scripts/combat/card_view.gd")
const Unit = preload("res://scripts/combat/unit_view.gd")
const Battle = preload("res://scripts/combat/combat_manager.gd")
const Overlay = preload("res://scripts/screens/deck_overlay.gd")

const Page = preload("res://scripts/screens/sketchbook_page.gd")
const ORB_COLORS := {"lightning": Color("#FFDA65"), "frost": Color("#A0DDF7"),
	"dark": Color("#C6A5E7"), "plasma": Color("#FFAD71")}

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
var exhaust_button: Button
var hud := Page.RunHUD.new()
var companion := Unit.new()
var potion_slot := -1
var shown_stars := 0
var shown_slots := 0
var shown_orbs: Array = []
var known_hand: Array = []
var osty_command := false
var end_button: Button
var sequence: Tween
var shown_hp := 0
var shown_energy := 0
var shown_capacity := 3
var floor_number := 1
var star_box: StyleBoxFlat
var bold := FontVariation.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(combat)
	star_box = DoodleTheme.paper_box(Color("#FFE5A1"), 13, Vector2(1, 2))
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
	add_child(companion)
	companion.configure("", -1, true)
	companion.hide()
	for id: String in ids:
		_add_foe(id)
	aim_layer.mouse_filter = MOUSE_FILTER_IGNORE
	aim_layer.z_index = 100
	add_child(aim_layer)
	aim_layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	aim_layer.draw.connect(_draw_aim)
	hud.in_combat = true
	add_child(hud)
	hud.deck_requested.connect(_inspect.bind("卡组"))
	hud.potion_requested.connect(_choose_potion)
	exhaust_button = _button("消耗 0", "butter", _inspect.bind("消耗"))
	draw_button = _button("抽牌 0", "mint", _inspect.bind("抽牌"))
	discard_button = _button("弃牌 0", "pink", _inspect.bind("弃牌"))
	end_button = _button("结束回合", "butter", _end_turn)
	end_button.add_theme_font_size_override("font_size", 24)
	resized.connect(_layout)
	mouse_exited.connect(_mouse_exit)
	_layout()
	combat.turn_started.connect(_turn_started)
	combat.turn_ended.connect(func(): _enqueue(SfxManager.play.bind("turn_end"), 0.05))
	combat.card_drawn.connect(_card_drawn)
	combat.card_played.connect(_card_played)
	combat.reshuffled.connect(func(): _enqueue(_shuffle_animation, 0.24))
	combat.attacked.connect(_attacked)
	combat.card_exhausted.connect(_card_exhausted)
	combat.orb_changed.connect(_orbs_changed)
	combat.osty_changed.connect(_osty_changed)
	combat.stars_changed.connect(func(value: int): _enqueue(_show_stars.bind(value), 0.04))
	combat.potion_used.connect(func(_slot: int, _id: String): _enqueue(hud.refresh, 0.04))
	combat.enemy_acted.connect(_queue_stats)
	# unit_effect includes damage, healing, absorbed block and every status delta.
	combat.state_changed.connect(_state_changed)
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
	hero.position = Vector2(size.x * 0.23 - Unit.BASE.x / 2, stage_y)
	companion.position = hero.position + Vector2(180, Unit.FEET.y * (1.0 - companion.scale.y) + 5)
	var living := foes.filter(func(unit): return unit.visible)
	var region := size.x * 0.51
	var spacing := minf(270, region / maxi(1, living.size()))
	for i in living.size():
		var unit: Unit = living[i]
		unit.scale = Vector2.ONE * minf(1, spacing / Unit.BASE.x)
		var center := size.x * 0.725 + (i - (living.size() - 1) * 0.5) * spacing
		unit.position = Vector2(center - Unit.BASE.x * unit.scale.x / 2, stage_y + Unit.FEET.y * (1 - unit.scale.y))
	draw_button.position = Vector2(34, size.y - 70)
	draw_button.size = Vector2(119, 38)
	discard_button.position = Vector2(size.x - 154, size.y - 71)
	discard_button.size = Vector2(120, 38)
	exhaust_button.position = discard_button.position - Vector2(0, 46)
	exhaust_button.size = discard_button.size
	end_button.position = Vector2(size.x - 173, size.y - 190)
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
	hud.set_locked(not enabled)
	for item in [draw_button, discard_button, exhaust_button]:
		item.disabled = not enabled


func _turn_started() -> void:
	# Retained cards are already in hand before the new turn draws.
	_enqueue(_sync_hand.bind(combat.hand.duplicate()), 0.03)
	_orbs_changed()
	_osty_changed()
	var capacity := combat.energy
	_enqueue(func():
		shown_capacity = capacity
		shown_energy = capacity
		queue_redraw()
	, 0.04)
	_queue_stats(-1)
	for i in combat.enemies.size():
		_queue_stats(i)


func _add_foe(id: String) -> void:
	var unit := Unit.new()
	add_child(unit)
	unit.configure(id, foes.size())
	foes.append(unit)


func _queue_stats(index: int) -> void:
	while index >= foes.size():
		_add_foe(combat.enemies[foes.size()].id)
		_layout()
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
		hud.refresh(shown_hp)


func _refresh() -> void:
	if combat.player.is_empty():
		return
	var vuln := maxi(0, int(combat.player.vulnerable) - 1)
	for i in range(-1, foes.size()):
		_display(i, _values(i), combat.intent_for(i), vuln)
		if i >= 0:
			foes[i].visible = combat.enemies[i].hp > 0
	shown_energy = combat.energy
	draw_button.text = "抽牌 %d" % combat.draw_pile.size()
	discard_button.text = "弃牌 %d" % combat.discard_pile.size()
	exhaust_button.text = "消耗 %d" % combat.exhaust_pile.size()
	var target := combat.enemies.find_custom(func(enemy): return enemy.hp > 0)
	for i in hand.size():
		hand[i].update_copy(_preview(combat.hand[i]))
		hand[i].affordable = combat.can_play(i, target)
	_layout()


func _preview(copy: Dictionary) -> Dictionary:
	var preview := copy.duplicate()
	preview.display_cost = combat.card_cost(copy)
	preview.forged_power = combat.forged_power
	preview.claw_bonus = combat._claw_bonus
	return preview


func _state_changed() -> void:
	known_hand = combat.hand.duplicate()
	while foes.size() < combat.enemies.size():
		_add_foe(combat.enemies[foes.size()].id)
	_enqueue(_sync_hand.bind(known_hand), 0.01)


func _sync_hand(copies: Array) -> void:
	var ordered: Array[Card] = []
	for copy: Dictionary in copies:
		var slot := hand.find_custom(func(view): return view.copy_id == copy.instance_id)
		if slot < 0:
			ordered.append(_new_card(copy))
		else:
			ordered.append(hand[slot])
	for view in hand:
		if view not in ordered:
			view.fly_to(discard_button.position - Card.BASE / 2)
	hand = ordered
	_fan()


func _attacked(index: int) -> void:
	if index == Battle.HERO and osty_command:
		if combat.osty.hp > 0:
			_enqueue(companion.lunge, 0.09)
	else:
		_enqueue(_unit(index).lunge, 0.09)


func _osty_changed() -> void:
	_enqueue(_show_osty.bind(combat.osty.duplicate()), 0.06)


func _show_osty(values: Dictionary) -> void:
	companion.visible = values.max_hp > 0 or DataDB.classes[GameState.class_id].uses_osty
	if values.hp < companion.stats.get("hp", 0):
		companion.popup("damage", companion.stats.hp - values.hp)
	companion.display(values, [], 0)


func _orbs_changed() -> void:
	_enqueue(_show_orbs.bind(combat.orb_slots, combat.orbs.duplicate(true)), 0.04)


func _show_orbs(slots: int, orbs: Array) -> void:
	shown_slots = slots
	shown_orbs = orbs
	queue_redraw()


func _show_stars(value: int) -> void:
	shown_stars = value
	queue_redraw()


func _card_drawn(copy: Dictionary) -> void:
	known_hand = combat.hand.duplicate()
	_enqueue(_deal.bind(copy, combat.draw_pile.size()), 0.055)


func _new_card(copy: Dictionary) -> Card:
	var view := Card.new()
	add_child(view)
	view.configure(copy)
	view.position = draw_button.position - Card.BASE / 2
	view.rotation = -0.36
	view.scale = Vector2.ONE * 0.32
	return view


func _deal(copy: Dictionary, remaining: int) -> void:
	hand.append(_new_card(copy))
	draw_button.text = "抽牌 %d" % remaining
	SfxManager.play("card_draw")
	_fan()


func _card_played(index: int) -> void:
	# Some discard effects remove other cards silently before Sly fires.
	var removed := known_hand.filter(func(copy):
		return (copy not in combat.hand and copy.get("played", false)
				and copy not in combat.discard_pile and copy not in combat.exhaust_pile))
	var played: Dictionary = {}
	if index < known_hand.size() and known_hand[index] in removed:
		played = known_hand[index]
	elif not removed.is_empty():
		played = removed.back()
	known_hand = combat.hand.duplicate()
	osty_command = not played.is_empty() and combat.card_data(played).effects.any(func(e): return e.op == "osty_attack")
	_enqueue(_play_animation.bind(played.get("instance_id", -1), aim - Card.BASE / 2, combat.energy), 0.10)


func _play_animation(id: int, destination: Vector2, energy: int) -> void:
	_remove_view(id, destination)
	shown_energy = energy
	queue_redraw()
	SfxManager.play("card_play")


func _remove_view(id: int, destination: Vector2) -> void:
	var slot := hand.find_custom(func(view): return view.copy_id == id)
	if slot >= 0:
		var card: Card = hand.pop_at(slot)
		card.z_index = 55
		card.fly_to(destination)
		_fan()


func _card_exhausted(copy: Dictionary) -> void:
	_enqueue(_remove_view.bind(copy.instance_id, exhaust_button.position - Card.BASE / 2), 0.04)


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
	elif caption == "消耗":
		pile = combat.exhaust_pile
	if caption != "卡组":
		pile = pile.map(_preview)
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
			for unit: Unit in [hero, companion] + foes:
				if unit.visible and bounds.end.x > unit.position.x and bounds.position.x < unit.position.x + Unit.BASE.x * unit.scale.x:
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
	if not _can_input() or selected or potion_slot >= 0:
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
		if combat.enemies[i].hp > 0 and Rect2(Vector2.ZERO, Unit.BASE).has_point(foes[i].get_transform().affine_inverse() * point):
			return i
	return -1


func _update_aim(point: Vector2) -> void:
	aim = point
	var target_type: String = selected.card.target if selected else ("enemy" if potion_slot >= 0 else "")
	var target := _target_at(point) if target_type == "enemy" else -1
	var area := target_type == "all_enemies" and _in_play_zone(point)
	for i in foes.size():
		var active: bool = i == target or (area and combat.enemies[i].hp > 0)
		if foes[i].targeted != active:
			foes[i].targeted = active
			foes[i].queue_redraw()
	aim_layer.queue_redraw()


func _cancel() -> void:
	potion_slot = -1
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


func _choose_potion(slot: int) -> void:
	if not _can_input() or slot >= GameState.potions.size():
		return
	var same := potion_slot == slot
	_cancel()
	if same:
		return
	var potion: Dictionary = DataDB.potions[GameState.potions[slot]]
	if potion.target != "enemy":
		combat.use_potion(slot)
		return
	var living := range(combat.enemies.size()).filter(func(i): return combat.enemies[i].hp > 0)
	if living.size() == 1:
		combat.use_potion(slot, living[0])
	elif living.size() > 1:
		potion_slot = slot
		_update_aim(get_local_mouse_position())


func _gui_input(event: InputEvent) -> void:
	if not _can_input():
		return
	if event is InputEventMouseMotion:
		_update_hover(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if potion_slot >= 0:
			var target := _target_at(event.position)
			var slot := potion_slot
			_cancel()
			if target >= 0:
				combat.use_potion(slot, target)
			accept_event()
			return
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
	if (not selected and potion_slot < 0) or overlay:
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
	if not selected and potion_slot < 0:
		return
	var start: Vector2
	if potion_slot >= 0:
		var bottle: Control = hud.rack.get_child(potion_slot)
		start = get_global_transform().affine_inverse() * bottle.get_global_rect().get_center()
	else:
		start = selected.get_transform() * Vector2(Card.BASE.x / 2, 8)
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
	DoodleTheme.draw_paper(self, GameState.biome_id)
	if not star_box:
		return
	var energy_at := Vector2(95, size.y - 153)
	_energy_orb(energy_at)
	if shown_stars > 0 or DataDB.classes[GameState.class_id].uses_stars:
		var badge := Rect2(energy_at + Vector2(-35, -88), Vector2(70, 31))
		draw_style_box(star_box, badge)
		DoodleTheme.Icons.draw(self, "star", badge.position + Vector2(18, 15), 23)
		draw_string(bold, badge.position + Vector2(30, 22), str(shown_stars), HORIZONTAL_ALIGNMENT_CENTER, 34, 18, DoodleTheme.INK)
	_draw_orbs()


func _draw_orbs() -> void:
	var center := hero.position + Vector2(Unit.FEET.x, 12)
	for i in shown_slots:
		var spread := i - (shown_slots - 1) * 0.5
		var t := spread / maxf(1, (shown_slots - 1) * 0.5)
		var at := center + Vector2(spread * 33, 6 * t * t)
		if i >= shown_orbs.size():
			for dash in 8:
				var angle := dash * TAU / 8
				draw_arc(at, 12, angle, angle + 0.48, 6, Color("#948F85"), 1.8, true)
			continue
		var orb: Dictionary = shown_orbs[i]
		DoodleTheme.Icons.draw(self, "orb", at, 35, ORB_COLORS[orb.type])
		if orb.type == "dark":
			draw_string(bold, at + Vector2(-14, 5), str(int(orb.charge)), HORIZONTAL_ALIGNMENT_CENTER, 28, 13, DoodleTheme.INK)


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
