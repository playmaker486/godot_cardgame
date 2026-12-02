extends SceneTree

const Database = preload("res://scripts/autoload/data_db.gd")
const RunState = preload("res://scripts/autoload/game_state.gd")
const Battle = preload("res://scripts/combat/combat_manager.gd")

const CARD_IDS := [
	"crayon_poke", "eraser_guard", "doodle_bonk", "tape_patch", "double_scribble",
	"paper_plane", "rainbow_splash", "chalk_boom", "spiral_dash", "meteor_crayon",
	"blanket_fort", "milk_tea", "quick_sketch", "glitter_dust", "sticker_cheer",
	"crayon_boost", "doodle_aura", "star_inspiration"
]
const COSTS := [1, 1, 2, 0, 1, 0, 2, 1, 1, 3, 2, 1, 1, 1, 1, 1, 1, 2]
const HP := {"enemy_slime": 30, "enemy_scissors": 34, "enemy_eraser": 42,
		"enemy_origami": 66, "enemy_boss": 105}

var db: Database
var state: RunState
var combat: Battle
var checks := 0
var failures := 0
var victories := 0
var defeats := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	db = root.get_node("DataDB")
	state = root.get_node("GameState")
	_assets()
	_map_and_run()
	for id: String in CARD_IDS:
		for plus: bool in [false, true]:
			_card(id, plus)
	_status_and_piles()
	_relics()
	_enemy_ai()
	_simulation()
	combat.free()
	# Allow the last WAV and the audio mixer to finish before tearing down the tree.
	await create_timer(1.0, true, false, true).timeout
	print("Milestone 1 smoke test: %s (%d checks, %d failures)" % [
			"PASS" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", label)


func eq(actual: Variant, expected: Variant, label: String) -> void:
	check(actual == expected, "%s (expected %s, got %s)" % [label, str(expected), str(actual)])


func _assets() -> void:
	eq(db.cards.size(), 18, "card count")
	eq(db.enemies.size(), 5, "enemy count")
	eq(db.relics.size(), 5, "relic count")
	for id: String in CARD_IDS:
		for plus: bool in [false, true]:
			var card := db.get_card(id, plus)
			eq(card.id, id, "card id")
			eq(card.art, "res://assets/art/cards/card_%s.png" % id, id)
			var tex := db.texture(card.art)
			check(tex != null and tex.get_width() == tex.get_height() and tex.get_width() > 0, id)
			check(tex == db.texture(db.get_card(id).art), id + " texture cache")
			eq(card.name.ends_with("+"), plus, id + " name")
			check(not card.effects.is_empty() and not card.short_desc.is_empty(), id)
	var sprites := HP.keys()
	sprites.append("hero_battle")
	for id: String in sprites:
		var path := "res://assets/art/sprites/%s.png" % id
		if id != "hero_battle":
			eq(db.enemies[id].art, path, id)
		var tex := db.texture(path)
		var img := Image.new()
		var decoded := img.load_png_from_buffer(FileAccess.get_file_as_bytes(path))
		check(tex != null and decoded == OK, id + " load")
		if decoded != OK or tex == null:
			continue
		eq(img.get_format(), Image.FORMAT_RGBA8, id + " RGBA")
		eq(Vector2i(tex.get_size()), img.get_size(), id + " dimensions")
		check(maxi(img.get_width(), img.get_height()) <= 512, id + " resize")
		var used := img.get_used_rect()
		eq(used.position, Vector2i(20, 20), id + " top/left padding")
		eq(img.get_size() - used.end, Vector2i(20, 20), id + " bottom/right padding")
		var rgba := img.get_data()
		var white := 0
		var feather := 0
		for i in range(0, rgba.size(), 4):
			if rgba[i + 3] == 255 and mini(rgba[i], mini(rgba[i + 1], rgba[i + 2])) > 240:
				white += 1
			if rgba[i + 3] > 0 and rgba[i + 3] < 255:
				feather += 1
		check(white > 100 and feather > 100, id + " opaque whites and soft contour")
	var sfx = root.get_node("SfxManager")
	for id in ["click", "card_draw", "card_play", "hit", "block", "heal", "buff", "turn_end", "victory", "defeat"]:
		var wav := AudioStreamWAV.load_from_file("res://assets/sfx/%s.wav" % id)
		check(wav != null and wav.format == AudioStreamWAV.FORMAT_16_BITS and wav.get_length() > 0.04, id)
		check(sfx.streams.has(id) and is_equal_approx(sfx.streams[id].get_length(), wav.get_length()), id + " loaded")
	sfx.play("click")
	sfx.play("hit")
	eq(sfx.get_children().filter(func(voice): return voice.playing).size(), 2, "overlapping sounds")
	for voice: AudioStreamPlayer in sfx.get_children():
		voice.stop()


func _map_and_run() -> void:
	var layout := [["battle", "battle"], ["battle", "treasure"], ["battle", "rest"],
			["battle", "elite"], ["rest", "treasure"], ["rest"], ["boss"]]
	var pools := {
		"1": {"battle": [["enemy_slime"], ["enemy_scissors"]]},
		"2": {"battle": [["enemy_eraser"], ["enemy_slime", "enemy_slime"]]},
		"3": {"battle": [["enemy_eraser"], ["enemy_slime", "enemy_slime"]]},
		"4": {"battle": [["enemy_scissors", "enemy_slime"]], "elite": [["enemy_origami"]]},
		"7": {"boss": [["enemy_boss"]]}
	}
	eq(db.encounters, pools, "GDD encounter pools")
	for map_seed in 12:
		state.new_run(map_seed)
		eq(state.floors.size(), 7, "map height")
		var original := state.floors.duplicate(true)
		var seen_edges := {}
		for i in layout.size():
			var floor_nodes: Array = state.floors[i]
			var types := floor_nodes.map(func(n): return n.type)
			types.sort()
			eq(types, layout[i], "floor %d types" % (i + 1))
			var valid := []
			if i < 6:
				valid = state.floors[i + 1].map(func(n): return n.id)
			for node in floor_nodes:
				check(i == 0 or seen_edges.has(node.id), "reachable " + node.id)
				eq(node.next.is_empty(), i == 6, "boss is sole terminal")
				for edge in node.next:
					check(edge in valid and node.next.count(edge) == 1, "valid edge " + edge)
					seen_edges[edge] = true
		eq(state.available_nodes().size(), 2, "two starting nodes")
		check(not state.enter_node("7-0"), "cannot skip to boss")
		for i in 7:
			var choices := state.available_nodes()
			check(not choices.is_empty(), "route continues")
			var selected: Dictionary = choices[map_seed % choices.size()]
			check(state.enter_node(selected.id), "enter " + selected.id)
			eq(state.current_node().floor, i + 1, "current floor")
			eq(state.available_nodes(), [], "unfinished node")
			var encounter := state.encounter_for(i + 1, selected.type)
			if selected.type in ["battle", "elite", "boss"]:
				check(encounter in pools[str(i + 1)][selected.type], "encounter selection")
			else:
				eq(encounter, [], "peaceful node")
			state.complete_node()
		eq(state.available_nodes(), [], "completed map")
		state.new_run(map_seed)
		eq(state.floors, original, "map replay")
	eq(state.hp, 65, "starting health")
	eq(state.relics, ["sticker_star"], "starter sticker")
	var deck_ids := state.deck.map(func(copy): return copy.id)
	eq([deck_ids.size(), deck_ids.count("crayon_poke"), deck_ids.count("eraser_guard"),
			deck_ids.count("doodle_bonk"), deck_ids.count("tape_patch")], [10, 4, 4, 1, 1], "starter deck")
	check(state.add_card("milk_tea") and state.upgrade_card(10), "add and upgrade")
	check(not state.upgrade_card(10) and not state.upgrade_card(-1), "one upgrade per copy")
	check(not state.add_card("absent") and not state.add_relic("absent"), "invalid rewards")
	for i in 4:
		check(state.grant_random_relic() != "", "new unique sticker")
	eq(state.grant_random_relic(), "", "no duplicate stickers")
	state.lose_hp(200)
	eq(state.hp, 0, "minimum HP")
	state.rest_heal()
	eq(state.hp, 20, "tea party 30% rounded")
	state.heal(100)
	eq(state.hp, 65, "maximum HP")


func _new_manager() -> void:
	if is_instance_valid(combat):
		combat.free()
	combat = Battle.new()
	root.add_child(combat)
	combat.won.connect(func(): victories += 1)
	combat.lost.connect(func(): defeats += 1)


func _fixture(ids: Array, card_id := "crayon_poke", plus := false) -> void:
	state.new_run(710)
	state.relics.clear()
	state.deck.clear()
	for i in 12:
		state.add_card(card_id, plus)
	_new_manager()
	check(combat.start_battle(state, ids), "start battle " + str(ids))


func _card(id: String, plus: bool) -> void:
	_fixture(["enemy_slime", "enemy_slime"], id, plus)
	state.lose_hp(20)
	var before := state.deck.duplicate(true)
	var cost: int = COSTS[CARD_IDS.find(id)]
	if plus and id == "star_inspiration":
		cost = 1
	var card := db.get_card(id, plus)
	eq(int(card.cost), cost, id + " cost")
	check(combat.play_card(0, 0), id + " play")
	var dmg := 0
	var splash := 0
	var block := 0
	var strength := 0
	var weak := 0
	var vuln := 0
	var draw := 0
	var heal := 0
	var gain := 0
	match id:
		"crayon_poke": dmg = 9 if plus else 6
		"eraser_guard": block = 8 if plus else 5
		"doodle_bonk":
			dmg = 10 if plus else 8
			vuln = 3 if plus else 2
		"tape_patch":
			block = 6 if plus else 4
			gain = 1
		"double_scribble": dmg = 12 if plus else 8
		"paper_plane":
			dmg = 6 if plus else 4
			draw = 1
		"rainbow_splash":
			dmg = 14 if plus else 10
			splash = dmg
		"chalk_boom": dmg = 9 if plus else 7
		"spiral_dash":
			dmg = 8 if plus else 5
			splash = dmg
			block = 6 if plus else 4
		"meteor_crayon":
			dmg = 28 if plus else 22
			weak = 3 if plus else 2
		"blanket_fort": block = 17 if plus else 13
		"milk_tea":
			heal = 9 if plus else 6
			draw = 2 if plus else 1
		"quick_sketch": draw = 4 if plus else 3
		"glitter_dust":
			weak = 3 if plus else 2
			block = 9 if plus else 6
		"sticker_cheer":
			strength = 2 if plus else 1
			block = 7 if plus else 5
			draw = 1
		"crayon_boost": strength = 3 if plus else 2
	var label: String = card.name
	eq([combat.enemies[0].hp, combat.enemies[1].hp], [30 - dmg, 30 - splash], label + " damage")
	eq([combat.player.block, combat.player.strength], [block, strength], label + " player")
	eq([combat.enemies[0].weak, combat.enemies[0].vulnerable], [weak, vuln], label + " status")
	eq(combat.enemies[1].weak, weak if id == "glitter_dust" else 0, label + " area status")
	eq([combat.hand.size(), state.hp, combat.energy], [4 + draw, 45 + heal, 3 - cost + gain], label)
	var exhaust := id in ["milk_tea", "tape_patch"]
	var power := id in ["crayon_boost", "doodle_aura", "star_inspiration"]
	eq([combat.exhaust_pile.size(), combat.played_powers.size(), combat.discard_pile.size()],
			[int(exhaust), int(power), int(not (power or exhaust))], label + " piles")
	eq(state.deck, before, label + " permanent deck")
	if id == "chalk_boom":
		combat.enemies[1].vulnerable = 1
		check(combat.play_card(0, 1), "chalk conditional")
		eq(combat.enemies[1].hp, 6 if plus else 12, label + " conditional bonus")
	if id in ["blanket_fort", "star_inspiration", "doodle_aura"]:
		var hp_before := state.hp
		combat.end_turn()
		eq(combat.hand.size(), 6 if id == "blanket_fort" else 5, label + " next hand")
		var next_energy := 4 if id == "star_inspiration" else 3
		eq(combat.energy, next_energy, label + " next energy")
		var aura := 0
		if id == "doodle_aura":
			aura = 6 if plus else 4
		eq(state.hp, hp_before - maxi(0, 14 - block - aura), label + " enemy phase block")
		eq(combat.player.block, 0, label + " block reset")
		combat.end_turn()
		eq([combat.hand.size(), combat.energy], [5, next_energy], label + " following turn")


func _status_and_piles() -> void:
	eq(Battle.attack_damage(5, 2, 0, 0), 7, "strength")
	eq(Battle.attack_damage(7, 0, 0, 3), 10, "vulnerable floors once")
	eq(Battle.attack_damage(7, 0, 3, 0), 5, "weak floors once")
	eq(Battle.attack_damage(5, 2, 2, 2), 7, "strength then weak then vulnerable")
	_fixture(["enemy_slime", "enemy_slime"], "double_scribble")
	combat.player.strength = 3
	combat.player.weak = 2
	combat.enemies[1].vulnerable = 2
	combat.enemies[1].block = 9
	check(combat.play_card(0, 1), "multi-hit with modifiers")
	eq([combat.enemies[1].hp, combat.enemies[1].block], [25, 0], "two modified hits against block")
	combat.enemies[0].hp = 0
	var hand_before := combat.hand.duplicate(true)
	check(not combat.play_card(0, 0) and not combat.play_card(0, -1), "invalid or dead target")
	check(not combat.play_card(-1, 1) and not combat.play_card(5, 1), "invalid hand slot")
	combat.energy = 0
	check(not combat.play_card(0, 1), "insufficient energy")
	eq(combat.hand, hand_before, "failed plays leave hand intact")
	combat.enemies[1].weak = 2
	combat.player.vulnerable = 2
	combat.player.block = 2
	combat.end_turn()
	eq(state.hp, 60, "one living enemy; weak and vulnerable damage minus block")
	eq([combat.player.weak, combat.player.vulnerable, combat.enemies[1].vulnerable,
			combat.enemies[1].weak], [1, 1, 1, 1], "status duration on owner turn end")
	eq([combat.player.strength, combat.player.block, combat.energy], [3, 0, 3], "turn reset")
	eq([combat.hand.size(), combat.draw_pile.size(), combat.discard_pile.size()], [5, 2, 5], "discard hand")
	combat.draw_cards(20)
	eq([combat.hand.size(), combat.draw_pile.size(), combat.discard_pile.size()], [10, 2, 0], "reshuffle and hand cap")
	_fixture(["enemy_eraser"], "tape_patch")
	for i in 5:
		combat.play_card(0)
	combat.end_turn()
	for i in 5:
		combat.play_card(0)
	combat.end_turn()
	eq([combat.hand.size(), combat.exhaust_pile.size(), combat.draw_pile.size()], [2, 10, 0], "exhausted cards cannot recycle")
	_fixture(["enemy_eraser"], "paper_plane")
	state.deck.clear()
	state.add_card("paper_plane")
	_new_manager()
	combat.start_battle(state, ["enemy_eraser"])
	combat.play_card(0, 0)
	eq([combat.hand.size(), combat.discard_pile.size()], [0, 1], "resolving card cannot draw itself")
	combat.end_turn()
	eq(combat.hand.size(), 1, "one-card reshuffle")


func _relics() -> void:
	state.new_run(18)
	for id in ["sticker_crayon_box", "sticker_eraser_crumb", "sticker_strawberry", "sticker_clover"]:
		check(state.add_relic(id), id)
	state.deck.clear()
	for i in 12:
		state.add_card("paper_plane")
	_new_manager()
	check(combat.start_battle(state, ["enemy_boss"]), "five stickers")
	eq([combat.hand.size(), combat.player.strength, combat.player.block], [6, 1, 6], "opening stickers")
	state.lose_hp(20)
	for i in 3:
		combat.play_card(0, 0)
	eq(combat.player.block, 6, "clover before fourth card")
	combat.end_turn()
	eq([combat.hand.size(), combat.player.strength, combat.player.block], [5, 1, 0], "opening does not repeat")
	combat.play_card(0, 0)
	eq(combat.player.block, 3, "fourth card across turns")
	for i in 4:
		combat.play_card(0, 0)
	eq(combat.player.block, 6, "eighth card")
	combat.enemies[0].hp = 1
	var wins_before := victories
	combat.play_card(0, 0)
	eq([victories, state.hp], [wins_before + 1, 51], "strawberry and win signal")
	check(not combat.play_card(0, 0) and not combat.end_turn(), "victory final")
	eq([victories, state.hp], [wins_before + 1, 51], "one victory heal")
	check(combat.start_battle(state, ["enemy_slime"]), "reuse combat manager")
	eq([combat.cards_played, combat.player.block, combat.energy, combat.turn], [0, 6, 3, 1], "new battle resets")


func _enemy_ai() -> void:
	# Each row records cumulative player HP, enemy block/strength and player weak/vulnerable.
	var turns := {
		"enemy_slime": [[58,0,0,0,0], [58,6,1,0,0], [48,0,1,0,0], [40,0,1,0,0]],
		"enemy_scissors": [[55,0,0,0,0], [50,0,0,2,0], [39,0,0,1,0], [29,0,0,0,0]],
		"enemy_eraser": [[65,8,0,0,0], [53,0,0,0,0], [45,5,0,0,0], [45,8,0,0,0]],
		"enemy_origami": [[65,8,0,0,2], [45,0,0,0,1], [45,10,2,0,0], [27,0,2,0,0], [27,8,2,0,2]],
		"enemy_boss": [[65,12,0,2,0], [51,0,0,1,0], [33,0,0,0,0], [33,15,2,0,0], [33,12,2,2,0]]
	}
	for id: String in turns:
		_fixture([id])
		var enemy := combat.enemies[0]
		eq(enemy.hp, HP[id], id + " GDD HP")
		var cycle_size: int = turns[id].size() - 1
		for i in turns[id].size():
			eq(enemy.intent_index, i % cycle_size, id + " intent cursor")
			check(not combat.intent_for(0).is_empty(), id + " visible intent")
			check(combat.end_turn(), id + " action")
			eq([state.hp, enemy.block, enemy.strength, combat.player.weak, combat.player.vulnerable],
					turns[id][i], "%s action %d" % [id, i + 1])
	_fixture(["enemy_scissors", "enemy_slime"])
	state.lose_hp(62)
	var losses_before := defeats
	var wins_before := victories
	combat.end_turn()
	eq([combat.phase, state.hp, defeats, victories], [Battle.Phase.LOST, 0, losses_before + 1, wins_before], "lethal hit")
	eq(combat.enemies[1].intent_index, 0, "later enemy cannot act after death")
	check(not combat.end_turn() and not combat.play_card(0, 0), "loss final")
	eq(defeats, losses_before + 1, "single loss signal")


func _fight(ids: Array) -> void:
	_new_manager()
	check(combat.start_battle(state, ids), "simulated encounter " + str(ids))
	var before := victories
	var order := ["tape_patch", "paper_plane", "meteor_crayon", "doodle_bonk", "crayon_poke", "eraser_guard"]
	for round_index in 50:
		for id in order:
			for index in range(combat.hand.size() - 1, -1, -1):
				if combat.hand[index].id != id:
					continue
				var target := 0
				while target < combat.enemies.size() and combat.enemies[target].hp == 0:
					target += 1
				combat.play_card(index, target)
				if combat.phase == Battle.Phase.WON:
					break
			if combat.phase == Battle.Phase.WON:
				break
		if combat.phase != Battle.Phase.PLAYER:
			break
		combat.end_turn()
		if combat.phase == Battle.Phase.LOST:
			break
	eq([combat.phase, victories], [Battle.Phase.WON, before + 1], "simulated win " + str(ids))


func _simulation() -> void:
	state.new_run(42)
	var starter := state.deck.duplicate(true)
	_fight(["enemy_slime"])
	eq(state.deck, starter, "starter-deck win retains deck")
	state.new_run(42)
	# Walk a legal route with card rewards, a sticker chest, rest, and a boss fight.
	for preferred in ["battle", "treasure", "rest", "battle", "rest", "rest", "boss"]:
		var choices := state.available_nodes()
		check(not choices.is_empty(), "run reaches next floor")
		if choices.is_empty():
			return
		var node: Dictionary = choices[0]
		for candidate in choices:
			if candidate.type == preferred:
				node = candidate
				break
		check(state.enter_node(node.id), "enter simulated node")
		match node.type:
			"battle", "elite", "boss":
				_fight(state.encounter_for(node.floor, node.type))
				if combat.phase != Battle.Phase.WON:
					return
				if node.type != "boss":
					state.add_card("meteor_crayon")
				if node.type == "elite":
					state.grant_random_relic()
			"treasure": state.grant_random_relic()
			"rest":
				if state.hp < 50:
					state.rest_heal()
				else:
					state.upgrade_card(state.deck.size() - 1)
		state.complete_node()
	eq(state.route.size(), 7, "boss clear")
	check(state.hp > 0 and state.available_nodes().is_empty(), "surviving completed run")
