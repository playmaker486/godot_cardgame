extends SceneTree

const Database = preload("res://scripts/autoload/data_db.gd")
const RunState = preload("res://scripts/autoload/game_state.gd")
const Battle = preload("res://scripts/combat/combat_manager.gd")

const HEROES := {
	"crayon_knight": [80, "berry_bandaid", {"ck_strike": 5, "ck_defend": 4, "ck_bash": 1}],
	"origami_ninja": [70, "pinwheel_charm", {"on_strike": 5, "on_defend": 5, "on_neutralize": 1, "on_survivor": 1}],
	"block_bot": [75, "doodle_battery", {"bb_strike": 4, "bb_defend": 4, "bb_zap": 1, "bb_dualcast": 1}],
	"star_sovereign": [75, "crown_sticker", {"ss_strike": 4, "ss_defend": 4, "ss_star_tap": 1, "ss_forge_start": 1}],
	"ghost_puppeteer": [66, "puppet_ribbon", {"gp_strike": 4, "gp_defend": 4, "gp_poke_hand": 1, "gp_hex_mark": 1}],
}
const UNPLAYABLE := ["status_burn", "status_dazed", "status_glue", "status_splinter",
	"curse_scrawl", "curse_crumple", "curse_leak", "curse_doubt", "curse_tear"]

# Godot can continue the caller after a GDScript runtime error. Make it fail the suite.
class ErrorMonitor extends Logger:
	var errors: Array[String] = []
	var mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != Logger.ERROR_TYPE_WARNING:
			mutex.lock()
			errors.append("%s:%d %s: %s %s" % [file, line, function, code, rationale])
			mutex.unlock()

var monitor := ErrorMonitor.new()
var db: Database
var state: RunState
var combat: Battle
var checks := 0
var failures := 0
var context := ""


func _initialize() -> void:
	OS.add_logger(monitor)
	_run.call_deferred()


func _run() -> void:
	db = root.get_node("DataDB")
	state = root.get_node("GameState")
	_assets()
	_classes()
	_cards()
	_combat_boundaries()
	_knight()
	_ninja()
	_bot()
	_sovereign()
	_puppeteer()
	_enchantments()
	_potions()
	_relics()
	_ancients()
	_enemies()
	_events()
	_maps()
	_ascension()
	_save_roundtrip()
	if is_instance_valid(combat):
		combat.free()
	OS.remove_logger(monitor)
	context = "Godot"
	eq(monitor.errors, [], "runtime errors")
	print("Doodle Spire 2 smoke test: %s (%d checks, %d failures)" % [
		"PASS" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL [%s] %s" % [context, label])
	return ok


func eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		check(true, label)
	else:
		check(false, "%s (expected %s, got %s)" % [label, str(expected), str(actual)])


func ids(copies: Array) -> Array:
	return copies.map(func(c): return c.id)


func _assets() -> void:
	var cards := {}
	var sprites := {}
	for c: Dictionary in db.cards.values():
		cards[c.art] = true
	for hero: Dictionary in db.classes.values():
		sprites[hero.sprite] = true
	for enemy: Dictionary in db.enemies.values():
		sprites[enemy.art] = true
	for name in ["npc_shopkeeper", "npc_ancient", "osty_sprite"]:
		sprites[Database.SPRITE_DIR + name + ".png"] = true
	for dir: String in [Database.CARD_DIR, Database.SPRITE_DIR]:
		context = dir
		var is_sprite := dir == Database.SPRITE_DIR
		var referenced := sprites if is_sprite else cards
		var disk := []
		for name in DirAccess.get_files_at(dir):
			if name.get_extension() == "png":
				disk.append(dir + name)
		eq(disk.size(), 29 if is_sprite else 42, "PNG count")
		var expected := referenced.keys()
		expected.sort()
		disk.sort()
		eq(disk, expected, "catalog and asset directory agree")
		for path: String in disk:
			context = path
			var img := Image.new()
			if not check(img.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK, "decode source PNG"):
				continue
			var tex := db.texture(path)
			check(tex != null and Vector2i(tex.get_size()) == img.get_size(), "game texture dimensions")
			if is_sprite:
				check(img.get_used_rect().has_area(), "visible sprite pixels")
				for x: int in [0, img.get_width() - 1]:
					for y: int in [0, img.get_height() - 1]:
						eq(img.get_pixel(x, y).a, 0.0, "transparent corner (%d,%d)" % [x, y])
			else:
				eq(img.get_width(), img.get_height(), "square illustration")
	context = "audio"
	var sfx = root.get_node("SfxManager")
	for id: String in sfx.NAMES:
		var wav := AudioStreamWAV.load_from_file("res://assets/sfx/%s.wav" % id)
		check(wav != null and wav.format == AudioStreamWAV.FORMAT_16_BITS and wav.get_length() > 0.04, id)
		check(sfx.streams.has(id) and is_equal_approx(sfx.streams[id].get_length(), wav.get_length()), id + " loaded")


func _start(enemy_ids := ["enemy_slime"]) -> bool:
	if is_instance_valid(combat):
		combat.free()
	combat = Battle.new()
	root.add_child(combat)
	return check(combat.start_battle(state, enemy_ids), "start battle " + str(enemy_ids))


func _reset(hero := "crayon_knight") -> void:
	state.new_run(710, hero, 0, "overgrowth")
	state.relics.clear()
	state.deck.clear()


func _fixture(hero: String, deck: Array, enemies := ["enemy_slime"]) -> void:
	_reset(hero)
	for id: String in deck:
		check(state.add_card(id), "add " + id)
	_start(enemies)


func _play(id: String, target := 0) -> bool:
	var slot := ids(combat.hand).find(id)
	return check(combat.play_card(slot, target), "play " + id)


func _classes() -> void:
	context = "classes"
	eq(db.classes.size(), HEROES.size(), "class count")
	for id: String in HEROES:
		context = id
		state.new_run(42, id)
		var expected: Array = HEROES[id]
		eq([state.class_id, state.hp, state.max_hp, state.relics], [id, expected[0], expected[0], [expected[1]]], "initial run")
		var counts := {}
		for copy in state.deck:
			counts[copy.id] = counts.get(copy.id, 0) + 1
			check(not copy.upgraded and copy.enchantment == "" and db.cards[copy.id].class_id == id, "starter " + copy.id)
		eq(counts, expected[2], "exact starter deck")
		eq(db.cards_for_class(id).size(), 36, "class catalog size")
		_start()
		eq([combat.energy, combat.hand.size(), combat.orb_slots, combat.stars, combat.osty.hp, combat.forged_power],
			[3, 7 if id == "origami_ninja" else 5, 3 if id == "block_bot" else 0,
			int(id == "star_sovereign"), 8 if id == "ghost_puppeteer" else 0, 0], "opening resources")
		eq([db.classes[id].uses_stars, db.classes[id].uses_osty], [id == "star_sovereign", id == "ghost_puppeteer"], "resource flags")
		eq(combat.orbs.map(func(o): return o.type), ["lightning"] if id == "block_bot" else [], "opening orbs")


func _cards() -> void:
	context = "cards"
	eq(db.cards.size(), 208, "catalog size")
	var played := 0
	var triggered := 0
	for id: String in db.cards:
		for plus: bool in [false, true]:
			var base: Dictionary = db.cards[id]
			var card := db.get_card(id, plus)
			context = id + ("+" if plus else "")
			eq(card.name, str(base.name) + ("+" if plus else ""), "variant")
			for field in ["effects", "keywords", "cost", "star_cost", "short_desc"]:
				eq(card[field], base[("upgraded_" if plus else "") + field], field)
			check(FileAccess.file_exists(card.art) and db.texture(card.art) != null, "on-disk texture")
			check(not card.effects.is_empty(), "authored effects")
			for e: Dictionary in card.effects:
				check(db.effect_ops.has(e.op), "registered op " + e.op)
			_reset(base.class_id if base.class_id in HEROES else "crayon_knight")
			check(state.add_card(id, plus), "add variant to deck")
			state.add_card("ck_defend")
			state.add_card("ck_strike")
			var deck_before := state.deck.duplicate(true)
			# Both targets survive X-cost/area attacks. The puppeteer needs a living Osty.
			if base.class_id == "ghost_puppeteer":
				state.add_relic("puppet_ribbon")
			_start(["enemy_ink_crab"] if id in UNPLAYABLE else ["enemy_boss_gallery", "enemy_boss_gallery"])
			var slot := combat.hand.find_custom(func(copy): return copy.id == id and copy.upgraded == plus)
			if not check(slot >= 0, "variant drawn"):
				continue
			if id in UNPLAYABLE:
				eq(combat.play_card(slot, 0), false, "unplayable")
				var effect: Dictionary = card.effects[0]
				if card.effect_trigger == "turn_end_in_hand":
					check(combat.end_turn(), "in-hand trigger")
				else:
					eq(card.effect_trigger, "on_draw", "automatic trigger")
				if effect.op == "lose_hp":
					eq(state.hp, state.max_hp - int(effect.amount), "automatic HP loss")
				else:
					eq(combat.player[effect.op], int(effect.amount), "automatic status")
				triggered += 1
				continue
			combat.energy = 5
			combat.stars = 10
			var copy := combat.hand[slot]
			var target := 1 if card.target == "enemy" else Battle.HERO
			if check(combat.play_card(slot, target), "resolve playable variant"):
				played += 1
			eq(combat.cards_played, 1, "one play resolved")
			var pile := combat.discard_pile
			if "exhaust" in card.keywords:
				pile = combat.exhaust_pile
			elif card.type == "power":
				pile = combat.played_powers
			check(copy in pile, "resolved copy in correct pile")
			eq(state.deck, deck_before, "permanent deck preserved")
	context = "card coverage"
	eq([played, triggered], [398, 18], "executed variants and triggered curses/statuses")
	print("Cards: %d played, %d automatic variants" % [played, triggered])


func _combat_boundaries() -> void:
	context = "battle boundaries"
	_reset()
	for i in 12:
		state.add_card("ck_strike")
	_start(["enemy_slime", "enemy_ink_crab"])
	var before := combat.hand.duplicate(true)
	check(not combat.play_card(-1, 0) and not combat.play_card(5, 0), "invalid hand slot")
	check(not combat.play_card(0, -1) and not combat.play_card(0, 2), "invalid target")
	combat.energy = 0
	check(not combat.play_card(0, 0), "unaffordable play")
	eq(combat.hand, before, "failed plays preserve hand")
	combat.end_turn()
	eq([combat.hand.size(), combat.draw_pile.size(), combat.discard_pile.size()], [5, 2, 5], "end-turn discard")
	combat.draw_cards(20)
	eq([combat.hand.size(), combat.draw_pile.size(), combat.discard_pile.size()], [10, 2, 0], "reshuffle and hand limit")
	var outcomes := []
	combat.lost.connect(func(): outcomes.append("loss"))
	combat.won.connect(func(): outcomes.append("win"))
	state.hp = 1
	combat.enemies[0].intent_index = 0
	combat.end_turn()
	eq([combat.phase, state.hp, combat.enemies[1].intent_index], [Battle.Phase.LOST, 0, 1], "death interrupts enemy phase")
	check(not combat.end_turn() and not combat.play_card(0, 0), "loss final")
	state.new_run(42)
	check(combat.start_battle(state, ["enemy_slime"]), "reuse finished manager")
	eq([combat.turn, combat.cards_played, combat.energy, combat.hand.size()], [1, 0, 3, 5], "battle state reset")
	var starter := state.deck.duplicate(true)
	for turn in 10:
		for id: String in ["ck_bash", "ck_strike", "ck_strike", "ck_strike", "ck_defend"]:
			var slot := ids(combat.hand).find(id)
			if combat.can_play(slot, 0):
				combat.play_card(slot, 0)
		if combat.phase != Battle.Phase.PLAYER:
			break
		combat.end_turn()
	eq([combat.phase, outcomes, state.deck], [Battle.Phase.WON, ["loss", "win"], starter], "starter deck wins, one terminal signal per battle")
	check(not combat.end_turn() and not combat.play_card(0, 0), "victory final")


func _knight() -> void:
	context = "knight"
	_fixture("crayon_knight", ["ck_muscle", "ck_bash", "ck_splinter", "ck_defend", "ck_bunker"])
	combat.energy = 8
	_play("ck_defend")
	_play("ck_muscle")
	eq([combat.player.strength, ids(combat.exhaust_pile)], [2, ["ck_muscle"]], "strength and exhaust")
	_play("ck_bash")
	eq([combat.enemies[0].hp, combat.enemies[0].vulnerable], [20, 2], "bash deals damage before vulnerable")
	_play("ck_splinter")
	eq([state.hp, combat.player.block, combat.enemies[0].hp], [78, 5, 7], "self damage bypasses block, attack scales")
	_play("ck_bunker")
	combat.end_turn()
	eq(combat.player.block, 0, "enemy consumed five block")
	_play("ck_defend")
	combat.end_turn()
	eq(combat.player.block, 5, "barricade carries unspent block")
	check("ck_muscle" not in ids(combat.hand), "exhaust survives reshuffle")


func _ninja() -> void:
	context = "ninja"
	_fixture("origami_ninja", ["on_vial", "on_darts"])
	_play("on_vial")
	_play("on_darts")
	eq(ids(combat.hand), ["token_shiv", "token_shiv", "token_shiv"], "three generated shivs")
	_play("token_shiv")
	eq([combat.enemies[0].hp, combat.energy, ids(combat.exhaust_pile)], [26, 1, ["token_shiv"]], "free exhausting shiv")
	combat.end_turn()
	eq([combat.enemies[0].hp, combat.enemies[0].poison], [21, 4], "first poison tick")
	combat.end_turn()
	eq([combat.enemies[0].hp, combat.enemies[0].poison], [17, 3], "second poison tick")
	_fixture("origami_ninja", ["on_survivor", "on_counter"])
	combat.energy = 1
	_play("on_survivor")
	eq([combat.energy, combat.cards_played, combat.player.block, combat.enemies[0].hp],
		[0, 2, 12, 18], "discard auto-plays an unaffordable Sly card for free")
	eq(ids(combat.discard_pile), ["on_counter", "on_survivor"], "nested play resolution order")


func _bot() -> void:
	context = "bot"
	_fixture("block_bot", ["bb_focus", "bb_spectrum", "bb_cell", "bb_eject", "bb_afterglow"])
	_play("bb_focus")
	_play("bb_spectrum")
	eq(combat.orbs.map(func(o): return o.type), ["lightning", "frost", "dark"], "filled slots")
	combat.end_turn()
	eq([combat.enemies[0].hp, state.hp, combat.orbs[2].charge], [25, 72, 14], "focused lightning, frost and dark passives")
	_play("bb_cell")
	eq([combat.enemies[0].hp, combat.orbs.map(func(o): return o.type)], [15, ["frost", "dark", "plasma"]], "full slots evoke oldest orb")
	_play("bb_afterglow")
	eq([combat.player.block, combat.orbs.size()], [7, 3], "focused frost evoke and keep")
	combat.end_turn()
	eq(combat.energy, 4, "plasma turn energy ignores focus")
	_play("bb_eject")
	eq([combat.player.block, combat.enemies[0].hp], [7, 0], "evoke frost then charged dark through enemy block")
	_fixture("block_bot", ["bb_cell", "bb_eject", "bb_claw", "bb_claw"])
	_play("bb_cell")
	_play("bb_eject")
	eq([combat.energy, combat.orbs.size()], [2, 0], "plasma evoke")
	_play("bb_claw")
	eq(combat.enemies[0].hp, 27, "first claw")
	_play("bb_claw")
	eq(combat.enemies[0].hp, 22, "second claw inherits scaling")


func _sovereign() -> void:
	context = "sovereign"
	_fixture("star_sovereign", ["ss_star_tap", "ss_ray", "ss_forge_start", "ss_chisel"])
	check(not combat.can_play(ids(combat.hand).find("ss_ray"), 0), "cannot pay star cost")
	_play("ss_star_tap")
	_play("ss_forge_start")
	eq(ids(combat.hand).count("token_royal_brush"), 1, "first forge spawns brush")
	_play("token_royal_brush")
	eq(combat.enemies[0].hp, 25, "first forged damage")
	combat.end_turn()
	eq(combat.stars, 2, "unspent stars persist")
	_play("ss_ray")
	eq(combat.stars, 1, "star cost paid")
	_play("ss_chisel")
	eq([combat.forged_power, ids(combat.hand).count("token_royal_brush")], [8, 1], "second forge upgrades existing brush")
	_play("token_royal_brush")
	eq(combat.enemies[0].hp, 3, "redrawn brush deals cumulative forge damage")


func _puppeteer() -> void:
	context = "puppeteer"
	_fixture("ghost_puppeteer", ["gp_stitch", "gp_poke_hand", "gp_bell", "gp_hex_mark"])
	_play("gp_poke_hand")
	eq(combat.enemies[0].hp, 30, "Osty attack requires a living summon")
	_play("gp_stitch")
	eq(combat.osty, {"hp": 6, "max_hp": 6}, "summon")
	combat.end_turn()
	eq([combat.osty.hp, state.hp], [0, 65], "Osty intercepts six of seven damage")
	_play("gp_stitch")
	eq(combat.osty, {"hp": 6, "max_hp": 6}, "revival resets summon HP")
	_play("gp_poke_hand")
	eq(combat.enemies[0].hp, 21, "living Osty attacks")
	_play("gp_bell")
	var before := combat.hand.size()
	_play("token_soul")
	eq([combat.hand.size(), ids(combat.exhaust_pile), combat.energy], [before + 1, ["token_soul"], 0], "free soul draws two and exhausts")
	_fixture("ghost_puppeteer", ["gp_hex_mark"])
	combat.enemies[0].hp = 8
	_play("gp_hex_mark")
	combat.end_turn()
	eq([combat.phase, combat.enemies[0].hp], [Battle.Phase.PLAYER, 8], "doom below HP spares target")
	combat.enemies[0].hp = 7
	combat.enemies[0].intent_index = 0
	var hp := state.hp
	combat.end_turn()
	eq([combat.phase, combat.enemies[0].hp, state.hp], [Battle.Phase.WON, 0, hp - 7], "doom executes at enemy turn end")


func _enchantments() -> void:
	context = "enchantments"
	eq(db.enchantments.size(), 10, "catalog size")
	for stamp: String in db.enchantments:
		for hero: String in (["star_sovereign", "crayon_knight"] if stamp == "starlit" else ["crayon_knight"]):
			context = stamp + "/" + hero
			_reset(hero)
			var id := "ck_defend" if stamp == "nimble" else "ck_strike"
			if stamp in ["slayer", "glam"]:
				id = "ck_crosshatch"
			state.add_card(id)
			check(stamp in state.eligible_stamps(0) and state.enchant_card(0, stamp), "apply to eligible copy")
			check(state.eligible_stamps(0).is_empty(), "stamped card excluded from choices")
			if stamp in ["swift", "loyal", "steady"]:
				for i in 10:
					state.add_card("ck_defend")
			_start(["enemy_slime"])
			if stamp == "loyal":
				check(id in ids(combat.hand), "innate opening draw")
			# Bring the marked copy to hand through normal draws if it was shuffled below the opening.
			for attempt in 4:
				if id in ids(combat.hand) or not combat.end_turn():
					break
			var slot := ids(combat.hand).find(id)
			if not check(slot >= 0, "stamped card in hand"):
				continue
			var copy := combat.hand[slot]
			if stamp == "steady":
				var kept := []
				combat.card_drawn.connect(func(drawn): kept.append(drawn.instance_id))
				combat.end_turn()
				check(copy in combat.hand and copy.instance_id not in kept, "retained without being drawn again")
				continue
			var size_before := combat.hand.size()
			var energy_before := combat.energy
			var hp_before: int = combat.enemies[0].hp
			_play(id)
			match stamp:
				"sharp": eq(combat.enemies[0].hp, hp_before - 9, "static damage")
				"nimble": eq(combat.player.block, 8, "static block")
				"slayer": eq(combat.enemies[0].vulnerable, 2, "vulnerable on both hits")
				"glam": eq(combat.enemies[0].weak, 2, "weak on both hits")
				"starlit": eq([combat.stars, combat.player.block], [1, 0] if hero == "star_sovereign" else [0, 2], "on-play class effect")
				"swift": eq(combat.hand.size(), size_before, "first play replaces card")
				"efficient": eq(combat.energy, energy_before, "first play free")
				"replay": eq(combat.enemies[0].hp, hp_before - 12, "first play twice")
				"loyal": check("innate" in combat.card_data(copy).keywords, "innate applied")
				_: check(false, "missing stamp behavior")
			if stamp in ["swift", "efficient", "replay"]:
				for attempt in 4:
					if copy in combat.hand or not check(combat.end_turn(), "cycle marked copy"):
						break
				var draws := []
				combat.card_drawn.connect(func(drawn): draws.append(drawn))
				var cost := combat.energy
				var durability: int = combat.enemies[0].hp + combat.enemies[0].block
				_play(id)
				eq(combat.energy, cost - 1, "second play normal cost")
				eq(draws.size(), 0, "second play no extra draw")
				eq(combat.enemies[0].hp + combat.enemies[0].block, durability - 6, "second play hits once")
	check(not db.can_enchant("ck_defend", "sharp") and not db.can_enchant("ck_strike", "nimble"), "ineligible card types")


func _potions() -> void:
	context = "potions"
	eq(db.potions.size(), 20, "catalog size")
	for id: String in db.potions:
		context = id
		_reset()
		for i in 12:
			state.add_card("ck_strike")
		_start(["enemy_slime", "enemy_ink_crab"])
		state.lose_hp(20)
		check(state.add_potion(id), "add potion")
		var used := []
		combat.potion_used.connect(func(slot, item): used.append([slot, item]))
		var old := combat.hand.duplicate(true)
		if id == "strawberry_fairy":
			check(not combat.use_potion(0), "manual use rejected")
			state.hp = 1
			combat.end_turn()
			eq([state.hp, combat.phase], [24, Battle.Phase.PLAYER], "revive to 30% on lethal damage")
		else:
			if db.potions[id].target == "enemy":
				check(not combat.use_potion(0, -1) and state.potions == [id], "invalid target preserves potion")
			if id == "redraw_potion":
				check(not combat.use_potion(0, -1, [1, 1]), "reject duplicate selection")
			check(combat.use_potion(0, 1, [1, 3] if id == "redraw_potion" else null), "drink potion")
		eq([state.potions, used], [[], [[0, id]]], "consumed exactly once")
		match id:
			"flame_paint": eq([combat.enemies[0].hp, combat.enemies[1].hp], [30, 9], "selected enemy damage")
			"shield_ink": eq(combat.player.block, 12, "block")
			"muscle_crayon": eq(combat.player.strength, 2, "strength")
			"light_origami": eq(combat.player.dexterity, 2, "dexterity")
			"focus_wash": eq(combat.player.focus, 2, "focus")
			"starlight_bottle": eq(combat.stars, 3, "stars")
			"puppet_glue": eq(combat.osty.hp, 12, "summon")
			"doom_ink": eq(combat.enemies[1].doom, 16, "doom")
			"poison_paint": eq(combat.enemies[1].poison, 6, "poison")
			"bubble_soda": eq(combat.energy, 5, "energy")
			"inspiration_tea": eq(combat.hand.size(), 8, "draw")
			"milk_bottle": eq(state.hp, 72, "heal")
			"colorless_box":
				var copy := combat.hand.back() as Dictionary
				eq([combat.hand.size(), db.cards[copy.id].class_id, combat.card_cost(copy)], [6, "colorless", 0], "free colorless card")
			"sublime_brush": check(combat.hand.all(func(c): return c.upgraded) and not state.deck.any(func(c): return c.upgraded), "combat-only upgrades")
			"thorn_watercolor": eq(combat.player.thorns, 4, "thorns")
			"coin_paint": eq(state.gold, 134, "gold")
			"redraw_potion": eq([combat.hand.size(), combat.discard_pile], [5, [old[1], old[3]]], "redraw selected copies")
			"copy_inkpad":
				_play("ck_strike")
				_play("ck_strike")
				eq(combat.enemies[0].hp, 12, "only next card repeated")
			"hazy_spray":
				for enemy in combat.enemies:
					eq([enemy.weak, enemy.vulnerable], [3, 3], "area debuffs")
			"strawberry_fairy":
				state.hp = 1
				combat.end_turn()
				eq(combat.phase, Battle.Phase.LOST, "no second revive")
			_: check(false, "missing potion behavior")


func _relics() -> void:
	context = "relics"
	eq(db.relics.size(), 45, "catalog size")
	for id: String in db.relics:
		context = id
		var relic: Dictionary = db.relics[id]
		var owner: String = relic.get("class_id", "")
		_reset(owner if owner != "" else "crayon_knight")
		var card: String = {"prism_ruler": "ck_temper", "origami_crane": "ck_defend",
			"ghost_bell": "gp_stitch", "venom_nib": "on_vial"}.get(id, "ck_strike")
		for i in 14:
			state.add_card(card)
		state.hp -= 20
		check(id in state.relic_pool(relic.tier), "eligible relic pool")
		check(state.add_relic(id, 0), "acquire")
		check(not state.add_relic(id, 0) and id not in state.relic_pool(relic.tier), "unique pickup")
		_start()
		match id:
			"berry_bandaid", "strawberry_candy":
				combat.enemies[0].hp = 1
				_play(card)
				eq([combat.phase, state.hp], [Battle.Phase.WON, 66], "victory heal")
			"pinwheel_charm": eq(combat.hand.size(), 7, "opening draw")
			"doodle_battery": eq(combat.orbs, [{"type": "lightning", "charge": 0}], "opening lightning")
			"crown_sticker": eq(combat.stars, 1, "opening star")
			"puppet_ribbon": eq(combat.osty.hp, 8, "opening Osty")
			"sticker_star": eq(combat.hand.size(), 6, "opening draw")
			"crayon_mini_box": eq(combat.player.strength, 1, "opening strength")
			"eraser_charm": eq(combat.player.block, 6, "opening block")
			"shiny_coin": eq(state.gold_reward(100), 115, "gold multiplier")
			"washi_roll": eq(combat.player.dexterity, 1, "opening dexterity")
			"paper_clip": eq(combat.enemies[0].vulnerable, 1, "opening vulnerability")
			"ink_dropper": eq(combat.player.artifact, 1, "opening artifact")
			"sketch_pad":
				state.hp = 1
				state.rest_heal()
				eq(state.hp, 35, "rest bonus")
			"mini_bell":
				# Use a deterministic roll between the base (40%) and boosted (55%) thresholds.
				var probe := RandomNumberGenerator.new()
				var roll := 0.0
				for i in 100:
					probe.seed = i
					roll = probe.randf()
					if roll >= 0.40 and roll < 0.55:
						state.rng.seed = i
						break
				check(roll >= 0.40 and roll < 0.55 and state.roll_potion_drop() in db.potions, "bonus chance yields drop")
			"sharp_pencil":
				_play(card)
				_play(card)
				eq(combat.enemies[0].hp, 14, "only first attack gains four")
			"clover_stamp", "double_brush", "origami_crane", "golden_crayon", "boss_velvet_pad":
				_check_play_count_relic(id, card)
			"prism_ruler":
				_play(card)
				eq(combat.hand.size(), 6, "first power draws two")
				_play(card)
				eq(combat.hand.size(), 5, "second power has no draw")
			"magic_eraser": eq([state.shop_price(75, "remove_card"), state.shop_price(75)], [50, 75], "removal discount only")
			"star_jar":
				combat.end_turn()
				eq(combat.stars, 2, "one star each turn")
			"orb_rack": eq(combat.orb_slots, 4, "extra orb slot")
			"ghost_bell":
				_play(card)
				eq(combat.osty.hp, 10, "summon bonus")
			"venom_nib":
				_play(card)
				eq(combat.enemies[0].poison, 6, "poison bonus")
			"lucky_dice": eq(state.roll_card_rewards().size(), 4, "four choices")
			"pocket_palette": eq(combat.hand.filter(func(c): return combat.card_cost(c) == 0).size(), 1, "one efficient opening card")
			"rainbow_ribbon":
				combat.end_turn()
				eq([combat.hand.size(), combat.energy], [5, 3], "normal second turn")
				combat.end_turn()
				eq([combat.hand.size(), combat.energy], [6, 4], "third turn draw and energy")
			"phoenix_sticker":
				state.hp = 1
				combat.end_turn()
				eq([state.hp, state.relics], [40, []], "single-use revive")
			"tiny_anvil": eq(state.deck.filter(func(c): return c.upgraded).size(), 3, "three upgraded copies")
			"enchant_stamp": eq(state.deck[0].enchantment, "replay", "stamped selection")
			"potion_belt": eq(state.max_potions, 5, "extra slots")
			"fossil_sketch":
				combat.end_turn()
				eq(state.hp, 60, "first attack prevented")
				combat.end_turn()
				combat.end_turn()
				eq(state.hp, 50, "second attack connects")
			"master_brush":
				_play(card)
				eq([combat.energy, combat.card_cost(combat.hand[0])], [3, 1], "first card free")
			"vip_coupon": eq(state.shop_price(100), 80, "shop discount")
			"mirror_paper": eq([state.deck.size(), state.deck.back()], [15, state.deck[0]], "copy selected card")
			"color_wheel":
				var selected := combat.hand[2]
				check(combat.end_turn(2), "choose retained card")
				check(combat.hand.size() == 6 and selected in combat.hand, "selected copy retained")
			"clockwork_pen":
				combat.end_turn()
				combat.end_turn()
				eq(combat.enemies[0].hp, 14, "third turn damage through six block")
			"sugar_jar": eq([state.max_hp, state.hp], [94, 74], "pickup HP")
			"boss_coffee_pot": eq([combat.energy, state.rest_heal_amount()], [4, 0], "energy and rest restriction")
			"boss_angry_pen": eq([combat.energy, combat.enemies[0].strength], [4, 1], "energy and enemy strength")
			"boss_star_crown": eq([combat.energy, combat.stars, state.roll_card_rewards().size()], [4, 2, 2], "energy, stars, fewer choices")
			"boss_mega_backpack": eq([state.max_hp, state.max_potions, combat.hand.size()], [90, 4, 6], "HP, slots and draw")
			_: check(false, "missing relic behavior")


func _check_play_count_relic(id: String, card: String) -> void:
	if id == "boss_velvet_pad":
		eq(combat.energy, 4, "extra turn energy")
	combat.energy = 12
	combat.enemies[0].hp = 100
	combat.draw_cards(3)
	var count: int = {"clover_stamp": 4, "double_brush": 3, "origami_crane": 3,
		"golden_crayon": 6, "boss_velvet_pad": 6}[id]
	for i in count:
		_play(card)
	match id:
		"clover_stamp": eq(combat.player.block, 3, "four plays")
		"double_brush": eq(combat.player.strength, 1, "three attacks")
		"origami_crane": eq(combat.player.dexterity, 1, "three skills")
		"golden_crayon": eq(combat.energy, 7, "sixth play refunds energy")
		"boss_velvet_pad": check(not combat.play_card(0, 0), "seventh play rejected")


func _ancients() -> void:
	context = "Ancients"
	eq(db.ancients.size(), 6, "catalog size")
	for id: String in db.ancients:
		context = id
		state.new_run(51)
		var offers := state.roll_ancient_blessings()
		eq(offers.size(), 3, "three offers")
		check(offers.all(func(b): return b in db.ancients and offers.count(b) == 1), "distinct valid blessings")
		check(state.apply_ancient_blessing(id, {"card_index": 0, "enchantment": "sharp", "indices": [0, 1]}), "accept")
		check(not state.ancient_pending and not state.apply_ancient_blessing(id), "one per act")
		match id:
			"ancient_gold": eq(state.gold, 199, "gold")
			"ancient_heart": eq(state.max_hp, 90, "max HP")
			"ancient_eraser": eq(ids(state.deck).count("ck_strike"), 3, "two selected copies removed")
			"ancient_rare_card": check(state.deck.size() == 11 and state.deck.back().id in db.cards_for_class(state.class_id, ["rare"]), "rare class card")
			"ancient_seal": eq(state.deck[0].enchantment, "sharp", "chosen stamp")
			"ancient_exchange": check(state.relics.size() == 1 and db.relics[state.relics[0]].tier == "rare", "starter exchanged for rare")
			_: check(false, "missing blessing behavior")


func _enemies() -> void:
	context = "encounters"
	eq(db.enemies.size(), 21, "enemy count")
	eq(db.acts.size(), 4, "biome count")
	var seen := {}
	for biome: String in ["overgrowth", "underdocks", "hive", "glory"]:
		var act: Dictionary = db.acts[biome]
		for pool: String in ["easy_pool", "hard_pool", "elite_pool", "boss_pool"]:
			context = biome + "/" + pool
			check(not act[pool].is_empty(), "populated")
			for encounter: Array in act[pool]:
				_reset()
				state.biome_id = biome
				_start(encounter)
				eq(ids(combat.enemies), encounter, "spawn full encounter")
				for enemy in combat.enemies:
					seen[enemy.id] = true
					var rank := "normal" if pool in ["easy_pool", "hard_pool"] else pool.trim_suffix("_pool")
					eq(db.enemies[enemy.id].rank, rank, enemy.id + " rank")
			var kind := "battle" if pool in ["easy_pool", "hard_pool"] else pool.trim_suffix("_pool")
			check(state.encounter_for(4 if pool == "hard_pool" else 1, kind) in act[pool], "encounter selection")
	eq(seen.size(), db.enemies.size(), "all enemies reachable")
	for id: String in db.enemies:
		context = id
		_fixture("crayon_knight", ["ck_defend"], [id])
		state.max_hp = 1000
		state.hp = 1000
		var enemy := combat.enemies[0]
		var base: Dictionary = db.enemies[id]
		eq(enemy.hp, base.hp, "base HP")
		for turn in base.intents.size():
			var intent := combat.intent_for(0)
			var authored: Array = base.intents[turn].duplicate(true)
			for e: Dictionary in authored:
				if e.op == "damage":
					e.amount = int(e.amount)
			eq(intent, authored, "telegraphed action %d" % turn)
			check(not intent.is_empty(), "nonempty intent")
			for e: Dictionary in intent:
				check(db.effect_ops.has(e.op), "registered intent " + e.op)
			check(combat.end_turn(), "perform action")
			eq(enemy.intent_index, (turn + 1) % base.intents.size(), "intent cursor")


func _events() -> void:
	context = "events"
	eq(db.events.size(), 18, "catalog size")
	# Load after the autoloads are ready, just as the game does.
	var event_script := load("res://scripts/screens/event_screen.gd") as GDScript
	var per_act := [0, 0, 0]
	for event: Dictionary in db.events.values():
		var act := int(event.acts[0])
		per_act[act - 1] += 1
		for opt: Dictionary in event.options:
			context = "%s / %s" % [event.id, opt.label]
			state.new_run(124)
			state.act_index = act
			state.biome_id = ["overgrowth", "hive", "glory"][act - 1]
			state.gold = 200
			state.hp = 40
			var page = event_script.new()
			page.event_data = event
			root.add_child(page)
			var actions: Array = opt.actions
			check(page._available(actions), "option available")
			var index := -1
			var hp := state.hp
			var max_hp := state.max_hp
			var gold := state.gold
			var deck := state.deck.duplicate(true)
			var count := deck.size()
			var relic_count := state.relics.size()
			var potion_count := 0
			var fight := false
			var random_gold := false
			var result := []
			page.completed.connect(func(): result.append("completed"))
			page.combat_requested.connect(func(enemies, rewards):
				result.append("combat")
				state.pending_event_combat = {"enemy_ids": enemies, "on_victory": rewards})
			for step: Dictionary in actions:
				if step.action in page.CARD_ACTIONS:
					var candidates := state.eligible_cards(step.action, step)
					if check(not candidates.is_empty(), "valid card selection"):
						index = candidates[0]
				match step.action:
					"gain_gold": gold += int(step.amount)
					"spend_gold": gold -= int(step.amount)
					"heal": hp = mini(max_hp, hp + int(step.amount))
					"lose_hp": hp -= int(step.amount)
					"gain_max_hp": max_hp += int(step.amount)
					"gain_potion": potion_count += int(step.count)
					"gain_relic": relic_count += int(step.count)
					"copy_card": count += 1
					"remove_card": count -= 1
					"random_choice": random_gold = true
					"start_battle", "start_combat": fight = true
					"upgrade_card", "enchant_card", "transform_card": pass
					_: check(false, "unknown event action " + step.action)
			page._commit(actions, index)
			page._commit(actions, index)
			eq(result, ["combat" if fight else "completed"], "option commits exactly once")
			if fight:
				hp += 6 # Knight starter relic heals on victory.
				var step: Dictionary = actions.back()
				var encounter := state.encounter_for(1, "event")
				check(encounter in db.acts[state.biome_id][step.pool], "event encounter")
				eq(state.pending_event_combat.on_victory, step.on_victory, "victory rewards handed off")
				_start(encounter)
				combat.enemies[0].hp = 1
				state.add_potion("flame_paint")
				check(combat.use_potion(0, 0), "win event combat")
				eq([combat.phase, state.pending_event_combat], [Battle.Phase.WON, {}], "event rewards resolved")
				for reward in step.on_victory:
					if reward.action == "gain_gold":
						gold += int(reward.amount)
					else:
						relic_count += int(reward.count)
			eq([state.relics.size(), state.potions.size()], [relic_count, potion_count], "inventories")
			# Rare pickup effects can change HP and deck size independently of the event.
			if state.relics.size() == 1 or db.relics[state.relics.back()].trigger != "pickup":
				eq([state.hp, state.max_hp, state.deck.size()], [hp, max_hp, count], "health and deck")
			check(state.gold == gold or (random_gold and state.gold == gold + 30), "gold outcome")
			for step: Dictionary in actions:
				match step.action:
					"upgrade_card": check(state.deck[index].upgraded, "selected upgrade")
					"enchant_card": eq(state.deck[index].enchantment, step.enchantment, "selected stamp")
					"copy_card": eq(state.deck.back(), deck[index], "selected copy")
					"remove_card":
						deck.remove_at(index)
						eq(state.deck, deck, "selected removal")
					"transform_card": check(state.deck[index].id in db.cards_for_class(state.class_id, ["common", "uncommon", "rare"]), "class transform")
					"gain_relic": eq(db.relics[state.relics.back()].tier, step.tier, "relic tier")
					"gain_potion":
						if step.has("id"):
							eq(state.potions.back(), step.id, "potion ID")
						else:
							eq(db.potions[state.potions.back()].rarity, step.rarity, "potion rarity")
			page.free()
	eq(per_act, [6, 6, 6], "events across three acts")


func _map_graph() -> void:
	eq(state.floors.size(), 15, "floor count")
	var reached := {}
	var unique := {}
	for i in state.floors.size():
		var row: Array = state.floors[i]
		var next_row: Array = state.floors[i + 1] if i < 14 else []
		var next_ids := ids(next_row)
		var forced := {0: "battle", 7: "treasure", 13: "rest", 14: "boss"}
		eq(row.size(), 1 if i == 14 else 4, "lanes on floor %d" % (i + 1))
		for n: Dictionary in row:
			var label: String = n.id
			check(not unique.has(n.id) and (i == 0 or reached.has(n.id)), label + " unique and reachable")
			unique[n.id] = true
			eq(n.floor, i + 1, label + " floor number")
			check(n.type in ["battle", "rest", "shop", "elite", "event", "boss", "treasure"], label + " node type")
			if i in forced:
				eq(n.type, forced[i], label + " fixed room")
			check(n.type != "elite" or i >= 4, label + " elite placement")
			eq(n.next.is_empty(), i == 14, label + " terminal")
			for edge in n.next:
				check(edge in next_ids and n.next.count(edge) == 1, label + " legal edge " + edge)
				reached[edge] = true


func _maps() -> void:
	for biome: String in ["overgrowth", "underdocks"]:
		context = biome
		state.new_run(42, "crayon_knight", 0, biome)
		var original := state.floors.duplicate(true)
		state.new_run(42, "crayon_knight", 0, biome)
		eq(state.floors, original, "seed reproduces layout")
		# A zero-cost draw deck lets the route exercise every fight without depending on reward RNG.
		state.deck.clear()
		for i in 5:
			state.add_card("paper_plane", true)
		var visited := 0
		for act in range(1, 4):
			context = "%s / act %d" % [biome, act]
			eq([state.act_index, state.biome_id, state.ancient_pending], [act, [biome, "hive", "glory"][act - 1], true], "act entry")
			check(state.apply_ancient_blessing("ancient_gold"), "act blessing")
			_map_graph()
			check(not state.enter_node("15-0") and not state.advance_act(), "cannot skip act")
			for floor_index in 15:
				var choices := state.available_nodes()
				if not check(not choices.is_empty(), "next reachable floor"):
					return
				var node: Dictionary = choices[(floor_index + act) % choices.size()]
				check(state.enter_node(node.id), "enter " + node.id)
				eq([state.current_node(), state.available_nodes()], [node, []], "unresolved room")
				if node.type in ["battle", "elite", "boss"]:
					var encounter := state.encounter_for(node.floor, node.type)
					_start(encounter)
					for step in 250:
						if combat.phase != Battle.Phase.PLAYER:
							break
						var target := combat.enemies.find_custom(func(e): return e.hp > 0)
						if not combat.play_card(0, target):
							break
					eq(combat.phase, Battle.Phase.WON, "win " + str(encounter))
				state.complete_node()
				visited += 1
			eq([state.route.size(), state.available_nodes(), state.boss_relic_pending], [15, [], act < 3], "act clear")
			if act < 3:
				var offers := state.roll_boss_relics()
				eq(offers.size(), 3, "boss reward choices")
				# A turn limit would intentionally prevent this fixture's infinite draw loop.
				var pick: String = offers.filter(func(r): return r != "boss_velvet_pad")[0]
				check(state.add_relic(pick) and state.advance_act(), "collect reward and advance")
			else:
				check(not state.advance_act(), "final boss ends run")
		eq(visited, 45, "full route")


func _ascension() -> void:
	for level in 11:
		context = "A%d" % level
		state.new_run(51, "crayon_knight", level, "underdocks")
		eq([state.ascension, state.shop_price(100), ids(state.deck).count("curse_scrawl")],
			[level, 100 + level * 2, int(level == 10)], "difficulty, price and starting curse")
		_start(["enemy_slime", "enemy_origami", "enemy_boss"])
		for i in combat.enemies.size():
			var enemy := combat.enemies[i]
			var base: Dictionary = db.enemies[enemy.id]
			var scale := 1.0 + level * (0.04 if i == 0 else 0.06)
			eq(enemy.max_hp, roundi(base.hp * scale), enemy.id + " HP scaling")
			for turn in base.intents.size():
				enemy.intent_index = turn
				var intent := combat.intent_for(i)
				for j in intent.size():
					var effect: Dictionary = base.intents[turn][j]
					if effect.op == "damage":
						eq(intent[j].amount, roundi(effect.amount * scale), enemy.id + " attack scaling")
		for i in 15:
			var nodes := state.available_nodes()
			if not check(not nodes.is_empty() and state.enter_node(nodes[0].id), "enter next room"):
				return
			state.hp = 40
			state.complete_node()
		eq(state.hp, 60 if level >= 5 else 70, "post-boss healing")


func _save_roundtrip() -> void:
	context = "save/load"
	var dir := DirAccess.create_temp("doodle-spire-smoke")
	if not check(dir != null, "isolated temporary save directory"):
		return
	var path := dir.get_current_dir().path_join("checkpoint.save")
	state.new_run(91823, "ghost_puppeteer", 9, "underdocks")
	for i in 15:
		state.enter_node(state.available_nodes()[0].id)
		state.complete_node()
	state.advance_act()
	state.apply_ancient_blessing("ancient_seal", {"card_index": 1, "enchantment": "sharp"})
	state.enter_node(state.available_nodes()[0].id)
	state.upgrade_card(1)
	state.add_relic("potion_belt")
	state.add_potion("strawberry_fairy")
	state.lose_hp(19)
	state.add_gold(47)
	state.potion_drop_chance = 0.70
	state.pending_event_combat = {"enemy_ids": ["enemy_stapler_elite"], "on_victory": [{"action": "gain_gold", "amount": 65}]}
	var expected := {}
	for field: String in RunState.SAVE_FIELDS:
		expected[field] = state.get(field)
	expected = expected.duplicate(true)
	var cursor := state.rng.state
	if not check(state.save_run(path), "write real checkpoint"):
		return
	var next := state.roll_card_rewards()
	state.new_run(1)
	if not check(state.load_run(path), "load checkpoint into reset run"):
		return
	for field: String in expected:
		eq(state.get(field), expected[field], "restored " + field)
	eq(state.rng.state, cursor, "full RNG state")
	eq(state.roll_card_rewards(), next, "identical next random reward")
	eq(state.encounter_for(1, "event"), ["enemy_stapler_elite"], "resume pending encounter")
