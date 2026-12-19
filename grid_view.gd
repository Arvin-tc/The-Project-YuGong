@tool
extends Control

signal hover_changed
signal cell_clicked(index: int, inspect: bool)

const Mountain := preload("res://mountain.gd")
const UI := preload("res://pixel_ui.gd")
const TILE := 16
const EARTH_DARK := Color("#182c34")
const ALERT := Color("#ee785e")
const AMBER := Color("#e8ab61")
const SELECT := Color("#e7f1ea")
const MAX_FALL_TIME := 0.32

var model := Mountain.new()

@export_group("山体生成 · V1.9")
@export_enum("单峰", "双峰", "平顶山", "非对称山") var mountain_shape: int = Mountain.Shape.SINGLE:
	set(value):
		mountain_shape = value
		model.mountain_shape = value
		_preview_terrain()

@export_range(0, 999999, 1) var terrain_seed: int = 1:
	set(value):
		terrain_seed = value
		model.terrain_seed = value
		_preview_terrain()
@export_range(0, 999999, 1) var shape_seed: int = 0:
	set(value):
		shape_seed = value
		model.shape_seed = value
		_preview_terrain()
@export_range(0, 999999, 1) var geology_seed: int = 0:
	set(value):
		geology_seed = value
		model.geology_seed = value
		_preview_terrain()
@export_range(0, 29, 1) var peak_height: int = 0:
	set(value):
		peak_height = value
		model.peak_height = value
		_preview_terrain()
@export_range(0, 9, 1) var roughness: int = 5:
	set(value):
		roughness = value
		model.roughness = value
		_preview_terrain()
@export_range(1, 6, 1) var soil_depth: int = 3:
	set(value):
		soil_depth = value
		model.soil_depth = value
		_preview_terrain()
@export_range(7, 26, 1) var gravel_level: int = 18:
	set(value):
		gravel_level = value
		model.gravel_level = value
		_preview_terrain()
@export_range(0, 5, 1) var gravel_thickness: int = 2:
	set(value):
		gravel_thickness = value
		model.gravel_thickness = value
		_preview_terrain()
@export_group("地质构造")
## 倾角 (°)
@export_range(-30, 30, 1) var dip_angle: int = 0:
	set(value):
		dip_angle = value
		model.dip_angle = value
		_preview_terrain()
## 褶皱振幅
@export_range(0, 6, 1) var fold_amplitude: int = 0:
	set(value):
		fold_amplitude = value
		model.fold_amplitude = value
		_preview_terrain()
## 断层数量
@export_range(0, 3, 1) var fault_count: int = 0:
	set(value):
		fault_count = value
		model.fault_count = value
		_preview_terrain()
## 断层落差
@export_range(0, 6, 1) var fault_throw: int = 0:
	set(value):
		fault_throw = value
		model.fault_throw = value
		_preview_terrain()
## 夹层厚度
@export_range(0, 3, 1) var weak_thickness: int = 0:
	set(value):
		weak_thickness = value
		model.weak_thickness = value
		_preview_terrain()
@export_group("")
var mode := 0
var hovered := -1
var footprint := PackedInt32Array()
var changes: Dictionary[int, Color] = {}
var preview_valid := false
var selected := -1
var font: Font
var falling := PackedInt32Array()
var landing_cells := PackedInt32Array()
var collapsed_cells: Dictionary[int, bool] = {}
var fall_time := 0.0


func _preview_terrain() -> void:
	if Engine.is_editor_hint() and is_node_ready():
		model.reset()
		queue_redraw()


func _ready() -> void:
	set_process(false)
	model.reset()
	if Engine.is_editor_hint():
		font = get_theme_default_font()
		queue_redraw()
	else:
		mouse_exited.connect(_clear_hover)


func _clear_hover() -> void:
	hovered = -1
	hover_changed.emit()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if event is InputEventMouseMotion:
		var p := Vector2i((event.position / TILE).floor())
		var next := Mountain.index(p)
		if hovered == next:
			return
		hovered = next
		hover_changed.emit()
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		var p := Vector2i((event.position / TILE).floor())
		var i := Mountain.index(p)
		if i >= 0 and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			cell_clicked.emit(i, event.button_index == MOUSE_BUTTON_RIGHT)
			accept_event()


func show_fall(indices: PackedInt32Array, targets: PackedInt32Array) -> void:
	if indices.is_empty():
		return
	falling = indices
	landing_cells = targets.duplicate()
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
	landing_cells.clear()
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
		if kind == Mountain.CellKind.AIR or i in landing_cells:
			continue
		var p := Vector2(Mountain.point(i)) * TILE
		var color := tile_color(i, kind)
		draw_texture_rect(UI.block(), Rect2(p, Vector2.ONE * TILE), false, color.lightened(0.08))
		if kind == Mountain.CellKind.RUBBLE:
			draw_circle(p + Vector2(5, 9), 3, color.darkened(0.35))
			draw_circle(p + Vector2(10, 5), 2, color.lightened(0.35))
		elif kind == Mountain.CellKind.STONE_POST:
			for row in 3:
				draw_rect(Rect2(p + Vector2(2, row * 5), Vector2(11, 4)), color.lightened(0.32))
		elif kind == Mountain.CellKind.BEAM:
			draw_rect(Rect2(p + Vector2(0, 4), Vector2(16, 7)), color.lightened(0.32))
			draw_circle(p + Vector2(8, 7), 1.6, EARTH_DARK)
		elif kind == Mountain.CellKind.SUPPORT:
			draw_rect(Rect2(p + Vector2(5, 2), Vector2(6, 12)), color.lightened(0.22))
			draw_line(p + Vector2(2, 2), p + Vector2(12, 2), color.lightened(0.30))
		elif Mountain.is_anchor(i):
			draw_line(p + Vector2(3, 12), p + Vector2(12, 3), color.lightened(0.11))
		elif mode == 0 and i % 3 != 0:
			draw_rect(Rect2(p + Vector2(2 + i % 4, 3 + i % 6), Vector2(4, 1)), color.lightened(0.16))
		if model.reinforced[i]:
			draw_rect(Rect2(p + Vector2(1, 1), Vector2(13, 13)), Color("#87fff4"), false, 2)
		if model.damage[i] > 0.0:
			var ink := Color("#301e26")
			draw_line(p + Vector2(9, 0), p + Vector2(6, 6), ink, 1.5)
			if model.damage[i] >= 30.0:
				draw_line(p + Vector2(6, 6), p + Vector2(10, 8), ink, 2)
				draw_line(p + Vector2(6, 6), p + Vector2(2, 8), ink, 1)
			if model.damage[i] >= 70.0:
				draw_line(p + Vector2(10, 8), p + Vector2(6, 14), ink, 2)
				draw_line(p + Vector2(10, 8), p + Vector2(14, 5), ink, 1)
		if model.distance[i] < 0:
			draw_rect(Rect2(p, Vector2.ONE * (TILE - 1)), ALERT, false, 1)
		if model.health[i] < Mountain.WORK[kind]:
			var remaining := float(model.health[i]) / Mountain.WORK[kind]
			draw_rect(Rect2(p + Vector2(2, 12), Vector2(11, 2)), EARTH_DARK)
			draw_rect(Rect2(p + Vector2(2, 12), Vector2(11 * remaining, 2)), AMBER)
	if mode == 1 and selected >= 0:
		var source := selected
		while model.main_receiver[source] >= 0:
			var target := model.main_receiver[source]
			var a := (Vector2(Mountain.point(source)) + Vector2.ONE * 0.5) * TILE
			var b := (Vector2(Mountain.point(target)) + Vector2.ONE * 0.5) * TILE
			draw_line(a, b, SELECT, 2.0)
			draw_circle(b, 2.5, SELECT)
			source = target
	if mode == 0 and not model.demo_map:
		_draw_surface()
	draw_demo_marker()
	if model.last_radius > 0:
		draw_disturbance_outline()
	if selected >= 0:
		var p := Vector2(Mountain.point(selected)) * TILE
		draw_rect(Rect2(p, Vector2.ONE * TILE), SELECT, false, 2)
	if hovered >= 0 and hovered != selected:
		var p := Vector2(Mountain.point(hovered)) * TILE
		draw_rect(Rect2(p, Vector2.ONE * TILE), Color(0.80, 0.92, 0.91, 0.62), false)
	for i in changes:
		draw_rect(Rect2(Vector2(Mountain.point(i)) * TILE, Vector2.ONE * 15), changes[i], false, 2)
	for i in footprint:
		var rect := Rect2(Vector2(Mountain.point(i)) * TILE, Vector2.ONE * 15)
		var tint := SELECT if preview_valid else ALERT
		draw_rect(rect, Color(tint, 0.35))
		draw_rect(rect, tint, false, 2)
	draw_falling()


# Mark only the skyline, never a buried tunnel. Keep stress views unmodified.
func _draw_surface() -> void:
	for x in Mountain.WIDTH:
		var i := x
		while model.material[i] == Mountain.CellKind.AIR:
			i += Mountain.WIDTH
		if Mountain.is_anchor(i) or i in landing_cells:
			continue
		var p := Vector2(Mountain.point(i)) * TILE
		match model.material[i]:
			Mountain.CellKind.ROCK, Mountain.CellKind.BEDROCK:
				draw_line(p + Vector2(1, 1), p + Vector2(14, 1), Color("#b1d0c6"), 2)
				draw_line(p + Vector2(9, 2), p + Vector2(6, 6), EARTH_DARK, 1)
			Mountain.CellKind.GRAVEL:
				for j in 3:
					draw_rect(Rect2(p + Vector2(2 + 4 * j, 2 + (x + j) % 3), Vector2(3, 2)), Color("#e2c7a0"))
			Mountain.CellKind.SOFT:
				draw_line(p + Vector2(0, 1), p + Vector2(15, 1), Color("#97ac6a"), 2)


func draw_grid() -> void:
	var world_size := Vector2(Mountain.WIDTH, Mountain.HEIGHT) * TILE
	draw_rect(Rect2(Vector2.ZERO, world_size), Color("#12282b"))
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
		if ratio > 1.0 and model.damage[i] >= 70.0:
			return Color("#cf69de")
		if ratio > 1.0:
			return ALERT
		if ratio >= Mountain.WARNING_RATIO:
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
		var start := Vector2(Mountain.point(falling[j]))
		var target := Vector2(Mountain.point(landing_cells[j]))
		var p := start.lerp(target, t * t) * TILE
		var opacity := 1.0
		var color: Color = Mountain.COLORS[Mountain.CellKind.RUBBLE]
		color.a = opacity
		draw_rect(Rect2(p + Vector2(2, 2), Vector2(11, 10)), color)
		draw_rect(Rect2(p + Vector2(2, 2), Vector2(11, 10)), Color(1.0, 0.83, 0.58, opacity), false)
