extends Node

const Database = preload("res://scripts/autoload/data_db.gd")
const BASE_ENERGY := 3
const BASE_DRAW := 5
const HAND_LIMIT := 10
const SAVE_PATH := "user://doodle_spire_2.save"
const SAVE_FIELDS := ["run_seed", "class_id", "ascension", "act_index", "biome_id", "max_hp",
	"hp", "gold", "max_potions", "potions", "deck", "relics", "remove_count", "ancient_pending",
	"potion_drop_chance", "boss_relic_pending", "pending_event_combat", "floors", "route", "node_completed"]

@onready var db: Database = get_node("/root/DataDB")
var rng := RandomNumberGenerator.new()
var run_seed: int
var class_id := "crayon_knight"
var ascension := 0
var act_index := 1
var biome_id := "overgrowth"
var max_hp := 80
var MAX_HP: int:
	get: return max_hp
var hp := 80
var gold := 99
var max_potions := 3
var potions: Array[String] = []
var deck: Array[Dictionary] = []
var relics: Array[String] = []
var remove_count := 0
var ancient_pending := true
var potion_drop_chance := 0.40
var boss_relic_pending := false
var pending_event_combat := {}
var floors: Array = []
var route: Array[String] = []
var node_completed := true


func new_run(seed_value: Variant = null, chosen_class := "crayon_knight", chosen_ascension := 0,
		chosen_act1_biome := "") -> void:
	if seed_value == null:
		rng.randomize()
	else:
		rng.seed = int(seed_value)
	run_seed = rng.seed
	class_id = chosen_class if db.classes.has(chosen_class) else "crayon_knight"
	ascension = clampi(chosen_ascension, 0, 10)
	act_index = 1
	biome_id = chosen_act1_biome if chosen_act1_biome in ["overgrowth", "underdocks"] else pick(["overgrowth", "underdocks"])
	var hero: Dictionary = db.classes[class_id]
	max_hp = int(hero.max_hp)
	hp = max_hp
	gold = 99
	max_potions = 3
	remove_count = 0
	ancient_pending = true
	boss_relic_pending = false
	potion_drop_chance = 0.40
	pending_event_combat.clear()
	relics.clear()
	potions.clear()
	deck.clear()
	for id: String in hero.starter_deck:
		add_card(id)
	add_relic(hero.starter_relic)
	if ascension == 10:
		var curses := db.cards_for_class("curse")
		add_card("curse_clumsy" if db.cards.has("curse_clumsy") else curses[0])
	_generate_map()


func pick(items: Array) -> Variant:
	return items[rng.randi_range(0, items.size() - 1)]


func shuffle(items: Array) -> void:
	for i in range(items.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var item = items[i]
		items[i] = items[j]
		items[j] = item


func add_card(id: String, upgraded := false, enchantment := "") -> bool:
	id = db.LEGACY_CARDS.get(id, id)
	if not db.cards.has(id) or (enchantment != "" and not db.can_enchant(id, enchantment)):
		return false
	deck.append({"id": id, "upgraded": upgraded, "enchantment": enchantment})
	return true


func _valid_card(index: int) -> bool:
	return index >= 0 and index < deck.size()


func remove_card(index: int) -> bool:
	if not _valid_card(index):
		return false
	deck.remove_at(index)
	return true


func upgrade_card(index: int) -> bool:
	if not _valid_card(index) or deck[index].upgraded:
		return false
	deck[index].upgraded = true
	return true


func enchant_card(index: int, stamp: String) -> bool:
	if not _valid_card(index) or not db.can_enchant(deck[index].id, stamp):
		return false
	deck[index].enchantment = stamp
	return true


func eligible_stamps(index: int) -> Array:
	if not _valid_card(index) or deck[index].get("enchantment", "") != "":
		return []
	return db.enchantments.keys().filter(func(id): return db.can_enchant(deck[index].id, id))


func eligible_cards(op: String, rule: Dictionary = {}) -> Array:
	var indices := []
	for i in deck.size():
		var copy := deck[i]
		var card: Dictionary = db.cards[copy.id]
		if rule.get("rarity", card.rarity) != card.rarity or rule.get("card_type", card.type) != card.type:
			continue
		if op == "upgrade_card" and copy.upgraded:
			continue
		if op == "enchant_card":
			var stamps := eligible_stamps(i)
			var stamp: String = rule.get("enchantment", "choose_eligible")
			if stamps.is_empty() or (stamp != "choose_eligible" and stamp not in stamps):
				continue
		indices.append(i)
	return indices


func transform_card(index: int) -> bool:
	if not _valid_card(index):
		return false
	var choices := db.cards_for_class(class_id, ["common", "uncommon", "rare"])
	choices.erase(deck[index].id)
	if choices.is_empty():
		return false
	deck[index] = {"id": pick(choices), "upgraded": false, "enchantment": ""}
	return true


func duplicate_card(index: int) -> bool:
	if not _valid_card(index):
		return false
	deck.append(deck[index].duplicate(true))
	return true


func add_gold(amount: int) -> void:
	gold += maxi(0, amount)


func spend_gold(amount: int) -> bool:
	if amount < 0 or gold < amount:
		return false
	gold -= amount
	return true


func add_potion(id: String) -> bool:
	if potions.size() >= max_potions or not db.potions.has(id):
		return false
	potions.append(id)
	return true


func remove_potion(index: int) -> bool:
	if index < 0 or index >= potions.size():
		return false
	potions.remove_at(index)
	return true


func heal(amount: int) -> void:
	hp = mini(max_hp, hp + maxi(0, amount))


func lose_hp(amount: int) -> void:
	hp = maxi(0, hp - maxi(0, amount))


func relic_effects(id: String, trigger: String) -> Array:
	var relic: Dictionary = db.relics[id]
	if relic.trigger == trigger:
		return relic.params.effects
	var result := []
	if relic.trigger == "passive":
		for effect: Dictionary in relic.params.effects:
			if effect.op == "on" and effect.trigger == trigger:
				result.append_array(effect.effects)
	return result


func relic_value(trigger: String, op: String, fallback := 0.0) -> float:
	var value := fallback
	for id in relics:
		for effect: Dictionary in relic_effects(id, trigger):
			if effect.op == op:
				value += float(effect.get("amount", 1))
	return value


func add_relic(id: String, card_index := -1) -> bool:
	if not db.relics.has(id) or id in relics:
		return false
	for effect: Dictionary in relic_effects(id, "pickup"):
		match effect.op:
			"upgrade_card":
				var choices := range(deck.size()).filter(func(i): return not deck[i].upgraded)
				shuffle(choices)
				for i: int in choices.slice(0, int(effect.count)):
					upgrade_card(i)
			"enchant_card", "copy_card":
				var choices := eligible_cards(effect.op, effect)
				if card_index == -1 and not choices.is_empty():
					card_index = pick(choices)
				if card_index not in choices:
					return false
				if effect.op == "copy_card":
					duplicate_card(card_index)
				else:
					enchant_card(card_index, effect.enchantment)
			"gain_max_hp": max_hp += int(effect.amount)
			"heal": heal(int(effect.amount))
	relics.append(id)
	_update_potion_slots()
	if db.relics[id].tier == "boss":
		boss_relic_pending = false
	return true


func _update_potion_slots() -> void:
	max_potions = mini(5, 3 + int(relic_value("passive", "potion_slots")))


func relic_pool(tier: String) -> Array:
	return db.relics_by_tier(tier).filter(func(id):
		var owner: String = db.relics[id].get("class_id", "")
		if id in relics or (owner != "" and owner != class_id):
			return false
		for effect: Dictionary in relic_effects(id, "pickup"):
			if effect.op in ["copy_card", "enchant_card"] and eligible_cards(effect.op, effect).is_empty():
				return false
		return true)


func grant_relic_by_tier(tier: String, card_index := -1) -> String:
	var choices := relic_pool(tier)
	shuffle(choices)
	for id: String in choices:
		if add_relic(id, card_index):
			return id
	return ""


func roll_relic() -> String:
	var roll := rng.randf()
	var tier := "common" if roll < 0.55 else ("uncommon" if roll < 0.88 else "rare")
	for candidate in [tier, "common", "uncommon", "rare"]:
		var pool := relic_pool(candidate)
		if not pool.is_empty():
			return pick(pool)
	return ""


func grant_random_relic() -> String:
	var id := roll_relic()
	return id if add_relic(id) else ""


func roll_card_rewards() -> Array:
	var count := maxi(3, int(relic_value("card_reward", "set_choices")))
	count += int(relic_value("card_reward", "choices_delta"))
	var choices := db.cards_for_class(class_id, ["common", "uncommon", "rare"])
	shuffle(choices)
	return choices.slice(0, count)


func roll_boss_relics() -> Array:
	var choices := relic_pool("boss")
	shuffle(choices)
	return choices.slice(0, 3)


func roll_potion_drop() -> String:
	if rng.randf() < minf(1.0, potion_drop_chance + relic_value("potion_drop_roll", "add_probability")):
		potion_drop_chance = 0.40
		return db.random_potion(rng, class_id)
	potion_drop_chance = minf(1.0, potion_drop_chance + 0.10)
	return ""


func gold_reward(amount: int) -> int:
	var multiplier := relic_value("gold_reward", "multiply_gold_reward")
	return roundi(amount * (multiplier if multiplier > 0 else 1.0))


func shop_price(base: int, service := "") -> int:
	var price := base
	if service == "remove_card":
		price += int(relic_value("shop_price", "price_delta"))
	var discount := relic_value("shop_price", "price_multiplier")
	return maxi(0, roundi(price * (1.0 + ascension * 0.02) * (discount if discount > 0 else 1.0)))


func remove_at_shop(index: int) -> bool:
	if not _valid_card(index) or not spend_gold(shop_price(75 + remove_count * 25, "remove_card")):
		return false
	remove_card(index)
	remove_count += 1
	return true


func rest_heal_amount() -> int:
	if relic_value("passive", "disable_rest_heal") > 0:
		return 0
	return mini(max_hp - hp, roundi(max_hp * 0.30) + int(relic_value("rest_heal", "heal")))


func rest_heal() -> void:
	heal(rest_heal_amount())


func roll_ancient_blessings() -> Array:
	var choices := db.ancients.keys()
	shuffle(choices)
	return choices.slice(0, 3)


func apply_ancient_blessing(id: String, selection: Dictionary = {}) -> bool:
	if not ancient_pending or not db.ancients.has(id):
		return false
	var effect: Dictionary = db.ancients[id].params.effects[0]
	match effect.op:
		"gain_gold": add_gold(int(effect.amount))
		"gain_max_hp": max_hp += int(effect.amount)
		"add_card": add_card(pick(db.cards_for_class(class_id, [effect.rarity])))
		"enchant_card":
			var eligible := eligible_cards("enchant_card", effect)
			if eligible.is_empty():
				return false
			var i := int(selection.card_index) if selection.has("card_index") else int(pick(eligible))
			if i not in eligible:
				return false
			var stamps := eligible_stamps(i)
			var stamp: String = selection.enchantment if selection.has("enchantment") else pick(stamps)
			if stamp not in stamps or not enchant_card(i, stamp):
				return false
		"upgrade_card":
			if not upgrade_card(int(selection.get("card_index", -1))):
				return false
		"exchange_relic":
			if relics.is_empty():
				return false
			var old: String = selection.get("relic_id", relics[0])
			if old not in relics or grant_relic_by_tier(effect.reward_tier) == "":
				return false
			relics.erase(old)
			_update_potion_slots()
			potions.resize(mini(max_potions, potions.size()))
		"remove_card":
			var eligible := range(deck.size()).filter(func(i): return db.cards[deck[i].id].rarity == effect.rarity)
			var indices: Array = selection.get("indices", eligible.slice(0, int(effect.count))).duplicate()
			if indices.size() != int(effect.count):
				return false
			for i in indices:
				if typeof(i) != TYPE_INT or i not in eligible or indices.count(i) != 1:
					return false
			indices.sort()
			indices.reverse()
			for i: int in indices:
				remove_card(i)
		_: return false
	ancient_pending = false
	return true


func _generate_map() -> void:
	floors.clear()
	route.clear()
	node_completed = true
	for number in range(1, 16):
		var row := []
		for lane in (1 if number == 15 else 4):
			row.append({"id": "%d-%d" % [number, lane], "floor": number,
				"lane": 1 if number == 15 else lane, "type": "battle", "next": []})
		floors.append(row)
		if number == 1:
			continue
		var previous: Array = floors[number - 2]
		for lane in previous.size():
			previous[lane].next.append(row[mini(lane, row.size() - 1)].id)
		if row.size() > 1:
			# Each lane boundary gets at most one diagonal, so edges cannot cross.
			var boundaries := [0, 1, 2]
			shuffle(boundaries)
			for left: int in boundaries.slice(0, rng.randi_range(1, 3)):
				var rightward := rng.randi_range(0, 1)
				previous[left + rightward].next.append(row[left + 1 - rightward].id)
		for node: Dictionary in row:
			match number:
				8: node.type = "treasure"
				14: node.type = "rest"
				15: node.type = "boss"
				_:
					var pool := ["battle", "battle", "battle", "battle", "event", "event"]
					var special_parent := previous.any(func(p): return node.id in p.next and p.type in ["shop", "elite", "rest"])
					if not special_parent and number != 13:
						pool.append_array(["shop", "rest"])
						if number >= 5:
							pool.append("elite")
					node.type = pick(pool)


func available_nodes() -> Array:
	if not node_completed or route.size() >= floors.size() or hp <= 0:
		return []
	if route.is_empty():
		return floors[0].duplicate()
	var previous := current_node()
	return floors[route.size()].filter(func(node): return node.id in previous.next)


func current_node() -> Dictionary:
	if not route.is_empty():
		for node in floors[route.size() - 1]:
			if node.id == route.back():
				return node
	return {}


func enter_node(id: String) -> bool:
	for node in available_nodes():
		if node.id == id:
			ancient_pending = false
			route.append(id)
			node_completed = false
			return true
	return false


func complete_node() -> void:
	if node_completed:
		return
	node_completed = true
	if current_node().get("type") == "boss" and act_index < 3 and hp > 0:
		boss_relic_pending = true
		heal(roundi((max_hp - hp) * (0.50 if ascension >= 5 else 0.75)))


func encounter_for(floor_number: int, type: String) -> Array:
	var key: String
	match type:
		"battle": key = "easy_pool" if floor_number <= 3 else "hard_pool"
		"elite", "boss": key = type + "_pool"
		"event":
			if pending_event_combat.has("enemy_ids"):
				return pending_event_combat.enemy_ids.duplicate()
			key = pending_event_combat.get("pool", "")
		_: return []
	var pool: Array = db.acts[biome_id].get(key, [])
	return [] if pool.is_empty() else pick(pool).duplicate()


func advance_act() -> bool:
	if act_index >= 3 or not node_completed or current_node().get("type") != "boss" or hp <= 0:
		return false
	act_index += 1
	biome_id = "hive" if act_index == 2 else "glory"
	boss_relic_pending = false
	ancient_pending = true
	pending_event_combat.clear()
	_generate_map()
	return true


func resolve_event_victory() -> void:
	for reward: Dictionary in pending_event_combat.get("on_victory", []):
		match reward.action:
			"gain_gold": add_gold(int(reward.amount))
			"gain_relic":
				for i in int(reward.get("count", 1)):
					grant_relic_by_tier(reward.tier)
	pending_event_combat.clear()


func save_run(path := SAVE_PATH) -> bool:
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return false
	var data := {"version": 1, "rng_state": rng.state}
	for field: String in SAVE_FIELDS:
		data[field] = get(field)
	# Native Variants preserve typed arrays and the full 64-bit RNG state.
	var written := file.store_var(data)
	file.flush()
	var ok := written and file.get_error() == OK
	file.close()
	return ok and DirAccess.rename_absolute(path + ".tmp", path) == OK


func load_run(path := SAVE_PATH) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var data = file.get_var(false)
	if not data is Dictionary or data.get("version") != 1 or typeof(data.get("rng_state")) != TYPE_INT:
		return false
	for field: String in SAVE_FIELDS:
		if not data.has(field) or typeof(data[field]) != typeof(get(field)):
			return false
	if not db.classes.has(data.class_id) or not db.acts.has(data.biome_id) or data.floors.size() != 15:
		return false
	for field: String in SAVE_FIELDS:
		set(field, data[field])
	rng.seed = run_seed
	rng.state = data.rng_state
	return true


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func clear_save() -> void:
	if has_save():
		DirAccess.remove_absolute(SAVE_PATH)
