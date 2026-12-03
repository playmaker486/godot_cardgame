extends Control

const Title = preload("res://scripts/screens/title_screen.gd")
const CharacterSelect = preload("res://scripts/screens/character_select_screen.gd")
const Ancient = preload("res://scripts/screens/ancient_screen.gd")
const EventPage = preload("res://scripts/screens/event_screen.gd")
const Shop = preload("res://scripts/screens/shop_screen.gd")
const MapPage = preload("res://scripts/screens/map_screen.gd")
const Combat = preload("res://scripts/combat/combat_scene.gd")
const Reward = preload("res://scripts/screens/reward_screen.gd")
const Rest = preload("res://scripts/screens/rest_screen.gd")
const Ending = preload("res://scripts/screens/end_screen.gd")
const FADE_SECONDS := 0.18

var screen: Control
var fade: Tween
var capturing := false


func _ready() -> void:
	capturing = "--qa-capture" in OS.get_cmdline_user_args()
	_title()
	if capturing:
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
	title.start_requested.connect(_select_character, CONNECT_ONE_SHOT)
	title.continue_requested.connect(_continue_run)
	_show(title)


func _select_character() -> void:
	var selection := CharacterSelect.new()
	selection.back_requested.connect(_title, CONNECT_ONE_SHOT)
	selection.start_requested.connect(_start_run, CONNECT_ONE_SHOT)
	_show(selection)


func _start_run(class_id: String, ascension: int, biome: String) -> void:
	GameState.new_run(null, class_id, ascension, biome)
	_save()
	_ancient()


func _continue_run() -> void:
	if not GameState.load_run():
		return
	if GameState.hp <= 0:
		_end(false)
	elif GameState.boss_relic_pending:
		_boss_relic()
	elif GameState.ancient_pending:
		_ancient()
	elif not GameState.node_completed:
		_show_node()
	else:
		_map()


func _ancient() -> void:
	var ancient := Ancient.new()
	ancient.completed.connect(_checkpoint_map, CONNECT_ONE_SHOT)
	_show(ancient)


func _checkpoint_map() -> void:
	_save()
	_map()


func _save() -> void:
	if not capturing and not GameState.save_run():
		push_error("Could not save the adventure checkpoint.")


func _map() -> void:
	var map := MapPage.new()
	map.node_selected.connect(_enter_node)
	_show(map)


func _enter_node(id: String) -> void:
	if fade or not GameState.enter_node(id):
		return
	SfxManager.play("click")
	_show_node()


func _show_node() -> void:
	match GameState.current_node().type:
		"battle", "elite", "boss": _battle()
		"treasure": _reward(false, true)
		"event":
			if not GameState.pending_event_combat.is_empty():
				_battle()
			else:
				_event()
		"shop": _shop()
		"rest":
			var rest := Rest.new()
			rest.completed.connect(_finish_node, CONNECT_ONE_SHOT)
			_show(rest)


func _shop() -> void:
	var shop := Shop.new()
	shop.completed.connect(_finish_node, CONNECT_ONE_SHOT)
	_show(shop)


func _event() -> void:
	var event := EventPage.new()
	event.completed.connect(_finish_node, CONNECT_ONE_SHOT)
	event.combat_requested.connect(_event_battle, CONNECT_ONE_SHOT)
	_show(event)


func _event_battle(enemy_ids: Array, victory_actions: Array) -> void:
	GameState.pending_event_combat = {"enemy_ids": enemy_ids.duplicate(), "on_victory": victory_actions.duplicate(true)}
	_battle()


func _battle() -> void:
	var battle := Combat.new()
	battle.battle_finished.connect(_battle_finished, CONNECT_ONE_SHOT)
	_show(battle)


func _battle_finished(victory: bool) -> void:
	if not victory:
		_end(false)
		return
	var kind: String = GameState.current_node().type
	if kind == "boss":
		GameState.complete_node()
		if GameState.act_index == 3:
			_end(true)
		else:
			_save()
			_boss_relic()
		return
	_reward(true, kind == "elite")


func _reward(with_cards: bool, with_sticker: bool) -> void:
	var reward := Reward.new()
	reward.card_reward = with_cards
	reward.gold_amount = GameState.gold_reward(GameState.rng.randi_range(12, 22) if with_cards else GameState.rng.randi_range(25, 45))
	if with_cards:
		reward.potion_id = GameState.roll_potion_drop()
	if with_sticker:
		reward.sticker_id = GameState.roll_relic()
	reward.completed.connect(_finish_node, CONNECT_ONE_SHOT)
	_show(reward)


func _boss_relic() -> void:
	var reward := Reward.new()
	reward.boss_relic_mode = true
	reward.completed.connect(_next_act, CONNECT_ONE_SHOT)
	_show(reward)


func _next_act() -> void:
	if GameState.advance_act():
		_save()
		_ancient()


func _finish_node() -> void:
	GameState.complete_node()
	_checkpoint_map()


func _end(victory: bool) -> void:
	if not capturing:
		GameState.clear_save()
	var ending := Ending.new()
	ending.victory = victory
	ending.restart_requested.connect(_select_character, CONNECT_ONE_SHOT)
	ending.title_requested.connect(_title, CONNECT_ONE_SHOT)
	_show(ending)


func _qa_capture() -> void:
	if DisplayServer.get_name() == "headless":
		_capture_failure("QA capture requires a renderer.")
		return
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	var folder := ProjectSettings.globalize_path("res://qa_shots")
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		_capture_failure("Could not create " + folder)
		return
	if not await _capture("01_title"): return
	_select_character()
	if not await _capture("02_char_select"): return
	GameState.new_run(42, "crayon_knight", 0, "overgrowth")
	_ancient()
	if not await _capture("03_ancient"): return
	GameState.ancient_pending = false
	_map()
	if not await _capture("04_map"): return
	var battles := {"crayon_knight": "05_combat_knight", "block_bot": "06_combat_bot_orbs",
		"ghost_puppeteer": "07_combat_necro_osty", "star_sovereign": "08_combat_regent_stars"}
	for id: String in battles:
		GameState.new_run(42, id, 0, "overgrowth")
		_enter_node(GameState.available_nodes()[0].id)
		var battle: Combat = screen
		while fade or battle.sequence or battle.hand.any(func(card): return card.motion and card.motion.is_running()):
			await get_tree().process_frame
		if not await _capture(battles[id]): return
	GameState.gold = 230
	_shop()
	if not await _capture("09_shop"): return
	_event()
	if not await _capture("10_event"): return
	GameState.potion_drop_chance = 1
	_reward(true, true)
	if not await _capture("11_reward"): return
	_title()
	while fade:
		await get_tree().process_frame
	screen._catalog()
	if await _capture("12_compendium"):
		get_tree().quit()


func _capture_failure(message: String) -> bool:
	push_error(message)
	get_tree().quit(1)
	return false


func _capture(basename: String) -> bool:
	while fade:
		await get_tree().process_frame
	for i in 8:
		await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		return _capture_failure("Empty capture: " + basename)
	if image.get_size() != Vector2i(1280, 720):
		image.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
	if image.save_png("res://qa_shots/%s.png" % basename) != OK:
		return _capture_failure("Could not save " + basename)
	return true
