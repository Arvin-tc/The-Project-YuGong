@tool
extends Control

signal cell_clicked(index: int, inspect: bool)

const Mountain := preload("res://mountain.gd")
const TILE := 16
const EARTH_DARK := Color("#182c34")
const ALERT := Color("#ee785e")
const AMBER := Color("#e8ab61")
const SELECT := Color("#e7f1ea")
const MAX_FALL_TIME := 0.62

var model: Mountain
var mode := 0
var hovered := -1
var selected := -1
var font: Font
var falling := PackedInt32Array()
var falling_kinds := PackedInt32Array()
var collapsed_cells: Dictionary[int, bool] = {}
var fall_time := 0.0


func _ready() -> void:
	set_process(false)
	if Engine.is_editor_hint():
		model = Mountain.new()
		font = get_theme_default_font()
		queue_redraw()
	else:
		mouse_exited.connect(_clear_hover)


func _clear_hover() -> void:
	hovered = -1
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if event is InputEventMouseMotion:
		var p := Vector2i((event.position / TILE).floor())
		hovered = Mountain.index(p)
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		var p := Vector2i((event.position / TILE).floor())
		var i := Mountain.index(p)
		if i >= 0 and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			cell_clicked.emit(i, event.button_index == MOUSE_BUTTON_RIGHT)
			accept_event()


func show_fall(indices: PackedInt32Array, kinds: PackedInt32Array) -> void:
	if indices.is_empty():
		return
	falling = indices
	falling_kinds = kinds
	for i in indices:
		collapsed_cells[i] = true
	fall_time = 0.0
	set_process(true)
	queue_redraw()


func reset_fall() -> void:
	collapsed_cells.clear()
	_finish_fall()


func _finish_fall() -> void:
	falling.clear()
	falling_kinds.clear()
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	fall_time += delta
	if fall_time >= MAX_FALL_TIME:
		_finish_fall()
	queue_redraw()


func _draw() -> void:
	if model == null:
		return
	draw_grid()
	for i in collapsed_cells:
		if model.material[i] == Mountain.CellKind.AIR:
			var p := Vector2(Mountain.point(i)) * TILE
			draw_line(p + Vector2(3, 12), p + Vector2(12, 3), Color("#89564f"))
	for i in Mountain.COUNT:
		var kind := model.material[i]
		if kind == Mountain.CellKind.AIR:
			continue
		var p := Vector2(Mountain.point(i)) * TILE
		var color := tile_color(i, kind)
		draw_rect(Rect2(p, Vector2.ONE * (TILE - 1)), color)
		if kind == Mountain.CellKind.SUPPORT:
			draw_rect(Rect2(p + Vector2(5, 2), Vector2(6, 12)), color.lightened(0.22))
			draw_line(p + Vector2(2, 2), p + Vector2(12, 2), color.lightened(0.30))
		elif Mountain.is_anchor(i):
			draw_line(p + Vector2(3, 12), p + Vector2(12, 3), color.lightened(0.11))
		elif mode == 0 and i % 3 != 0:
			draw_rect(Rect2(p + Vector2(2 + i % 4, 3 + i % 6), Vector2(4, 1)), color.lightened(0.16))
		if model.distance[i] < 0:
			draw_rect(Rect2(p, Vector2.ONE * (TILE - 1)), ALERT, false, 1)
		if model.health[i] < Mountain.WORK[kind]:
			var remaining := float(model.health[i]) / Mountain.WORK[kind]
			draw_rect(Rect2(p + Vector2(2, 12), Vector2(11, 2)), EARTH_DARK)
			draw_rect(Rect2(p + Vector2(2, 12), Vector2(11 * remaining, 2)), AMBER)
	draw_demo_marker()
	if model.last_radius > 0:
		draw_disturbance_outline()
	if selected >= 0:
		var p := Vector2(Mountain.point(selected)) * TILE
		draw_rect(Rect2(p, Vector2.ONE * TILE), SELECT, false, 2)
	if hovered >= 0 and hovered != selected:
		var p := Vector2(Mountain.point(hovered)) * TILE
		draw_rect(Rect2(p, Vector2.ONE * TILE), Color(0.80, 0.92, 0.91, 0.62), false)
	draw_falling()


func draw_grid() -> void:
	var world_size := Vector2(Mountain.WIDTH, Mountain.HEIGHT) * TILE
	draw_rect(Rect2(Vector2.ZERO, world_size), Color("#142630"))
	for y in range(0, Mountain.HEIGHT, 4):
		for x in range(0, Mountain.WIDTH, 4):
			var p := Vector2(x, y) * TILE
			draw_line(p, p + Vector2(5, 0), Color("#2c4249"))
			draw_line(p, p + Vector2(0, 5), Color("#2c4249"))
	for x in range(8, Mountain.WIDTH, 8):
		draw_string(font, Vector2(x * TILE + 3, 17), str(x), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#74908d"))


func tile_color(i: int, kind: int) -> Color:
	if model.distance[i] < 0:
		return Color("#a44943")
	var ratio := model.utilization(i)
	if mode == 1:
		return Color("#3a807a").lerp(ALERT, clampf(ratio, 0.0, 1.0))
	if mode == 2:
		if Mountain.is_anchor(i):
			return Mountain.COLORS[kind]
		if ratio > 1.0:
			return ALERT
		if ratio >= 0.78:
			return AMBER
		return Color("#4c8275")
	if mode == 3:
		var importance := float(model.influence_radius(i)) / 8.0
		return Color("#314f54").lerp(Color("#f0c179"), importance)
	if kind == Mountain.CellKind.SUPPORT or Mountain.is_anchor(i):
		return Mountain.COLORS[kind]
	var variation := float((i * 23 + Mountain.point(i).y * 7) % 7) * 0.014
	return Mountain.COLORS[kind].darkened(variation)


func draw_demo_marker() -> void:
	var marker := Mountain.index(Mountain.ENTRY)
	if model.material[marker] != Mountain.CellKind.SUPPORT:
		return
	var p := Vector2(Mountain.ENTRY) * TILE
	draw_rect(Rect2(p + Vector2.ONE, Vector2.ONE * (TILE - 2)), AMBER, false, 2)
	draw_line(p + Vector2(17, 8), p + Vector2(37, 8), AMBER)
	draw_string(font, p + Vector2(42, 12), "拆这里", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, AMBER)


func draw_disturbance_outline() -> void:
	var center := Vector2(Mountain.point(model.last_edit)) * TILE + Vector2.ONE * (TILE / 2.0)
	var radius := (model.last_radius + 0.5) * TILE
	draw_polyline(PackedVector2Array([
		center + Vector2(0, -radius), center + Vector2(radius, 0),
		center + Vector2(0, radius), center + Vector2(-radius, 0),
		center + Vector2(0, -radius)
	]), Color(0.95, 0.73, 0.43, 0.57), 1.5, true)


func draw_falling() -> void:
	var t := fall_time / MAX_FALL_TIME
	for j in falling.size():
		var drift := (falling[j] % 5 - 2) * 5.0 * t
		var p := Vector2(Mountain.point(falling[j])) * TILE + Vector2(drift, 85.0 * t * t)
		var opacity := 1.0 - smoothstep(0.55, 1.0, t)
		var color: Color = Mountain.COLORS[falling_kinds[j]].lerp(AMBER, 0.58)
		color.a = opacity
		draw_rect(Rect2(p + Vector2(2, 2), Vector2(11, 10)), color)
		draw_rect(Rect2(p + Vector2(2, 2), Vector2(11, 10)), Color(1.0, 0.83, 0.58, opacity), false)
