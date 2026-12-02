extends Node

const Icons = preload("res://scripts/autoload/doodle_icons.gd")

const PAPER := Color("#FFFDF7")
const INK := Color("#232323")
const CARD_COLORS := {
	"attack": Color("#FF6B81"), "skill": Color("#5BC0EB"), "power": Color("#FFD166")
}
const BUTTON_COLORS := {
	"pink": Color("#FFA8B8"), "mint": Color("#A7E7CA"), "butter": Color("#FFE39A")
}
var font := SystemFont.new()
var button_font := FontVariation.new()


func _ready() -> void:
	var families := PackedStringArray()
	for family in ["PingFang SC", "Hiragino Sans GB", "STHeiti", "sans-serif"]:
		if OS.get_name() == "macOS" and _coretext_only(OS.get_system_font_path(family)):
			continue
		families.append(family)
	font.font_names = families
	button_font.base_font = font
	button_font.variation_embolden = 0.75
	ThemeDB.fallback_font = font
	ThemeDB.get_default_theme().default_font = font


# Some macOS collections contain only Apple hvgl outlines, which FreeType cannot render.
func _coretext_only(path: String) -> bool:
	if path.get_extension().to_lower() != "ttc":
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	file.big_endian = true
	file.seek(12)
	var face_offset := file.get_32()
	file.seek(face_offset + 4)
	var table_count := file.get_16()
	var has_hvgl := false
	for i in table_count:
		file.seek(face_offset + 12 + 16 * i)
		var tag := file.get_buffer(4).get_string_from_ascii()
		if tag in ["glyf", "CFF ", "CFF2"]:
			return false
		has_hvgl = has_hvgl or tag == "hvgl"
	return has_hvgl


func paper_box(fill := PAPER, radius := 12, shadow := Vector2(3, 4)) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = INK
	box.set_border_width_all(3)
	box.set_corner_radius_all(radius)
	box.corner_radius_top_right += 2
	box.corner_radius_bottom_left += 1
	box.shadow_color = INK
	box.shadow_size = 1
	box.shadow_offset = shadow
	return box


func card_box(type: String) -> StyleBoxFlat:
	return paper_box(CARD_COLORS.get(type, PAPER))


func button_box(palette: String, pressed := false) -> StyleBoxFlat:
	var offset := Vector2.ZERO if pressed else Vector2(3, 4)
	return paper_box(BUTTON_COLORS.get(palette, PAPER), 10, offset)


func button(caption: String, palette: String) -> Button:
	var item := Button.new()
	item.text = caption
	item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	item.add_theme_font_override("font", button_font)
	item.add_theme_font_size_override("font_size", 22)
	for state in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		var box := button_box(palette, state in ["pressed", "hover_pressed"])
		if state == "hover":
			box.bg_color = box.bg_color.lightened(0.18)
		item.add_theme_stylebox_override(state, box)
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		item.add_theme_color_override(color_name, INK)
	return item


func sparkle(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 8:
		var length := radius if i % 2 == 0 else radius * 0.32
		points.append(center + Vector2.UP.rotated(i * PI / 4) * length)
	canvas.draw_colored_polygon(points, color)


func draw_paper(canvas: Control) -> void:
	var size := canvas.size
	canvas.draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	for x in range(0, ceili(size.x), 28):
		canvas.draw_line(Vector2(x, 0), Vector2(x, size.y), Color("#E5ECE8"))
	for y in range(0, ceili(size.y), 28):
		canvas.draw_line(Vector2(0, y), Vector2(size.x, y), Color("#ECE8DC"))
	canvas.draw_line(Vector2(22, 0), Vector2(22, size.y), Color("#F2DACF"), 1.5)
	_corner(canvas, Vector2(0, size.y), Vector2(1, -1), Color("#F7DACA"))
	_corner(canvas, Vector2(size.x, 0), Vector2(-1, 1), Color("#D8EEE4"))


func _corner(canvas: CanvasItem, origin: Vector2, direction: Vector2, tint: Color) -> void:
	for i in 9:
		var start := origin + Vector2(0, 84 - 7 * i) * direction
		var end := origin + Vector2(17 + 9 * i, 0) * direction
		canvas.draw_line(start, end, tint, 4 + i % 3, true)


func draw_hud(canvas: Control, box: StyleBoxFlat, hp: int, floor_number: int) -> void:
	var size := canvas.size
	var bar := Rect2(28, 15, size.x - 56, 60)
	box.draw(canvas.get_canvas_item(), bar)
	Icons.draw(canvas, "heart", Vector2(60, 44), 27)
	canvas.draw_string(font, Vector2(84, 53), "%d/%d" % [hp, GameState.MAX_HP], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK)
	canvas.draw_line(Vector2(169, 29), Vector2(168, 60), Color("#D8D0BE"), 2, true)
	for i in GameState.relics.size():
		draw_sticker(canvas, GameState.relics[i], Vector2(200 + i * 44, 44))
	var caption := "第 %d/7 层" % floor_number
	canvas.draw_string(font, Vector2(size.x / 2 - 72, 53), caption, HORIZONTAL_ALIGNMENT_CENTER, 144, 23, INK)


func draw_sticker(canvas: CanvasItem, id: String, at: Vector2) -> void:
	canvas.draw_circle(at + Vector2(1, 2), 17, INK, true, -1, true)
	canvas.draw_circle(at, 15, Color("#FFF1CE"), true, -1, true)
	Icons.draw(canvas, id, at, 27)
