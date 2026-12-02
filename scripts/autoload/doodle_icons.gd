extends RefCounted

const INK := Color("#232323")
const GOLD := Color("#FFD166")
const PINK := Color("#FF91AA")
const BLUE := Color("#91D8EB")
const MINT := Color("#A9DFBD")
const CREAM := Color("#FFF8E4")


# Icons share a 40-unit drawing area, centered at the origin.
static func draw(canvas: CanvasItem, kind: String, center: Vector2, diameter: float) -> void:
	canvas.draw_set_transform(center, 0, Vector2.ONE * diameter / 40.0)
	match kind:
		"battle":
			canvas.draw_set_transform(center, -0.77, Vector2.ONE * diameter / 40.0)
			_sword(canvas, MINT)
			canvas.draw_set_transform(center, 0.71, Vector2.ONE * diameter / 40.0)
			_sword(canvas, BLUE)
		"damage":
			canvas.draw_set_transform(center, 0.71, Vector2.ONE * diameter / 40.0)
			_sword(canvas, CREAM)
		"elite": _crown(canvas)
		"rest": _teacup(canvas)
		"treasure": _gift(canvas)
		"boss": _skull(canvas)
		"sticker_crayon_box": _crayons(canvas)
		"sticker_eraser_crumb": _eraser(canvas)
		"sticker_strawberry": _berry(canvas)
		"sticker_clover": _clover(canvas)
		"sticker_star":
			_burst(canvas, 5, 9, GOLD)
		"strength":
			_shape(canvas, [Vector2(-15,1), Vector2(1,-16), Vector2(15,0),
					Vector2(7,0), Vector2(7,15), Vector2(-6,16), Vector2(-6,1)], GOLD, 3)
		"vulnerable":
			_shape(canvas, [Vector2(0,-17), Vector2(16,-1), Vector2(1,17), Vector2(-16,0)], PINK, 3)
			canvas.draw_polyline(PackedVector2Array([Vector2(4,-12), Vector2(-2,-2),
					Vector2(3,0), Vector2(-3,10)]), INK, 3, true)
		"weak":
			_shape(canvas, [Vector2(1,-18), Vector2(8,-6), Vector2(14,3), Vector2(13,11),
					Vector2(8,16), Vector2(1,18), Vector2(-8,16), Vector2(-13,10),
					Vector2(-13,3), Vector2(-9,-5)], BLUE)
			canvas.draw_line(Vector2(-7,5), Vector2(-5,11), Color.WHITE, 3, true)
		"block", "absorbed":
			_shape(canvas, [Vector2(-15,-12), Vector2(0,-17), Vector2(15,-12),
					Vector2(13,4), Vector2(8,12), Vector2(0,18), Vector2(-10,10),
					Vector2(-14,3)], BLUE)
			canvas.draw_polyline(PackedVector2Array([Vector2(-9,-7), Vector2(0,-10),
					Vector2(7,-8)]), Color.WHITE, 3, true)
		"heart":
			_shape(canvas, [Vector2(0,-8), Vector2(6,-15), Vector2(13,-15), Vector2(18,-10),
					Vector2(18,-3), Vector2(13,5), Vector2(0,17), Vector2(-13,5),
					Vector2(-18,-4), Vector2(-16,-12), Vector2(-10,-16), Vector2(-4,-14)], PINK)
	canvas.draw_set_transform(Vector2.ZERO)


static func _shape(canvas: CanvasItem, points: PackedVector2Array, fill: Color, width := 2.7) -> void:
	canvas.draw_colored_polygon(points, fill)
	points.append(points[0])
	canvas.draw_polyline(points, INK, width, true)


static func _burst(canvas: CanvasItem, tips: int, inner: float, fill: Color) -> void:
	var points := PackedVector2Array()
	for i in tips * 2:
		var radius := 18.0 if i % 2 == 0 else inner
		points.append(Vector2.UP.rotated(i * PI / tips + 0.12) * radius)
	_shape(canvas, points, fill)


static func _sword(canvas: CanvasItem, tint: Color) -> void:
	_shape(canvas, [Vector2(-3,6), Vector2(-4,-13), Vector2(0,-19), Vector2(4,-13),
			Vector2(3,6)], tint)
	canvas.draw_line(Vector2(0,-11), Vector2(0,2), Color.WHITE, 1.9, true)
	canvas.draw_line(Vector2(0,7), Vector2(1,18), INK, 6, true)
	canvas.draw_line(Vector2(0,8), Vector2(1,16), PINK, 2.5, true)
	canvas.draw_line(Vector2(-8,7), Vector2(8,6), INK, 5, true)
	canvas.draw_line(Vector2(-7,7), Vector2(7,6), GOLD, 2.2, true)


static func _crown(canvas: CanvasItem) -> void:
	_shape(canvas, [Vector2(-18,-10), Vector2(-8,-4), Vector2(0,-16), Vector2(8,-4),
			Vector2(18,-12), Vector2(14,12), Vector2(-14,14)], GOLD)
	canvas.draw_line(Vector2(-13,8), Vector2(13,6), INK, 2, true)
	for tip: Vector2 in [Vector2(-18,-11), Vector2(0,-17), Vector2(18,-13)]:
		canvas.draw_circle(tip, 2.8, INK, true, -1, true)
		canvas.draw_circle(tip, 1.7, PINK, true, -1, true)
	_shape(canvas, [Vector2(0,-5), Vector2(3,0), Vector2(0,4), Vector2(-3,0)], PINK, 1.5)


static func _teacup(canvas: CanvasItem) -> void:
	for x: int in [-7, 3]:
		canvas.draw_polyline(PackedVector2Array([Vector2(x,-8), Vector2(x+2,-11),
				Vector2(x-1,-14), Vector2(x+1,-18)]), INK, 1.8, true)
	canvas.draw_arc(Vector2(12,1), 7, -1.75, 1.8, 16, INK, 3.4, true)
	_shape(canvas, [Vector2(-16,-5), Vector2(12,-6), Vector2(11,4), Vector2(7,11),
			Vector2(2,13), Vector2(-7,13), Vector2(-13,8)], MINT)
	canvas.draw_line(Vector2(-13,-2), Vector2(9,-3), CREAM, 2.5, true)
	canvas.draw_circle(Vector2(-7,4), 1.2, INK, true, -1, true)
	canvas.draw_circle(Vector2(2,4), 1.2, INK, true, -1, true)
	canvas.draw_line(Vector2(-16,16), Vector2(14,15), INK, 2.6, true)


static func _gift(canvas: CanvasItem) -> void:
	_shape(canvas, [Vector2(1,-7), Vector2(-11,-9), Vector2(-13,-14), Vector2(-9,-17),
			Vector2(-4,-15)], GOLD)
	_shape(canvas, [Vector2(0,-7), Vector2(6,-16), Vector2(11,-17),
			Vector2(14,-13), Vector2(10,-9)], GOLD)
	_shape(canvas, [Vector2(-14,-4), Vector2(14,-5), Vector2(13,15), Vector2(-13,16)], PINK)
	_shape(canvas, [Vector2(-17,-8), Vector2(16,-9), Vector2(17,-2), Vector2(-17,0)], PINK)
	_shape(canvas, [Vector2(-4,-8), Vector2(2,-8), Vector2(3,15), Vector2(-3,15)], GOLD, 1.8)


static func _skull(canvas: CanvasItem) -> void:
	_shape(canvas, [Vector2(-9,-7), Vector2(-17,-12), Vector2(-18,-19), Vector2(-11,-15),
			Vector2(-5,-14)], GOLD)
	_shape(canvas, [Vector2(7,-13), Vector2(14,-15), Vector2(18,-19), Vector2(17,-11),
			Vector2(10,-5)], GOLD)
	_shape(canvas, [Vector2(-16,-6), Vector2(-11,-13), Vector2(-1,-15), Vector2(9,-13),
			Vector2(15,-6), Vector2(16,3), Vector2(13,8), Vector2(8,10),
			Vector2(7,16), Vector2(-7,16), Vector2(-8,10), Vector2(-15,7)], CREAM)
	for x: int in [-7, 7]:
		canvas.draw_circle(Vector2(x,0), 3.7, INK, true, -1, true)
	canvas.draw_line(Vector2(-1,7), Vector2(1,5), INK, 2.3, true)
	canvas.draw_line(Vector2(-2,12), Vector2(-2,16), INK, 2, true)
	canvas.draw_line(Vector2(3,12), Vector2(3,16), INK, 2, true)


static func _crayons(canvas: CanvasItem) -> void:
	var colors := [PINK, GOLD, BLUE]
	for i in 3:
		var x := -11 + i * 9
		var y := -16 + i % 2 * 3
		_shape(canvas, [Vector2(x-3,4), Vector2(x-3,y+6), Vector2(x,y),
				Vector2(x+4,y+6), Vector2(x+4,4)], colors[i], 2)
	_shape(canvas, [Vector2(-15,-1), Vector2(14,-3), Vector2(12,15), Vector2(-12,16)], MINT)
	canvas.draw_line(Vector2(-8,7), Vector2(8,6), CREAM, 3, true)


static func _eraser(canvas: CanvasItem) -> void:
	_shape(canvas, [Vector2(-16,5), Vector2(3,-14), Vector2(16,-4),
			Vector2(1,13), Vector2(-7,14)], PINK)
	_shape(canvas, [Vector2(-15,5), Vector2(-7,-3), Vector2(6,7),
			Vector2(1,13), Vector2(-7,14)], BLUE, 2)
	canvas.draw_line(Vector2(10,13), Vector2(13,10), INK, 2, true)


static func _berry(canvas: CanvasItem) -> void:
	_shape(canvas, [Vector2(-13,-9), Vector2(-3,-12), Vector2(9,-11), Vector2(15,-5),
			Vector2(13,4), Vector2(6,13), Vector2(-1,17), Vector2(-8,13),
			Vector2(-14,4), Vector2(-16,-3)], PINK)
	_shape(canvas, [Vector2(-12,-12), Vector2(-3,-11), Vector2(-4,-17),
			Vector2(2,-13), Vector2(11,-15), Vector2(8,-9), Vector2(12,-6),
			Vector2(2,-7), Vector2(-3,-3), Vector2(-4,-8)], MINT, 2)
	for p: Vector2 in [Vector2(-8,0), Vector2(4,-1), Vector2(-2,7), Vector2(7,5)]:
		canvas.draw_line(p, p + Vector2(-1, 2), CREAM, 2.5, true)


static func _clover(canvas: CanvasItem) -> void:
	canvas.draw_line(Vector2(0,0), Vector2(11,16), INK, 3, true)
	for i in 4:
		var points := PackedVector2Array()
		for p: Vector2 in [Vector2.ZERO, Vector2(-7,-7), Vector2(-7,-12),
				Vector2(-4,-16), Vector2(0,-14), Vector2(4,-17), Vector2(8,-13), Vector2(7,-8)]:
			points.append(p.rotated(i * PI / 2 + 0.2))
		_shape(canvas, points, MINT, 2)
