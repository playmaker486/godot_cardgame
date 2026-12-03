extends Node

const CARD_DIR := "res://assets/art/cards/"
const SPRITE_DIR := "res://assets/art/sprites/"
const CARD_FALLBACK := CARD_DIR + "card_crayon_poke.png"
const SPRITE_FALLBACK := SPRITE_DIR + "hero_battle.png"

# Old deck IDs resolve without adding aliases to the catalog or reward pools.
const LEGACY_CARDS := {
	"crayon_poke": "ck_strike", "eraser_guard": "ck_defend", "doodle_bonk": "ck_bash",
	"double_scribble": "ck_crosshatch", "chalk_boom": "ck_smudge",
	"spiral_dash": "ck_shoulder", "crayon_boost": "ck_muscle"
}

var classes: Dictionary = {}
var cards: Dictionary = {}
var relics: Dictionary = {}
var ancients: Dictionary = {}
var potions: Dictionary = {}
var enchantments: Dictionary = {}
var enemies: Dictionary = {}
var acts: Dictionary = {}
var events: Dictionary = {}
var effect_ops: Dictionary = {}

var _upgraded: Dictionary = {}
var _textures: Dictionary = {}
var _known_art := {
	SPRITE_DIR + "npc_shopkeeper.png": true, SPRITE_DIR + "npc_ancient.png": true,
	SPRITE_DIR + "osty_sprite.png": true
}


func _ready() -> void:
	effect_ops = _read_json("effect_ops").get("ops", {})
	_index(classes, _read_json("classes"))
	for hero: Dictionary in classes.values():
		_index(cards, _read_json("cards_" + str(hero.id)))
		_known_art[hero.sprite] = true
	_index(cards, _read_json("cards_shared"))
	for card: Dictionary in cards.values():
		_known_art[card.art] = true
		var plus := card.duplicate(true)
		plus.name += "+"
		for field in ["cost", "star_cost", "keywords", "effects", "short_desc"]:
			plus[field] = card.get("upgraded_" + field, card.get(field, 0))
		plus.exhaust = "exhaust" in plus.keywords
		_upgraded[card.id] = plus
	var stickers: Dictionary = _read_json("relics")
	_index(relics, stickers.relics)
	_index(ancients, stickers.ancients)
	_index(potions, _read_json("potions"))
	_index(enchantments, _read_json("enchantments"))
	_index(events, _read_json("events"))
	var opponents: Dictionary = _read_json("enemies")
	_index(enemies, opponents.enemies)
	acts = opponents.acts
	for enemy: Dictionary in enemies.values():
		_known_art[enemy.art] = true


func _read_json(table: String) -> Variant:
	var path := "res://data/%s.json" % table
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		push_error("%s:%d %s" % [path, parser.get_error_line(), parser.get_error_message()])
	return parser.data


func _index(target: Dictionary, rows: Array) -> void:
	for row: Dictionary in rows:
		assert(not target.has(row.id), "Duplicate data ID: " + str(row.id))
		target[row.id] = row


func get_card(id: String, upgraded := false, enchantment_id := "") -> Dictionary:
	id = LEGACY_CARDS.get(id, id)
	var base: Dictionary = (_upgraded if upgraded else cards).get(id, {})
	if base.is_empty() or enchantment_id.is_empty() or not can_enchant(id, enchantment_id):
		return base.duplicate(true)
	var card := base.duplicate(true)
	var modifier: Dictionary = enchantments[enchantment_id].modifier
	card.enchantment = enchantment_id
	card.modifier = modifier.duplicate(true)
	if modifier.timing == "static":
		if modifier.has("keyword"):
			if modifier.keyword not in card.keywords:
				card.keywords.append(modifier.keyword)
		else:
			for effect: Dictionary in card.effects:
				if _modified_effect(effect.op, modifier.stat):
					effect.amount += modifier.amount
	# Preserve authored rules text and expose the stamp's rule for the card face.
	card.short_desc += "\n" + str(enchantments[enchantment_id].short_desc)
	return card


func _modified_effect(op: String, stat: String) -> bool:
	return (stat == "attack_damage" and op in ["damage", "osty_attack"]) or (
			stat == "card_block" and op == "block")


func can_enchant(id: String, enchantment_id: String) -> bool:
	if not cards.has(id) or not enchantments.has(enchantment_id):
		return false
	var enchant: Dictionary = enchantments[enchantment_id]
	var card: Dictionary = cards[id]
	if card.type not in enchant.eligible_types:
		return false
	var modifier: Dictionary = enchant.modifier
	if modifier.timing == "static" and modifier.has("stat"):
		return card.effects.any(func(e): return _modified_effect(e.op, modifier.stat))
	return true


# Pool helpers return IDs, suitable for deck entries, inventory, and seeded picks.
func cards_for_class(class_id: String, rarities: Array = []) -> Array[String]:
	var ids: Array[String] = []
	for card: Dictionary in cards.values():
		if card.class_id == class_id and (rarities.is_empty() or card.rarity in rarities):
			ids.append(card.id)
	return ids


func relics_by_tier(tier: String, class_id := "") -> Array[String]:
	var ids: Array[String] = []
	for relic: Dictionary in relics.values():
		if relic.tier == tier and (class_id.is_empty() or relic.get("class_id", class_id) == class_id):
			ids.append(relic.id)
	return ids


func random_potion(rng: RandomNumberGenerator, class_id := "") -> String:
	var ids: Array[String] = []
	for potion: Dictionary in potions.values():
		if class_id.is_empty() or potion.get("class_id", class_id) == class_id:
			ids.append(potion.id)
	return ids[rng.randi_range(0, ids.size() - 1)] if not ids.is_empty() else ""


func texture(path: String) -> Texture2D:
	if not path.contains("/"):
		path = (CARD_DIR if path.begins_with("card_") else SPRITE_DIR) + path
	if _textures.has(path):
		return _textures[path]
	var tex: Texture2D
	if ResourceLoader.exists(path, "Texture2D"):
		tex = load(path) as Texture2D
	elif FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null:
			tex = ImageTexture.create_from_image(img)
	elif _known_art.has(path):
		var fallback := CARD_FALLBACK if path.begins_with(CARD_DIR) else SPRITE_FALLBACK
		if fallback != path:
			return texture(fallback)
	if tex == null:
		push_error("Cannot load texture %s" % path)
	else:
		_textures[path] = tex
	return tex

