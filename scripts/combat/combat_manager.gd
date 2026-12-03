class_name CombatManager
extends Node

signal card_drawn(copy: Dictionary)
signal reshuffled
signal card_played(hand_index: int)
signal card_exhausted(copy: Dictionary)
signal turn_ended
signal turn_started
signal attacked(source_index: int)
signal unit_effect(unit_index: int, kind: String, amount: int)
signal unit_damaged(unit_index: int, amount: int)
signal unit_blocked(unit_index: int, amount: int)
signal unit_healed(unit_index: int, amount: int)
signal status_changed(unit_index: int, status: String, value: int)
signal orb_changed
signal osty_changed
signal stars_changed(value: int)
signal potion_used(slot_index: int, id: String)
signal enemy_acted(enemy_index: int)
signal state_changed
signal won
signal lost

enum Phase { IDLE, PLAYER, ENEMY, WON, LOST }
const RunState = preload("res://scripts/autoload/game_state.gd")
const HERO := -1
const DEBUFFS := ["vulnerable", "weak", "frail", "poison", "doom"]
const BUFFS := ["strength", "temp_strength", "dexterity", "focus", "thorns", "metallicize",
	"artifact", "ritual", "blur", "barricade", "intangible", "accuracy", "envenom", "noxious_fumes",
	"demon_form", "feel_no_pain", "dark_embrace", "juggernaut", "rupture", "corruption", "echo_form",
	"double_tap", "star_regen", "end_block", "turn_energy", "next_energy", "next_draw"]

var run_state: RunState
var phase := Phase.IDLE
var player := {}
var enemies: Array[Dictionary] = []
var draw_pile: Array[Dictionary] = []
var hand: Array[Dictionary] = []
var discard_pile: Array[Dictionary] = []
var exhaust_pile: Array[Dictionary] = []
var played_powers: Array[Dictionary] = []
var orbs: Array[Dictionary] = []
var orb_slots := 0
var stars := 0
var forged_power := 0
var osty := {"hp": 0, "max_hp": 0}
var turn := 0
var energy := 0
var cards_played := 0
var turn_plays := 0
var next_draw: int:
	get: return player.get("next_draw", 0)
var end_block: int:
	get: return player.get("end_block", 0)
var turn_energy: int:
	get: return player.get("turn_energy", 0)

var _combat_counts := {}
var _turn_counts := {}
var _next_echo := 0
var _claw_bonus := 0
var _instance_id := 0
var _prevent_hits := 0
var _resolving := false


func start_battle(state: RunState, enemy_ids: Array) -> bool:
	if _resolving or phase in [Phase.PLAYER, Phase.ENEMY] or state.hp <= 0 or enemy_ids.is_empty():
		return false
	for id in enemy_ids:
		if not state.db.enemies.has(id):
			return false
	_resolving = true
	run_state = state
	player = _new_stats()
	enemies.clear()
	for id: String in enemy_ids:
		_spawn_enemy(id)
	hand.clear()
	draw_pile.clear()
	discard_pile.clear()
	exhaust_pile.clear()
	played_powers.clear()
	orbs.clear()
	orb_slots = mini(10, int(state.db.classes[state.class_id].orb_slots) + int(state.relic_value("passive", "orb_slot")))
	stars = 0
	forged_power = 0
	osty = {"hp": 0, "max_hp": 0}
	turn = 0
	cards_played = 0
	_next_echo = 0
	_claw_bonus = 0
	_instance_id = 0
	_combat_counts.clear()
	_prevent_hits = int(state.relic_value("before_attack_hit", "prevent_damage"))
	var opening: Array[Dictionary] = []
	for entry in state.deck:
		var copy := _new_copy(entry)
		if "innate" in card_data(copy).keywords:
			opening.append(copy)
		else:
			draw_pile.append(copy)
	run_state.shuffle(draw_pile)
	run_state.shuffle(opening)
	draw_pile.append_array(opening)
	_start_turn(opening.size())
	_finish_action()
	return true


func _new_stats() -> Dictionary:
	var stats := {"block": 0}
	for key in BUFFS + DEBUFFS:
		stats[key] = 0
	return stats


func _spawn_enemy(id: String) -> void:
	var base: Dictionary = run_state.db.enemies[id]
	var level := run_state.ascension
	var hp_scale := 0.04 if base.rank == "normal" else 0.06
	var health := roundi(base.hp * (1.0 + level * hp_scale))
	var unit := _new_stats()
	unit.merge({"id": id, "hp": health, "max_hp": health, "intent_index": 0})
	enemies.append(unit)


func intent_for(index: int) -> Array:
	if not _live_enemy(index):
		return []
	var enemy := enemies[index]
	var data: Dictionary = run_state.db.enemies[enemy.id]
	var row: Array = data.intents[enemy.intent_index].duplicate(true)
	for effect: Dictionary in row:
		if effect.op == "damage":
			var scale := 0.04 if data.rank == "normal" else 0.06
			effect.amount = roundi(effect.amount * (1.0 + run_state.ascension * scale))
	return row


func _new_copy(entry: Dictionary) -> Dictionary:
	var copy := entry.duplicate(true)
	copy.instance_id = _instance_id
	_instance_id += 1
	return copy


func card_data(copy: Dictionary) -> Dictionary:
	var card := run_state.db.get_card(copy.id, copy.get("upgraded", false), copy.get("enchantment", ""))
	for effect: Dictionary in card.effects:
		if effect.get("forged_power", false):
			effect.amount += forged_power
	return card


func _unit(index: int) -> Dictionary:
	return player if index == HERO else enemies[index]


func _live_enemy(index: int) -> bool:
	return index >= 0 and index < enemies.size() and enemies[index].hp > 0


func _living() -> Array:
	return range(enemies.size()).filter(_live_enemy)


func _alive(index: int) -> bool:
	return run_state.hp > 0 if index == HERO else _live_enemy(index)


func _set_status(index: int, key: String, value: int) -> void:
	var unit := _unit(index)
	var delta := value - int(unit[key])
	if delta == 0:
		return
	unit[key] = value
	status_changed.emit(index, key, value)
	unit_effect.emit(index, key, delta)


func _status(index: int, key: String, amount: int) -> void:
	if amount == 0 or not _alive(index):
		return
	var unit := _unit(index)
	if (key in DEBUFFS or (key in ["strength", "dexterity", "focus"] and amount < 0)) and unit.artifact > 0:
		_set_status(index, "artifact", unit.artifact - 1)
		return
	if key == "poison" and index != HERO:
		amount += int(run_state.relic_value("before_poison", "poison_bonus"))
	_set_status(index, key, unit[key] + amount)


func _gain_block(index: int, amount: int) -> void:
	if amount <= 0:
		return
	_set_status(index, "block", _unit(index).block + amount)
	unit_blocked.emit(index, amount)
	if index == HERO and player.juggernaut > 0:
		_random_damage(player.juggernaut)


func _heal(index: int, amount: int) -> void:
	var before: int
	var actual: int
	if index == HERO:
		before = run_state.hp
		run_state.heal(amount)
		actual = run_state.hp - before
	else:
		var enemy := enemies[index]
		before = enemy.hp
		enemy.hp = mini(enemy.max_hp, before + amount)
		actual = enemy.hp - before
	if actual > 0:
		unit_healed.emit(index, actual)
		unit_effect.emit(index, "heal", actual)


func _lose_hp(index: int, amount: int) -> int:
	if amount <= 0 or not _alive(index):
		return 0
	var actual: int
	if index == HERO:
		actual = mini(amount, run_state.hp)
		run_state.lose_hp(actual)
	else:
		actual = mini(amount, enemies[index].hp)
		enemies[index].hp -= actual
	unit_damaged.emit(index, actual)
	unit_effect.emit(index, "damage", actual)
	if index == HERO and run_state.hp == 0:
		_revive()
	return actual


func _revive() -> void:
	var slot := run_state.potions.find("strawberry_fairy")
	if slot != -1:
		var effect: Dictionary = run_state.db.potions.strawberry_fairy.effects[0]
		run_state.remove_potion(slot)
		potion_used.emit(slot, "strawberry_fairy")
		_heal(HERO, maxi(1, roundi(run_state.max_hp * effect.amount / 100.0)))
		return
	for id in run_state.relics:
		for effect: Dictionary in run_state.relic_effects(id, "lethal_damage"):
			if effect.op == "revive":
				run_state.relics.erase(id)
				_heal(HERO, maxi(1, roundi(run_state.max_hp * effect.fraction_max_hp)))
				return


static func attack_damage(base: int, strength: int, weak: int, vulnerable: int) -> int:
	var damage := maxi(0, base + strength)
	if weak > 0:
		damage = floori(damage * 0.75)
	if vulnerable > 0:
		damage = floori(damage * 1.5)
	return damage


func _hit(index: int, amount: int, enemy_attack := false) -> int:
	var unit := _unit(index)
	amount = maxi(0, amount)
	if unit.intangible > 0:
		amount = mini(1, amount)
	var absorbed := mini(amount, unit.block)
	if absorbed > 0:
		unit.block -= absorbed
		status_changed.emit(index, "block", unit.block)
		unit_effect.emit(index, "absorbed", absorbed)
	amount -= absorbed
	if enemy_attack and amount > 0:
		if _prevent_hits > 0:
			_prevent_hits -= 1
			return 0
		var intercepted := mini(amount, osty.hp)
		if intercepted > 0:
			osty.hp -= intercepted
			amount -= intercepted
			osty_changed.emit()
	return _lose_hp(index, amount)


func _random_damage(amount: int) -> void:
	var targets := _living()
	if not targets.is_empty():
		_hit(run_state.pick(targets), amount)


func _change_stars(delta: int) -> void:
	if delta != 0:
		stars += delta
		stars_changed.emit(stars)


func _start_turn(innate_count := 0) -> void:
	phase = Phase.PLAYER
	turn += 1
	turn_plays = 0
	_turn_counts.clear()
	if player.barricade == 0 and player.blur == 0:
		_set_status(HERO, "block", 0)
	_decay(HERO, "blur")
	if turn > 1:
		_decay(HERO, "intangible")
	energy = RunState.BASE_ENERGY + turn_energy + int(player.next_energy)
	var draw := maxi(RunState.BASE_DRAW, innate_count) + next_draw
	_set_status(HERO, "next_energy", 0)
	_set_status(HERO, "next_draw", 0)
	for orb in orbs:
		if orb.type == "plasma":
			energy += 1
	turn_started.emit()
	_poison_tick(HERO)
	if run_state.hp <= 0:
		return
	_status(HERO, "strength", player.demon_form)
	_change_stars(player.star_regen)
	for index: int in _living():
		_status(index, "poison", player.noxious_fumes)
	if turn == 1:
		_trigger_relics("opening")
	_trigger_relics("turn_start")
	if not _living().is_empty():
		draw_cards(draw)
	if turn == 1:
		_trigger_relics("opening_hand_drawn")


func draw_cards(count: int) -> void:
	for i in count:
		if hand.size() >= RunState.HAND_LIMIT or run_state.hp <= 0:
			break
		if draw_pile.is_empty():
			if discard_pile.is_empty():
				break
			draw_pile.assign(discard_pile)
			discard_pile.clear()
			run_state.shuffle(draw_pile)
			reshuffled.emit()
		var copy: Dictionary = draw_pile.pop_back()
		hand.append(copy)
		card_drawn.emit(copy)
		_hand_trigger(copy, "on_draw")


func _hand_trigger(copy: Dictionary, trigger: String) -> void:
	var card := card_data(copy)
	if card.get("effect_trigger") == trigger:
		_resolve(card.effects, HERO, HERO, {"card": card})


func _cost(copy: Dictionary, card: Dictionary) -> int:
	var cost := int(card.cost)
	if cost < 0:
		return cost
	if copy.get("temp_zero_cost", false) or (card.type == "skill" and player.corruption > 0):
		return 0
	if not copy.get("played", false) and (card.get("enchantment") == "efficient" or copy.get("palette", false)):
		cost -= 1
	if turn_plays == 0:
		cost += int(run_state.relic_value("before_card", "cost_delta"))
	return maxi(0, cost)


func card_cost(copy: Dictionary) -> int:
	return _cost(copy, card_data(copy))


func _under_limit() -> bool:
	var limit := int(run_state.relic_value("passive", "turn_card_limit"))
	return limit == 0 or turn_plays < limit


func can_play(hand_index: int, target_index := -1) -> bool:
	if _resolving or phase != Phase.PLAYER or hand_index < 0 or hand_index >= hand.size() or not _under_limit():
		return false
	var copy := hand[hand_index]
	var card := card_data(copy)
	var cost := _cost(copy, card)
	return cost >= -1 and cost <= energy and stars >= int(card.star_cost) and "unplayable" not in card.keywords and (
		card.target != "enemy" or _live_enemy(target_index))


func play_card(hand_index: int, target_index := -1) -> bool:
	if not can_play(hand_index, target_index):
		return false
	_resolving = true
	_play(hand_index, target_index, false)
	_finish_action()
	return true


func _play(index: int, target: int, free: bool) -> void:
	var copy: Dictionary = hand.pop_at(index)
	var card := card_data(copy)
	var cost := _cost(copy, card)
	var paid := energy if cost == -1 else cost
	if not free:
		energy -= paid
		_change_stars(-int(card.star_cost))
	var first: bool = not copy.get("played", false)
	copy.played = true
	var ctx := {"card": card, "previous": turn_plays, "x": paid, "damage_bonus": 0}
	if card.type == "attack" and _combat_counts.get("attack", 0) == 0:
		ctx.damage_bonus = int(run_state.relic_value("before_card", "damage_bonus"))
	var repeats := 1 + int("replay" in card.keywords) + int(first and card.get("enchantment") == "replay")
	if turn_plays < int(player.echo_form):
		repeats += 1
	if _next_echo > 0:
		repeats += _next_echo
		_next_echo = 0
	if card.type == "attack" and player.double_tap > 0:
		repeats += 1
		_decay(HERO, "double_tap")
	turn_plays += 1
	cards_played += 1
	for counts: Dictionary in [_combat_counts, _turn_counts]:
		counts[card.type] = counts.get(card.type, 0) + 1
	card_played.emit(index)
	# Capture the triggering counts before another card can be played by Sly.
	var triggers := _play_triggers(card.type)
	for i in repeats:
		if run_state.hp <= 0:
			break
		if card.type == "attack":
			attacked.emit(HERO)
		_resolve(card.effects, HERO, target, ctx)
	if run_state.hp > 0:
		var modifier: Dictionary = card.get("modifier", {})
		if modifier.get("timing") == "on_play":
			var effect: Dictionary = modifier if run_state.class_id == modifier.if_class else modifier.otherwise
			_resolve([effect], HERO, HERO)
		if first and card.get("enchantment") == "swift":
			draw_cards(int(modifier.amount))
	if "exhaust" in card.keywords or (card.type == "skill" and player.corruption > 0):
		_exhaust(copy)
	elif card.type == "power":
		played_powers.append(copy)
	else:
		discard_pile.append(copy)
	_resolve(triggers, HERO, HERO)


func _play_triggers(type: String) -> Array:
	var effects := []
	for id in run_state.relics:
		var relic: Dictionary = run_state.db.relics[id]
		if relic.trigger != "card_played":
			continue
		var params: Dictionary = relic.params
		if params.get("card_type", type) != type:
			continue
		var count := cards_played if params.scope == "combat" else turn_plays
		if params.has("card_type"):
			count = (_combat_counts if params.scope == "combat" else _turn_counts)[type]
		if count > int(params.get("limit", count)) or count != int(params.get("at_count", count)):
			continue
		if count % int(params.get("interval", 1)) == 0:
			effects.append_array(params.effects)
	return effects


func _trigger_relics(trigger: String) -> void:
	for id in run_state.relics.duplicate():
		var params: Dictionary = run_state.db.relics[id].params
		if trigger == "turn_start" and (turn != int(params.get("turn", turn)) or turn % int(params.get("interval", 1)) != 0):
			continue
		for effect: Dictionary in run_state.relic_effects(id, trigger):
			if effect.op == "enchant_card":
				var eligible := hand.filter(func(c): return run_state.db.can_enchant(c.id, effect.enchantment))
				if not eligible.is_empty():
					var copy: Dictionary = run_state.pick(eligible)
					copy.palette = true
			else:
				_resolve([effect], HERO, HERO)


func _exhaust(copy: Dictionary) -> void:
	exhaust_pile.append(copy)
	card_exhausted.emit(copy)
	if run_state.hp > 0:
		_gain_block(HERO, player.feel_no_pain)
		draw_cards(player.dark_embrace)


func _create_card(id: String, pile: String, plus := false, zero := false) -> void:
	var copy := _new_copy({"id": id, "upgraded": plus, "enchantment": "", "temp_zero_cost": zero})
	if pile == "draw":
		draw_pile.insert(run_state.rng.randi_range(0, draw_pile.size()), copy)
	elif pile == "hand" and hand.size() < RunState.HAND_LIMIT:
		hand.append(copy)
	else:
		discard_pile.append(copy)


func _remove_from_hand(effect: Dictionary, ctx: Dictionary) -> int:
	var choices: Array = hand.duplicate()
	if effect.op in ["discard_random", "exhaust_random"]:
		run_state.shuffle(choices)
		choices = choices.slice(0, int(effect.amount))
	elif ctx.has("selected"):
		choices = ctx.selected
	var discarded := 0
	for copy: Dictionary in choices:
		var slot := hand.find(copy)
		if slot == -1 or run_state.hp <= 0:
			continue
		if effect.op in ["exhaust_random", "exhaust_hand"]:
			_exhaust(hand.pop_at(slot))
			continue
		discarded += 1
		var card := card_data(copy)
		if ctx.has("card") and "sly" in card.keywords and _under_limit() and not _living().is_empty():
			var target := int(run_state.pick(_living())) if card.target == "enemy" else HERO
			_play(slot, target, true)
		else:
			discard_pile.append(hand.pop_at(slot))
	return discarded


func _targets(effect: Dictionary, actor: int, target: int, ctx: Dictionary) -> Array:
	if actor >= 0:
		return [HERO]
	var card: Dictionary = ctx.get("card", {})
	if effect.get("aoe", false) or effect.get("target") == "all_enemies" or card.get("target") == "all_enemies":
		return _living()
	if effect.get("random", false):
		var living := _living()
		return [] if living.is_empty() else [run_state.pick(living)]
	if card.get("target") == "self":
		return [HERO]
	return [target] if _alive(target) else []


func _resolve(effects: Array, actor: int, target: int, ctx: Dictionary = {}) -> void:
	var discarded := 0
	for effect: Dictionary in effects:
		if not _alive(actor):
			break
		var amount := int(effect.get("amount", 1))
		var op: String = effect.op
		match op:
			"damage", "osty_attack":
				if op == "damage" or osty.hp > 0:
					_deal_damage(effect, actor, target, ctx)
			"block":
				if ctx.has("card"):
					amount += int(_unit(actor).dexterity)
					if _unit(actor).frail > 0:
						amount = floori(amount * 0.75)
				_gain_block(actor, amount)
			"heal", "heal_self":
				if effect.get("unit") == "percent_max_hp":
					var maximum := run_state.max_hp if actor == HERO else int(enemies[actor].max_hp)
					amount = roundi(maximum * amount / 100.0)
				_heal(actor, amount)
			"lose_hp":
				if _unit(actor).intangible > 0:
					amount = mini(1, amount)
				if _lose_hp(actor, amount) > 0 and ctx.has("card"):
					_status(actor, "strength", _unit(actor).rupture)
			"gain_max_hp": run_state.max_hp += amount
			"gain_gold": run_state.add_gold(amount)
			"steal_gold": run_state.spend_gold(mini(run_state.gold, amount))
			"draw": draw_cards(amount * (discarded if effect.get("per_discarded", false) else 1))
			"energy": energy += amount
			"stars": _change_stars(amount)
			"forge":
				if forged_power == 0:
					_create_card("token_royal_brush", "hand")
				forged_power += amount
			"discard_random", "discard_hand", "exhaust_random", "exhaust_hand":
				discarded = _remove_from_hand(effect, ctx)
			"upgrade_hand":
				for copy in hand:
					copy.upgraded = true
			"add_card", "add_status_card":
				for i in int(effect.get("count", amount)):
					var id: String = effect.get("id", "")
					if effect.get("pool") == "colorless":
						id = run_state.pick(run_state.db.cards_for_class("colorless"))
					_create_card(id, effect.pile, effect.get("upgraded", false), effect.get("temp_zero_cost", false))
			"channel":
				for i in amount:
					_channel(effect.orb)
			"evoke":
				for i in int(effect.get("times", amount)):
					_evoke(effect.get("keep", false))
			"orb_slot":
				orb_slots = mini(10, orb_slots + amount)
				orb_changed.emit()
			"summon":
				amount += int(run_state.relic_value("before_summon", "summon_bonus"))
				osty.max_hp = amount if osty.hp <= 0 else int(osty.max_hp) + amount
				osty.hp += amount
				osty_changed.emit()
			"split_or_summon":
				var count := _living().filter(func(i): return enemies[i].id == effect.id).size()
				for i in mini(amount, int(effect.limit) - count):
					_spawn_enemy(effect.id)
			"double_strength":
				_status(actor, "strength", _unit(actor).strength + _unit(actor).temp_strength)
			"multiply_poison":
				for index: int in _targets(effect, actor, target, ctx):
					if _unit(index).poison > 0:
						if _unit(index).artifact > 0:
							_decay(index, "artifact")
						else:
							_set_status(index, "poison", _unit(index).poison * amount)
			_:
				if op in DEBUFFS or (op in BUFFS and effect.get("target") == "all_enemies"):
					for index: int in _targets(effect, actor, target, ctx):
						_status(index, op, amount)
				elif op == "echo_form" and effect.get("duration") == "next_card":
					_next_echo += amount
				elif op in BUFFS:
					_status(actor, op, amount)
				else:
					push_error("Unknown combat effect: " + op)


func _deal_damage(effect: Dictionary, actor: int, target: int, ctx: Dictionary) -> void:
	var card: Dictionary = ctx.get("card", {})
	var is_attack := actor >= 0 or not card.is_empty()
	var unit := _unit(actor)
	var base := int(effect.amount) + int(ctx.get("damage_bonus", 0))
	if effect.get("block_as_damage", false):
		base += int(unit.block)
	if effect.get("use_osty_hp", false):
		base += int(osty.hp)
	if effect.has("per_strike"):
		var strikes := run_state.deck.filter(func(c): return str(c.id).ends_with("_strike")).size()
		base += int(effect.per_strike) * strikes
	base += int(effect.get("per_card_played", 0)) * int(ctx.get("previous", 0))
	base += int(effect.get("per_exhaust", 0)) * exhaust_pile.size()
	base += int(effect.get("per_orb", 0)) * orbs.size()
	if effect.has("claw_scale"):
		base += _claw_bonus
		_claw_bonus += int(effect.claw_scale)
	if card.get("id") == "token_shiv":
		base += int(unit.accuracy)
	var hits := int(effect.get("hits", 1))
	if effect.get("x_times", false):
		hits *= int(ctx.get("x", 0))
	for hit in hits:
		for index: int in _targets(effect, actor, target, ctx):
			if not _alive(actor) or not _alive(index):
				continue
			var defender := _unit(index)
			var damage := base
			if is_attack:
				var bonus := int(effect.get("if_vulnerable_bonus", 0)) if defender.vulnerable > 0 else 0
				var strength := (int(unit.strength) + int(unit.temp_strength)) * int(effect.get("scale_strength", 1))
				damage = attack_damage(base + bonus, strength, unit.weak, defender.vulnerable)
			var actual := _hit(index, damage, actor >= 0)
			if index >= 0 and not _live_enemy(index):
				run_state.max_hp += int(effect.get("kill_max_hp", 0))
			if effect.get("lifesteal", false) and actual > 0:
				_heal(actor, actual)
			if is_attack:
				if actual > 0:
					_status(index, "poison", unit.envenom)
				var modifier: Dictionary = card.get("modifier", {})
				if modifier.get("timing") == "on_hit":
					_status(index, modifier.op, int(modifier.amount))
				if defender.thorns > 0 and damage > 0:
					_hit(actor, defender.thorns)


func _channel(kind: String) -> void:
	if orb_slots <= 0:
		return
	if orbs.size() >= orb_slots:
		_evoke(false)
	orbs.append({"type": kind, "charge": 6 if kind == "dark" else 0})
	orb_changed.emit()


func _evoke(keep: bool) -> void:
	if orbs.is_empty():
		return
	var orb := orbs[0]
	if not keep:
		orbs.pop_front()
	match orb.type:
		"lightning": _random_damage(8 + int(player.focus))
		"frost": _gain_block(HERO, 5 + int(player.focus))
		"plasma": energy += 2
		"dark":
			var living := _living()
			if not living.is_empty():
				var weakest: int = living[0]
				for i: int in living:
					if enemies[i].hp < enemies[weakest].hp:
						weakest = i
				_hit(weakest, orb.charge)
	orb_changed.emit()


func _orb_passives() -> void:
	for orb in orbs:
		match orb.type:
			"lightning": _random_damage(3 + int(player.focus))
			"frost": _gain_block(HERO, 2 + int(player.focus))
			"dark":
				orb.charge += maxi(0, 6 + int(player.focus))
				orb_changed.emit()


func use_potion(slot_index: int, enemy_index := -1, hand_indices: Variant = null) -> bool:
	if _resolving or phase != Phase.PLAYER or slot_index < 0 or slot_index >= run_state.potions.size():
		return false
	var id := run_state.potions[slot_index]
	var potion: Dictionary = run_state.db.potions[id]
	if (potion.target == "enemy" and not _live_enemy(enemy_index)) or potion.effects[0].get("automatic", false):
		return false
	var ctx := {}
	if hand_indices != null:
		if id != "redraw_potion" or not hand_indices is Array:
			return false
		var selected := []
		for index in hand_indices:
			if typeof(index) != TYPE_INT or index < 0 or index >= hand.size() or hand_indices.count(index) != 1:
				return false
			selected.append(hand[index])
		ctx.selected = selected
	_resolving = true
	run_state.remove_potion(slot_index)
	potion_used.emit(slot_index, id)
	_resolve(potion.effects, HERO, enemy_index if potion.target == "enemy" else HERO, ctx)
	_finish_action()
	return true


func _decay(index: int, key: String) -> void:
	_set_status(index, key, maxi(0, int(_unit(index)[key]) - 1))


func _poison_tick(index: int) -> void:
	var unit := _unit(index)
	if unit.poison > 0:
		_lose_hp(index, mini(1, unit.poison) if unit.intangible > 0 else int(unit.poison))
		_decay(index, "poison")


func _end_statuses(index: int) -> void:
	var unit := _unit(index)
	_gain_block(index, unit.end_block)
	_gain_block(index, unit.metallicize)
	_status(index, "strength", unit.ritual)
	_set_status(index, "temp_strength", 0)
	for key in ["vulnerable", "weak", "frail"]:
		_decay(index, key)


func end_turn(retain_index := -1) -> bool:
	if _resolving or phase != Phase.PLAYER:
		return false
	if retain_index < -1 or retain_index >= hand.size():
		return false
	var retain_limit := int(run_state.relic_value("turn_end", "retain_card"))
	# retain_card specifies "maximum" instead of "amount"; the current relic keeps one.
	if retain_index >= 0 and retain_limit == 0:
		return false
	_resolving = true
	phase = Phase.ENEMY
	turn_ended.emit()
	_end_statuses(HERO)
	for copy: Dictionary in hand.duplicate():
		_hand_trigger(copy, "turn_end_in_hand")
	_cleanup_hand(retain_index, retain_limit)
	_orb_passives()
	# Reinforcements take their first action on the following enemy turn.
	for index: int in _living():
		if run_state.hp <= 0:
			break
		_enemy_turn(index)
	if run_state.hp > 0 and not _living().is_empty():
		_start_turn()
	_finish_action()
	return true


func _cleanup_hand(retain_index: int, retain_limit: int) -> void:
	var retained: Dictionary = hand[retain_index] if retain_index >= 0 else {}
	var index := 0
	while index < hand.size():
		var copy := hand[index]
		var keys: Array = card_data(copy).keywords
		if "ethereal" in keys:
			_exhaust(hand.pop_at(index))
		elif "retain" in keys or (retain_limit > 0 and (retained.is_empty() or retained == copy)):
			if "retain" not in keys:
				retained = copy
			index += 1
		else:
			discard_pile.append(hand.pop_at(index))


func _enemy_turn(index: int) -> void:
	var unit := enemies[index]
	if unit.barricade == 0 and unit.blur == 0:
		_set_status(index, "block", 0)
	_decay(index, "blur")
	_poison_tick(index)
	if not _live_enemy(index):
		return
	var row := intent_for(index)
	for effect: Dictionary in row:
		if not _alive(HERO) or not _live_enemy(index):
			break
		if effect.op == "damage":
			attacked.emit(index)
		_resolve([effect], index, HERO)
	if _live_enemy(index):
		_end_statuses(index)
		_decay(index, "intangible")
		var intents: Array = run_state.db.enemies[unit.id].intents
		unit.intent_index = (int(unit.intent_index) + 1) % intents.size()
	if _live_enemy(index) and unit.doom >= unit.hp:
		_lose_hp(index, unit.hp)
	enemy_acted.emit(index)


func _finish_action() -> void:
	if run_state.hp <= 0:
		phase = Phase.LOST
	elif _living().is_empty():
		phase = Phase.WON
		_trigger_relics("victory")
		if not run_state.pending_event_combat.is_empty():
			run_state.resolve_event_victory()
	state_changed.emit()
	_resolving = false
	match phase:
		Phase.WON: won.emit()
		Phase.LOST: lost.emit()
