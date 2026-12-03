extends "res://scripts/screens/sketchbook_page.gd"

signal completed


func _ready() -> void:
	super()
	add_hud()
	lettering(page, "先古者赐福", Rect2(156, 123, 410, 79), 48)
	portrait(Vector2(178, 240), 331, -0.045, "npc_ancient.png")
	var choices := GameState.roll_ancient_blessings()
	var any_available := false
	for i in choices.size():
		var id: String = choices[i]
		var blessing: Dictionary = DataDB.ancients[id]
		var row := choice_row(blessing.name, blessing.short_desc, blessing.icon,
				["butter", "mint", "pink"][i], Rect2(618, 180 + i * 132, 521, 93), _choose.bind(id))
		var effect: Dictionary = blessing.params.effects[0]
		match effect.op:
			"exchange_relic":
				row.disabled = GameState.relics.is_empty() or GameState.relic_pool(effect.reward_tier).is_empty()
			"remove_card", "upgrade_card", "enchant_card":
				row.disabled = GameState.eligible_cards(effect.op, effect).size() < int(effect.get("count", 1))
		if row.disabled:
			row.modulate.a = 0.55
		any_available = any_available or not row.disabled
	if not any_available:
		action("离开", "paper", Rect2(805, 604, 150, 48), func():
			GameState.ancient_pending = false
			completed.emit()
		)


func _choose(id: String) -> void:
	var effect: Dictionary = DataDB.ancients[id].params.effects[0]
	match effect.op:
		"remove_card":
			_remove_next(id, effect, [])
		"enchant_card":
			pick_card("选择附魔卡牌", GameState.eligible_cards(effect.op, effect), func(index: int):
				if begin_overlay():
					overlay.open_entries("选择附魔", "enchantments", GameState.eligible_stamps(index),
							func(stamp: String): _apply(id, {"card_index": index, "enchantment": stamp}))
			)
		"upgrade_card":
			pick_card("升级卡牌 +", GameState.eligible_cards(effect.op, effect),
					func(index: int): _apply(id, {"card_index": index}))
		"exchange_relic":
			if begin_overlay():
				overlay.open_entries("交换贴纸", "relics", GameState.relics,
						func(relic: String): _apply(id, {"relic_id": relic}))
		_: _apply(id)


func _remove_next(id: String, effect: Dictionary, selected: Array) -> void:
	var needed := int(effect.count)
	if selected.size() == needed:
		_apply(id, {"indices": selected})
		return
	var remaining := GameState.eligible_cards("remove_card", effect).filter(func(i): return i not in selected)
	pick_card("移除初始牌  %d/%d" % [selected.size() + 1, needed], remaining,
			func(index: int): _remove_next(id, effect, selected + [index]))


func _apply(id: String, choice := {}) -> void:
	if GameState.apply_ancient_blessing(id, choice):
		SfxManager.play("buff")
		completed.emit()
