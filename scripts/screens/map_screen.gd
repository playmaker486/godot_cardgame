class_name MapScreen
extends "res://scripts/screens/sketchbook_page.gd"

signal node_selected(id: String)

const NODES := {
	"shop": ["商店", Color("#AFDFCF")],
	"event": ["奇遇", Color("#BDDDEC")],
	"battle": ["战斗", Color("#FAD6CC")],
	"elite": ["精英", Color("#FFE198")],
	"rest": ["休息", Color("#BEE7CF")],
	"treasure": ["贴纸", Color("#D9C9EE")],
	"boss": ["魔王", Color("#F4B7C6")]
}
const PINK := Color("#DF708C")
const PENCIL := Color("#C9C6BB")

const FLOOR_GAP := 132

var centers := {}
var available: Array
var current_id: String
var scroll := ScrollContainer.new()
var paper := Control.new()
var rows: Array
var visited_ids: Array


func _ready() -> void:
	super()
	add_hud()
	lettering(page, "冒险路线", Rect2(410, 84, 460, 64), 37)
	available = GameState.available_nodes().map(func(node): return node.id)
	current_id = GameState.current_node().get("id", "")
	rows = GameState.floors.duplicate(true)
	visited_ids = GameState.route.duplicate()
	page.add_child(scroll)
	scroll.position = Vector2(89, 148)
	scroll.size = Vector2(1102, 552)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.add_child(paper)
	paper.custom_minimum_size = Vector2(1074, 158 + (rows.size() - 1) * FLOOR_GAP)
	paper.mouse_filter = MOUSE_FILTER_PASS
	for i in rows.size():
		var y := 78 + (rows.size() - 1 - i) * FLOOR_GAP
		lettering(paper, "%02d" % (i + 1), Rect2(26, y - 20, 60, 40), 20, Color("#817F72"))
		for node: Dictionary in rows[i]:
			var x := 570.0 if node.type == "boss" else 230.0 + int(node.lane) * 211 + sin(i * 2.3 + int(node.lane)) * 22
			var center := Vector2(x, y)
			centers[node.id] = center
			_add_node(node, center)
	paper.draw.connect(_draw_paths)
	_focus_floor.call_deferred()


func _focus_floor() -> void:
	var next_floor := mini(visited_ids.size(), rows.size() - 1)
	var y := 78 + (rows.size() - 1 - next_floor) * FLOOR_GAP
	scroll.scroll_vertical = roundi(y - scroll.size.y * 0.65)


func _add_node(node: Dictionary, center: Vector2) -> void:
	var info: Array = NODES[node.type]
	var reachable: bool = node.id in available
	var visited: bool = node.id in visited_ids
	var diameter := 108 if node.type == "boss" else 92
	var radius := diameter / 2.0
	var button := Button.new()
	button.disabled = not reachable
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND if reachable else CURSOR_ARROW
	button.accessibility_name = "%s 第%d层" % [info[0], node.floor]
	paper.add_child(button)
	button.size = Vector2.ONE * diameter
	button.pivot_offset = button.size / 2
	button.position = center - button.pivot_offset
	var tint: Color = info[1]
	for state in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		var fill := tint
		if state == "hover":
			fill = fill.lightened(0.25)
		if state == "disabled" and not visited:
			fill = tint.lerp(DoodleTheme.PAPER, 0.63)
		var box := DoodleTheme.paper_box(fill, int(radius), Vector2(2, 3))
		if state == "disabled" and not visited:
			box.border_color = Color("#8D8A83")
			box.shadow_color = PENCIL
		button.add_theme_stylebox_override(state, box)
	button.draw.connect(func():
		DoodleTheme.Icons.draw(button, node.type, Vector2(radius, radius * 0.68), radius * 0.86)
	)
	lettering(button, info[0], Rect2(0, radius + 4, diameter, 32), 19)
	if node.id == current_id:
		button.draw.connect(func():
			button.draw_arc(button.pivot_offset, radius + 7, 0, TAU, 80, PINK, 4, true)
		)
	if visited and (node.id != current_id or GameState.node_completed):
		button.draw.connect(func():
			var p := Vector2(diameter - 9, 12)
			button.draw_circle(p, 12, DoodleTheme.INK, true, -1, true)
			button.draw_circle(p, 10, Color("#B9E7C9"), true, -1, true)
			button.draw_polyline(PackedVector2Array([p + Vector2(-6, 0), p + Vector2(-2, 5),
					p + Vector2(6, -5)]), DoodleTheme.INK, 2.5, true)
		)
	if reachable:
		button.pressed.connect(node_selected.emit.bind(node.id))
		var pulse := button.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		pulse.tween_property(button, "scale", Vector2.ONE * 1.05, 0.78)
		pulse.tween_property(button, "scale", Vector2.ONE, 0.78)


func _draw_paths() -> void:
	var edges := [[], [], []]
	for floor_nodes: Array in rows:
		for node: Dictionary in floor_nodes:
			for child_id: String in node.next:
				var kind := 0
				if node.id == current_id and child_id in available:
					kind = 1
				elif node.id in visited_ids and child_id in visited_ids:
					kind = 2
				edges[kind].append([centers[node.id], centers[child_id]])
	var colors := [PENCIL, DoodleTheme.INK, PINK]
	for kind in edges.size():
		for edge: Array in edges[kind]:
			var start: Vector2 = edge[0]
			var end: Vector2 = edge[1]
			var length := start.distance_to(end)
			var normal := start.direction_to(end).orthogonal()
			for step in range(0, ceili(length), 15):
				var t := step / length
				var u := minf(1.0, (step + 8) / length)
				var a := start.lerp(end, t) + normal * sin(t * TAU) * 4
				var b := start.lerp(end, u) + normal * sin(u * TAU) * 4
				paper.draw_line(a, b, colors[kind], 3 if kind == 0 else 4, true)
