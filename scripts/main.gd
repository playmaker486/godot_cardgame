extends Control

const Title = preload("res://scripts/screens/title_screen.gd")
const MapPage = preload("res://scripts/screens/map_screen.gd")
const Combat = preload("res://scripts/combat/combat_scene.gd")
const Reward = preload("res://scripts/screens/reward_screen.gd")
const Rest = preload("res://scripts/screens/rest_screen.gd")
const Ending = preload("res://scripts/screens/end_screen.gd")
const FADE_SECONDS := 0.18

var screen: Control
var fade: Tween


func _ready() -> void:
	_title()
	if "--qa-capture" in OS.get_cmdline_user_args():
		_qa_capture.call_deferred()


func _show(next: Control) -> void:
	var previous := screen
	screen = next
	add_child(next)
	if not previous:
		return
	previous.process_mode = PROCESS_MODE_DISABLED
	previous.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	previous.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	next.process_mode = PROCESS_MODE_DISABLED
	next.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	next.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	# All pages have opaque paper. Fading the incoming page over the old one
	# keeps the paper lit throughout the dissolve.
	next.modulate.a = 0
	fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade.tween_property(next, "modulate:a", 1.0, FADE_SECONDS)
	fade.tween_callback(func():
		previous.queue_free()
		next.process_mode = PROCESS_MODE_INHERIT
		next.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
		next.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
		fade = null
	)


func _title() -> void:
	var title := Title.new()
	title.start_requested.connect(_new_run, CONNECT_ONE_SHOT)
	_show(title)


func _new_run() -> void:
	SfxManager.play("click")
	GameState.new_run()
	_map()


func _map() -> void:
	var map := MapPage.new()
	map.node_selected.connect(_enter_node)
	_show(map)


func _enter_node(id: String) -> void:
	if fade or not GameState.enter_node(id):
		return
	SfxManager.play("click")
	var node := GameState.current_node()
	match node.type:
		"battle", "elite", "boss":
			var battle := Combat.new()
			battle.battle_finished.connect(_battle_finished, CONNECT_ONE_SHOT)
			_show(battle)
		"treasure":
			var sticker := GameState.grant_random_relic()
			GameState.complete_node()
			_reward(false, sticker)
		"rest":
			var rest := Rest.new()
			rest.completed.connect(_rest_finished, CONNECT_ONE_SHOT)
			_show(rest)


func _battle_finished(victory: bool) -> void:
	if not victory:
		_end(false)
		return
	GameState.complete_node()
	var type: String = GameState.current_node().type
	if type == "boss":
		_end(true)
	else:
		_reward(true, GameState.grant_random_relic() if type == "elite" else "")


func _reward(with_cards: bool, sticker: String) -> void:
	var reward := Reward.new()
	reward.card_reward = with_cards
	reward.sticker_id = sticker
	reward.completed.connect(_map, CONNECT_ONE_SHOT)
	_show(reward)


func _rest_finished() -> void:
	GameState.complete_node()
	_map()


func _end(victory: bool) -> void:
	var ending := Ending.new()
	ending.victory = victory
	ending.restart_requested.connect(_new_run, CONNECT_ONE_SHOT)
	ending.title_requested.connect(_title, CONNECT_ONE_SHOT)
	_show(ending)


func _qa_capture() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("QA capture requires a windowed renderer.")
		get_tree().quit(1)
		return
	var folder := ProjectSettings.globalize_path("res://qa_shots")
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		push_error("Could not create %s" % folder)
		get_tree().quit(1)
		return
	if not await _capture("01_title"):
		return
	GameState.new_run(42)
	_map()
	if not await _capture("02_map"):
		return
	_enter_node(GameState.available_nodes()[0].id)
	var battle: Combat = screen
	await _settle_battle(battle)
	if not await _capture("03_combat"):
		return
	# Release a single-target card into empty battlefield space in a one-foe fight.
	var attacks := battle.hand.filter(func(view): return view.card.target == "enemy")
	if attacks.is_empty():
		_capture_failure("Missing single-target card")
		return
	battle.selected = attacks[0]
	if not battle._try_play(Vector2(80, 200)):
		_capture_failure("Single-enemy release failed")
		return
	await _settle_battle(battle)
	_battle_finished(true)
	if not await _capture("04_reward"):
		return
	# Advance the capture fixture along an actual branch leading to the tea party.
	var tea: Dictionary = GameState.floors[2].filter(func(n): return n.type == "rest")[0]
	for node: Dictionary in GameState.available_nodes():
		if tea.id in node.next:
			GameState.enter_node(node.id)
			GameState.complete_node()
			break
	GameState.lose_hp(13)
	_enter_node(tea.id)
	if not await _capture("05_rest"):
		return
	_end(true)
	if not await _capture("06_victory") or not await _capture_multi():
		return
	_title()
	while fade:
		await get_tree().process_frame
	var title: Title = screen
	title._catalog()
	if await _capture("08_gallery"):
		get_tree().quit()


func _settle_battle(battle: Combat) -> void:
	while fade or battle.sequence or battle.hand.any(func(card): return card.motion and card.motion.is_running()):
		await get_tree().process_frame


func _capture_multi() -> bool:
	GameState.new_run(42)
	var lane: int = GameState.floors[3].find_custom(func(node): return node.type == "battle")
	for floor_index in 3:
		GameState.enter_node(GameState.floors[floor_index][lane].id)
		GameState.complete_node()
	GameState.deck.clear()
	for id in ["tape_patch", "doodle_bonk", "sticker_cheer", "glitter_dust", "rainbow_splash", "milk_tea"]:
		GameState.add_card(id)
	_enter_node(GameState.floors[3][lane].id)
	var battle: Combat = screen
	await _settle_battle(battle)
	if battle.combat.enemies.map(func(enemy): return enemy.id) != ["enemy_scissors", "enemy_slime"]:
		return _capture_failure("Unexpected floor-four encounter")
	var open_ground := Vector2(80, 200)
	for id in ["tape_patch", "doodle_bonk", "sticker_cheer", "glitter_dust"]:
		var slot := battle.hand.find_custom(func(view): return view.card.id == id)
		if slot < 0:
			return _capture_failure("Missing QA card " + id)
		battle.selected = battle.hand[slot]
		var point := open_ground
		match battle.selected.card.target:
			"enemy":
				if battle._try_play(open_ground):
					return _capture_failure("Ambiguous target accepted")
				point = battle.foes[0].get_rect().get_center()
				battle._update_aim(point)
				if not battle.foes[0].targeted or battle.foes[1].targeted:
					return _capture_failure("Single-target highlight mismatch")
			"all_enemies":
				battle._update_aim(Vector2(80, 81))
				if battle.foes.any(func(unit): return unit.targeted):
					return _capture_failure("Area highlight outside battlefield")
				battle._update_aim(point)
				if not battle.foes.all(func(unit): return unit.targeted):
					return _capture_failure("Area highlight missed a foe")
		if not battle._try_play(point):
			return _capture_failure("Could not play " + id)
		await _settle_battle(battle)
	await get_tree().create_timer(0.7).timeout
	return await _capture("07_combat_multi")


func _capture_failure(message: String) -> bool:
	push_error(message)
	get_tree().quit(1)
	return false


func _capture(basename: String) -> bool:
	while fade:
		await get_tree().process_frame
	for i in 8:
		await RenderingServer.frame_post_draw
	var path := "res://qa_shots/%s.png" % basename
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(path) != OK:
		push_error("Could not capture %s" % path)
		get_tree().quit(1)
		return false
	return true
