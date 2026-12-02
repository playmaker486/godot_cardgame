extends Node

const Database = preload("res://scripts/autoload/data_db.gd")
const MAX_HP := 65
const BASE_ENERGY := 3
const BASE_DRAW := 5
const HAND_LIMIT := 10
const FLOORS := [
	["battle", "battle"], ["battle", "treasure"], ["battle", "rest"],
	["elite", "battle"], ["treasure", "rest"], ["rest"], ["boss"]
]

@onready var db: Database = get_node("/root/DataDB")
var rng := RandomNumberGenerator.new()
var run_seed: int
var hp: int
var deck: Array[Dictionary] = []
var relics: Array[String] = []
var floors: Array = []
var route: Array[String] = []
var node_completed := true


func new_run(seed_value: Variant = null) -> void:
	if seed_value == null:
		rng.randomize()
	else:
		rng.seed = int(seed_value)
	run_seed = rng.seed
	hp = MAX_HP
	deck.clear()
	for id in ["crayon_poke", "eraser_guard"]:
		for copy in 4:
			add_card(id)
	add_card("doodle_bonk")
	add_card("tape_patch")
	relics.assign(["sticker_star"])
	route.clear()
	node_completed = true
	_generate_map()


func add_card(id: String, upgraded := false) -> bool:
	if not db.cards.has(id):
		return false
	deck.append({"id": id, "upgraded": upgraded})
	return true


func upgrade_card(index: int) -> bool:
	if index < 0 or index >= deck.size() or deck[index].upgraded:
		return false
	deck[index].upgraded = true
	return true


func add_relic(id: String) -> bool:
	if not db.relics.has(id) or id in relics:
		return false
	relics.append(id)
	return true


func grant_random_relic() -> String:
	var choices := db.relics.keys().filter(func(id): return id not in relics)
	if choices.is_empty():
		return ""
	var id: String = choices[rng.randi_range(0, choices.size() - 1)]
	add_relic(id)
	return id


func heal(amount: int) -> void:
	hp = mini(MAX_HP, hp + maxi(0, amount))


func lose_hp(amount: int) -> void:
	hp = maxi(0, hp - maxi(0, amount))


func rest_heal_amount() -> int:
	return mini(MAX_HP - hp, roundi(MAX_HP * 0.30))


func rest_heal() -> void:
	heal(rest_heal_amount())


func shuffle(items: Array) -> void:
	for i in range(items.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var item = items[i]
		items[i] = items[j]
		items[j] = item


func _generate_map() -> void:
	floors.clear()
	for i in FLOORS.size():
		var types: Array = FLOORS[i].duplicate()
		shuffle(types)
		var floor_nodes := []
		for lane in types.size():
			floor_nodes.append({"id": "%d-%d" % [i + 1, lane], "floor": i + 1,
					"type": types[lane], "next": []})
		floors.append(floor_nodes)
	for i in range(floors.size() - 1):
		var following: Array = floors[i + 1]
		var fork_lane := rng.randi_range(0, floors[i].size() - 1)
		for lane in floors[i].size():
			var edges: Array = floors[i][lane].next
			edges.append(following[mini(lane, following.size() - 1)].id)
			if following.size() == 2 and (i == 0 or lane == fork_lane):
				edges.append(following[1 - lane].id)


func available_nodes() -> Array:
	if not node_completed or route.size() >= floors.size() or hp <= 0:
		return []
	if route.is_empty():
		return floors[0].duplicate()
	var previous: Dictionary = current_node()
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
			route.append(id)
			node_completed = false
			return true
	return false


func complete_node() -> void:
	node_completed = true


func encounter_for(floor_number: int, type: String) -> Array:
	var pool: Array = db.encounters.get(str(floor_number), {}).get(type, [])
	if pool.is_empty():
		return []
	return pool[rng.randi_range(0, pool.size() - 1)].duplicate()
