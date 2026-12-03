extends "res://scripts/screens/sketchbook_page.gd"

signal completed
signal combat_requested(enemy_ids: Array, victory_actions: Array)

const CARD_ACTIONS := ["enchant_card", "remove_card", "upgrade_card", "copy_card", "transform_card"]
const ART := {
	"seal_altar": "seal", "eraser_mouse": "ck_defend", "pocket_anvil": "ck_bash",
	"berry_patch": "milk_tea", "pigment_cart": "rainbow_splash", "coin_spinner": "glitter_dust",
	"honey_mirror": "paper_plane", "folding_press": "on_defend", "wax_pharmacy": "milk_tea",
	"staple_ambush": "bb_strike", "honeycomb_archive": "quick_sketch", "ribbon_bridge": "tape_patch",
	"gilded_frame": "star_inspiration", "prism_workshop": "seal", "gallery_auction": "sticker_cheer",
	"restorer_desk": "blanket_fort", "palette_duel": "rainbow_splash", "last_portrait": "quick_sketch"
}

var event_data: Dictionary
var buttons: Array[Button] = []
var finished := false


func _ready() -> void:
	super()
	add_hud()
	hud.potion_discarded.connect(_refresh)
	if event_data.is_empty():
		var pool := DataDB.events.values().filter(func(entry): return entry.acts.any(func(act): return int(act) == GameState.act_index))
		event_data = GameState.pick(pool)
	portrait(Vector2(161, 184), 307, -0.045, DataDB.cards[ART[event_data.id]].art)
	lettering(page, event_data.title, Rect2(65, 520, 495, 63), 39)
	lettering(page, event_data.prompt, Rect2(28, 585, 568, 35), 19)
	var options: Array = event_data.options
	for i in options.size():
		var opt: Dictionary = options[i]
		var top := 361 - options.size() * 57 + i * 119
		var row := choice_row(opt.label, opt.hint, "event", ["butter", "mint", "paper"][i],
				Rect2(587, top, 611, 91), _choose.bind(opt))
		buttons.append(row)
	_refresh()


func _refresh() -> void:
	for i in buttons.size():
		var row := buttons[i]
		row.disabled = not _available(event_data.options[i].actions)
		row.modulate.a = 0.52 if row.disabled else 1.0


func _available(actions: Array) -> bool:
	for step: Dictionary in actions:
		match step.action:
			"spend_gold":
				if GameState.gold < int(step.amount): return false
			"lose_hp":
				if GameState.hp <= int(step.amount): return false
			"gain_potion":
				if GameState.potions.size() + int(step.get("count", 1)) > GameState.max_potions: return false
			"gain_relic":
				if GameState.relic_pool(step.tier).size() < int(step.get("count", 1)): return false
		if step.action in CARD_ACTIONS and GameState.eligible_cards(step.action, step).is_empty():
			return false
	return true


func _choose(option: Dictionary) -> void:
	if finished or not _available(option.actions):
		return
	for step: Dictionary in option.actions:
		if step.action in CARD_ACTIONS:
			pick_card(option.label, GameState.eligible_cards(step.action, step),
					func(index: int): _commit(option.actions, index))
			return
	_commit(option.actions)


func _commit(actions: Array, index := -1) -> void:
	if finished or not _available(actions):
		return
	finished = true
	if not _execute(actions, index):
		completed.emit()


# True transfers the rest of this encounter to the battle screen.
func _execute(actions: Array, index: int) -> bool:
	for step: Dictionary in actions:
		var amount := int(step.get("amount", 0))
		match step.action:
			"lose_hp": GameState.lose_hp(amount)
			"heal": GameState.heal(amount)
			"gain_max_hp": GameState.max_hp += amount
			"gain_gold": GameState.add_gold(amount)
			"spend_gold": GameState.spend_gold(amount)
			"enchant_card": GameState.enchant_card(index, step.enchantment)
			"remove_card": GameState.remove_card(index)
			"upgrade_card": GameState.upgrade_card(index)
			"copy_card": GameState.duplicate_card(index)
			"transform_card": GameState.transform_card(index)
			"gain_relic":
				for i in int(step.get("count", 1)):
					GameState.grant_relic_by_tier(step.tier)
			"gain_potion":
				var pool := DataDB.potions.values().filter(func(p):
					return p.rarity == step.get("rarity", p.rarity) and p.get("class_id", GameState.class_id) == GameState.class_id)
				for i in int(step.get("count", 1)):
					var id: String = step.id if step.has("id") else GameState.pick(pool).id
					GameState.add_potion(id)
			"random_choice":
				var weights := PackedFloat32Array()
				for outcome: Dictionary in step.outcomes:
					weights.append(outcome.weight)
				var chosen := GameState.rng.rand_weighted(weights)
				if _execute(step.outcomes[chosen].actions, index):
					return true
			"start_battle", "start_combat":
				var enemies: Array = step.get("enemy_ids", [])
				if enemies.is_empty():
					enemies = GameState.pick(DataDB.acts[GameState.biome_id][step.pool])
				combat_requested.emit(enemies, step.get("on_victory", []))
				return true
	return false
