extends Node

var cards: Dictionary = {}
var enemies: Dictionary = {}
var relics: Dictionary = {}
var encounters: Dictionary = {}
var _upgraded: Dictionary = {}
var _textures: Dictionary = {}


func _ready() -> void:
	for card: Dictionary in _read_json("cards"):
		cards[card.id] = card
		var plus := card.duplicate(true)
		plus.name += "+"
		plus.cost = card.upgraded_cost
		plus.effects = card.upgraded_effects
		plus.short_desc = card.upgraded_short_desc
		_upgraded[card.id] = plus
	var enemy_table: Dictionary = _read_json("enemies")
	for enemy: Dictionary in enemy_table.enemies:
		enemies[enemy.id] = enemy
	encounters = enemy_table.encounters
	for relic: Dictionary in _read_json("relics"):
		relics[relic.id] = relic


func _read_json(table: String) -> Variant:
	var path := "res://data/%s.json" % table
	var parser := JSON.new()
	var error := parser.parse(FileAccess.get_file_as_string(path))
	if error != OK:
		push_error("%s:%d %s" % [path, parser.get_error_line(), parser.get_error_message()])
	return parser.data


func get_card(id: String, upgraded := false) -> Dictionary:
	return (_upgraded if upgraded else cards).get(id, {})


func texture(path: String) -> Texture2D:
	if not _textures.has(path):
		var tex: Texture2D
		if ResourceLoader.exists(path, "Texture2D"):
			tex = load(path) as Texture2D
		elif FileAccess.file_exists(path):
			var img := Image.load_from_file(path)
			if img != null:
				tex = ImageTexture.create_from_image(img)
		if tex == null:
			push_error("Missing texture %s" % path)
			return null
		_textures[path] = tex
	return _textures[path]
