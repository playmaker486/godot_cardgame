class_name CombatManager
extends Node

signal card_drawn(copy: Dictionary)
signal reshuffled
signal card_played(hand_index: int)
signal turn_ended
signal turn_started
signal attacked(source_index: int)
signal unit_effect(unit_index: int, kind: String, amount: int)
signal won
signal lost

enum Phase { IDLE, PLAYER, ENEMY, WON, LOST }
const RunState = preload("res://scripts/autoload/game_state.gd")

var run_state: RunState
var phase := Phase.IDLE
var player: Dictionary
var enemies: Array[Dictionary] = []
var draw_pile: Array[Dictionary] = []
var hand: Array[Dictionary] = []
var discard_pile: Array[Dictionary] = []
var exhaust_pile: Array[Dictionary] = []
var played_powers: Array[Dictionary] = []
var turn := 0
var energy := 0
var cards_played := 0
var next_draw := 0
var end_block := 0
var turn_energy := 0


func start_battle(state: RunState, enemy_ids: Array) -> bool:
	if phase in [Phase.PLAYER, Phase.ENEMY] or state.hp <= 0 or enemy_ids.is_empty():
		return false
	for id in enemy_ids:
		if not state.db.enemies.has(id):
			return false
	run_state = state
	player = _new_stats()
	enemies.clear()
	for id in enemy_ids:
		var stats := _new_stats()
		var data: Dictionary = state.db.enemies[id]
		stats.merge({"id": id, "hp": int(data.hp), "max_hp": int(data.hp), "intent_index": 0})
		enemies.append(stats)
	draw_pile.assign(state.deck.duplicate(true))
	run_state.shuffle(draw_pile)
	hand.clear()
	discard_pile.clear()
	exhaust_pile.clear()
	played_powers.clear()
	turn = 0
	cards_played = 0
	next_draw = 0
	end_block = 0
	turn_energy = 0
	_start_turn()
	return true


func _new_stats() -> Dictionary:
	return {"block": 0, "strength": 0, "vulnerable": 0, "weak": 0}


func _start_turn() -> void:
	turn += 1
	phase = Phase.PLAYER
	player.block = 0
	energy = RunState.BASE_ENERGY + turn_energy
	turn_started.emit()
	draw_cards(RunState.BASE_DRAW + next_draw)
	next_draw = 0
	if turn == 1:
		_trigger_relics("opening")


func draw_cards(count: int) -> void:
	for i in count:
		if hand.size() >= RunState.HAND_LIMIT:
			return
		if draw_pile.is_empty():
			if discard_pile.is_empty():
				return
			draw_pile.assign(discard_pile)
			discard_pile.clear()
			run_state.shuffle(draw_pile)
			reshuffled.emit()
		hand.append(draw_pile.pop_back())
		card_drawn.emit(hand.back())


func can_play(hand_index: int, target_index := -1) -> bool:
	if phase != Phase.PLAYER or hand_index < 0 or hand_index >= hand.size():
		return false
	var copy := hand[hand_index]
	var card := run_state.db.get_card(copy.id, copy.upgraded)
	if energy < card.cost:
		return false
	return card.target != "enemy" or (
			target_index >= 0 and target_index < enemies.size() and enemies[target_index].hp > 0)


func play_card(hand_index: int, target_index := -1) -> bool:
	if not can_play(hand_index, target_index):
		return false
	var copy: Dictionary = hand.pop_at(hand_index)
	var card := run_state.db.get_card(copy.id, copy.upgraded)
	energy -= int(card.cost)
	card_played.emit(hand_index)
	if card.type == "attack":
		attacked.emit(-1)
	var targets: Array = []
	if card.target == "enemy":
		targets.append(target_index)
	elif card.target == "all_enemies":
		targets = range(enemies.size())
	for effect: Dictionary in card.effects:
		_apply_card_effect(effect, targets)
	if card.exhaust:
		exhaust_pile.append(copy)
	elif card.type == "power":
		played_powers.append(copy)
	else:
		discard_pile.append(copy)
	cards_played += 1
	_trigger_relics("card_played")
	if enemies.all(func(enemy): return enemy.hp == 0):
		phase = Phase.WON
		_trigger_relics("victory")
		won.emit()
	return true


func _apply_card_effect(effect: Dictionary, targets: Array) -> void:
	var amount := int(effect.amount)
	match effect.op:
		"damage", "weak", "vulnerable":
			for index: int in targets:
				var enemy := enemies[index]
				if enemy.hp <= 0:
					continue
				if effect.op == "damage":
					var bonus := int(effect.get("vulnerable_bonus", 0)) if enemy.vulnerable > 0 else 0
					_attack(player, enemy, amount + bonus, int(effect.get("hits", 1)), index)
				else:
					enemy[effect.op] += amount
					unit_effect.emit(index, effect.op, amount)
		"draw": draw_cards(amount)
		"heal":
			var before := run_state.hp
			run_state.heal(amount)
			unit_effect.emit(-1, "heal", run_state.hp - before)
		"energy": energy += amount
		"next_draw": next_draw += amount
		"turn_energy": turn_energy += amount
		"end_block": end_block += amount
		"block", "strength": player[effect.op] += amount
		_: push_error("Unknown card effect %s" % effect.op)
	if effect.op in ["energy", "turn_energy", "next_draw", "end_block", "block", "strength"]:
		unit_effect.emit(-1, effect.op, amount)


func _trigger_relics(trigger: String) -> void:
	for id in run_state.relics:
		var relic: Dictionary = run_state.db.relics[id]
		if relic.trigger == trigger and cards_played % int(relic.interval) == 0:
			_apply_card_effect(relic.effect, [])


static func attack_damage(base: int, strength: int, weak: int, vulnerable: int) -> int:
	var damage := maxi(0, base + strength)
	if weak > 0:
		damage = floori(damage * 0.75)
	if vulnerable > 0:
		damage = floori(damage * 1.5)
	return damage


func _attack(attacker: Dictionary, defender: Dictionary, base: int, hits: int, target_index: int) -> void:
	var damage := attack_damage(base, attacker.strength, attacker.weak, defender.vulnerable)
	for i in hits:
		var absorbed := mini(defender.block, damage)
		defender.block -= absorbed
		var unblocked := damage - absorbed
		var before := run_state.hp if target_index == -1 else int(defender.hp)
		if target_index == -1:
			run_state.lose_hp(unblocked)
		else:
			defender.hp = maxi(0, defender.hp - unblocked)
		var after := run_state.hp if target_index == -1 else int(defender.hp)
		if absorbed > 0:
			unit_effect.emit(target_index, "absorbed", absorbed)
		if before > after:
			unit_effect.emit(target_index, "damage", before - after)
		if after == 0:
			break


func intent_for(enemy_index: int) -> Array:
	if enemy_index < 0 or enemy_index >= enemies.size() or enemies[enemy_index].hp <= 0:
		return []
	var enemy := enemies[enemy_index]
	return run_state.db.enemies[enemy.id].intents[enemy.intent_index]


func end_turn() -> bool:
	if phase != Phase.PLAYER:
		return false
	phase = Phase.ENEMY
	turn_ended.emit()
	player.block += end_block
	if end_block > 0:
		unit_effect.emit(-1, "block", end_block)
	discard_pile.append_array(hand)
	hand.clear()
	_tick_status(player)
	for index in enemies.size():
		var enemy := enemies[index]
		if enemy.hp <= 0:
			continue
		enemy.block = 0
		for effect: Dictionary in intent_for(index):
			_enemy_effect(index, effect)
			if run_state.hp == 0:
				phase = Phase.LOST
				lost.emit()
				return true
		_tick_status(enemy)
		var intents: Array = run_state.db.enemies[enemy.id].intents
		enemy.intent_index = (int(enemy.intent_index) + 1) % intents.size()
	_start_turn()
	return true


func _enemy_effect(index: int, effect: Dictionary) -> void:
	var enemy := enemies[index]
	var amount := int(effect.amount)
	match effect.op:
		"damage":
			attacked.emit(index)
			_attack(enemy, player, amount, int(effect.get("hits", 1)), -1)
		"strength", "block":
			enemy[effect.op] += amount
			unit_effect.emit(index, effect.op, amount)
		"weak", "vulnerable":
			player[effect.op] += amount
			unit_effect.emit(-1, effect.op, amount)
		_: push_error("Unknown enemy intent %s" % effect.op)


func _tick_status(unit: Dictionary) -> void:
	for id in ["weak", "vulnerable"]:
		unit[id] = maxi(0, int(unit[id]) - 1)
