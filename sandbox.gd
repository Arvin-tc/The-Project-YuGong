extends Control

const Mountain := preload("res://mountain.gd")
const GridView := preload("res://grid_view.gd")
const INK := Color("#edf2e8")
const MUTED := Color("#9bb0ab")
const GOLD := Color("#e9bd79")
const SEA := Color("#a8dbcb")
const RED := Color("#ff907c")
const BG := Color("#101b22")
const PANEL := Color("#172831")
const LINE := Color("#30464b")
const TOOLS := ["挖除", "逐次开挖", "放置"]
const VIEWS := ["地质", "负荷", "稳定性", "重要性"]

var model := Mountain.new()
var board: GridView
var report: RichTextLabel
var stats: Label
var state: Label
var event_line: Label
var capacity_label: Label
var shock_label: Label
var legend: Label
var toggle_run: Button
var tool_buttons: Array[Button] = []
var view_buttons: Array[Button] = []
var place_type: OptionButton
var tool_mode := 0
var running := false
var elapsed := 0.0


func _ready() -> void:
	var ui_font := get_ui_font()
	var ui_theme := Theme.new()
	ui_theme.default_font = ui_font
	ui_theme.default_font_size = 15
	theme = ui_theme
	panel_at(Rect2(0, 0, 1360, 800), BG, BG, 0)
	label_at("愚公移山", Rect2(34, 20, 360, 22), 15, GOLD)
	label_at("山体结构沙盒", Rect2(33, 46, 550, 48), 37, INK)
	state = label_at("", Rect2(1005, 37, 319, 22), 16, SEA)
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stats = label_at("", Rect2(765, 66, 559, 22), 15, MUTED)
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	panel_at(Rect2(32, 111, 1296, 55), PANEL, LINE, 8)
	label_at("编辑", Rect2(47, 127, 40, 22), 14, MUTED)
	for i in TOOLS.size():
		var button := button_at(TOOLS[i], Rect2(89 + i * 82, 121, 77, 34), _set_tool.bind(i))
		tool_buttons.append(button)
	place_type = OptionButton.new()
	add_child(place_type)
	place_type.position = Vector2(338, 121)
	place_type.size = Vector2(119, 34)
	place_type.focus_mode = Control.FOCUS_NONE
	apply_button_style(place_type)
	for i in range(1, Mountain.MATERIAL_NAMES.size()):
		place_type.add_item(Mountain.MATERIAL_NAMES[i], i)
	place_type.select(Mountain.CellKind.SUPPORT - 1)
	place_type.item_selected.connect(_select_place_type)
	label_at("视图", Rect2(480, 127, 40, 22), 14, MUTED)
	for i in VIEWS.size():
		var button := button_at(VIEWS[i], Rect2(521 + i * 67, 121, 63, 34), _set_view.bind(i))
		view_buttons.append(button)
	toggle_run = button_at("运行", Rect2(1036, 121, 80, 34), _toggle_run)
	button_at("单步  N", Rect2(1124, 121, 88, 34), _step_once)
	button_at("重置  R", Rect2(1220, 121, 88, 34), _reset)

	panel_at(Rect2(32, 180, 1028, 516), PANEL, LINE, 3)
	board = GridView.new()
	board.model = model
	board.font = ui_font
	board.position = Vector2(34, 182)
	board.size = Vector2(Mountain.WIDTH, Mountain.HEIGHT) * GridView.TILE
	board.clip_contents = true
	add_child(board)
	board.cell_clicked.connect(_on_cell_clicked)

	panel_at(Rect2(1074, 180, 254, 516), PANEL, LINE, 8)
	label_at("格子检视", Rect2(1091, 196, 214, 26), 20, INK)
	report = RichTextLabel.new()
	report.position = Vector2(1091, 232)
	report.size = Vector2(220, 280)
	report.bbcode_enabled = true
	report.mouse_filter = Control.MOUSE_FILTER_IGNORE
	report.add_theme_color_override("default_color", MUTED)
	report.add_theme_constant_override("line_separation", 4)
	add_child(report)
	panel_at(Rect2(1091, 527, 219, 1), LINE, LINE, 0)
	label_at("结构参数", Rect2(1091, 537, 210, 25), 18, INK)
	capacity_label = label_at("", Rect2(1091, 568, 220, 20), 14, MUTED)
	var capacity := slider_at(Vector2(1091, 592), 0.60, 3.00, model.capacity_scale, 0.05)
	capacity.value_changed.connect(_set_capacity)
	shock_label = label_at("", Rect2(1091, 625, 220, 20), 14, MUTED)
	var shock := slider_at(Vector2(1091, 649), 0.0, 0.45, model.shock_strength, 0.01)
	shock.value_changed.connect(_set_shock)

	legend = label_at("", Rect2(34, 707, 1024, 26), 15, MUTED)
	event_line = label_at("", Rect2(34, 753, 1024, 24), 15, SEA)
	label_at("左键编辑 · 右键检视 · 空格运行 / 暂停", Rect2(1010, 753, 317, 24), 14, MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_set_tool(0)
	_set_view(0)
	_sync_parameters()
	_reset()


func get_ui_font() -> Font:
	if OS.get_name() == "macOS":
		var mac_font := FontFile.new()
		if mac_font.load_dynamic_font("/System/Library/Fonts/Supplemental/Arial Unicode.ttf") == OK:
			return mac_font
	if DisplayServer.get_name() == "headless":
		return ThemeDB.fallback_font
	var system_font := SystemFont.new()
	system_font.font_names = ["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC"]
	return system_font


func _process(delta: float) -> void:
	if not running:
		return
	elapsed += delta
	if elapsed >= 0.40:
		elapsed -= 0.40
		_step_once()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	match event.physical_keycode:
		KEY_SPACE: _toggle_run()
		KEY_N: _step_once()
		KEY_R: _reset()
		KEY_1: _set_tool(0)
		KEY_2: _set_tool(1)
		KEY_3: _set_tool(2)
		_: return
	get_viewport().set_input_as_handled()


func _on_cell_clicked(i: int, inspect: bool) -> void:
	board.selected = i
	if not inspect:
		if tool_mode == 2:
			if model.place(i, place_type.get_selected_id()):
				event_line.text = "已放置 %s，结构已重算。" % Mountain.MATERIAL_NAMES[model.material[i]]
			else:
				event_line.text = "请选择一个空格来放置材料。"
		elif Mountain.is_anchor(i):
			event_line.text = "底部基岩是固定地基。"
		elif model.excavate(i, 8 if tool_mode == 1 else 1000):
			if model.last_radius > 0:
				event_line.text = "已挖除 %s，初始扰动半径 %d 格。" % [str(Mountain.point(i)), model.last_radius]
			else:
				event_line.text = "已投入 8 点工作量，当前剩余 %d。" % model.health[i]
	_refresh()


func _step_once() -> void:
	var previous := model.material
	var removed := model.advance()
	if not removed.is_empty():
		var kinds := PackedInt32Array()
		for i in removed:
			kinds.append(previous[i])
		board.show_fall(removed, kinds)
		event_line.text = "第 %d 步坍塌 %d 格 · 累计 %d 格" % [
			model.tick, removed.size(), model.collapsed_count
		]
	elif not running:
		event_line.text = "第 %d 步 · 本步没有坍塌" % model.tick
	_refresh()


func _reset() -> void:
	running = false
	elapsed = 0.0
	model.reset()
	board.selected = Mountain.index(Mountain.ENTRY)
	board.clear_fall()
	event_line.text = "试拆右侧标出的支撑柱，再按 N 观察坍塌。也可以先右键查看它支撑了多少格。"
	_refresh()


func _toggle_run() -> void:
	running = not running
	elapsed = 0.0
	_refresh()


func _set_tool(value: int) -> void:
	tool_mode = value
	for i in tool_buttons.size():
		set_active(tool_buttons[i], i == value)


func _select_place_type(_item: int) -> void:
	_set_tool(2)


func _set_view(value: int) -> void:
	board.mode = value
	for i in view_buttons.size():
		set_active(view_buttons[i], i == value)
	match value:
		0:
			legend.text = "粉棕  松软土壤     棕  紧实土壤     浅褐  碎石层     青灰  坚硬岩层     深灰  基岩     金  支撑柱"
		1:
			legend.text = "青 → 红   承重或黏结的利用率由低到高     ·     红框  与地基失联"
		2:
			legend.text = "青  稳定     金  接近上限     红  超载     红框  与地基失联"
		3:
			legend.text = "暗 → 金   挖除后的初始扰动半径由小到大     ·     红框  与地基失联"
	board.queue_redraw()


func _set_capacity(value: float) -> void:
	model.capacity_scale = value
	model.recalculate()
	_sync_parameters()
	_refresh()


func _set_shock(value: float) -> void:
	model.shock_strength = value
	_sync_parameters()


func _sync_parameters() -> void:
	capacity_label.text = "承重与连接强度 × %.2f" % model.capacity_scale
	shock_label.text = "挖除扰动强度  %.0f%%" % (100.0 * model.shock_strength)


func _refresh() -> void:
	state.text = ("运行中" if running else "已暂停") + "   ·   第 %02d 步" % model.tick
	toggle_run.text = "暂停" if running else "运行"
	set_active(toggle_run, running)
	stats.text = "接地 %d   ·   失联 %d   ·   超载 %d   ·   坍塌 %d" % [
		model.connected_count, model.detached_count, model.overloaded_count, model.collapsed_count
	]
	board.queue_redraw()
	var i := board.selected
	if i < 0:
		report.text = "右键点击任意格子查看属性。"
		return
	var cell := Mountain.point(i)
	var kind := model.material[i]
	var lines := PackedStringArray([
		"[color=#edf2e8][b]%s[/b][/color]   (%02d, %02d)" % [Mountain.MATERIAL_NAMES[kind], cell.x, cell.y]
	])
	if kind == Mountain.CellKind.AIR:
		if i == model.last_edit and model.last_radius > 0:
			lines.append("挖除时的初始扰动半径  %d 格" % model.last_radius)
		lines.append("选「放置」可填入材料。")
	else:
		var status_color := SEA
		var status := "与地基连通"
		if Mountain.is_anchor(i):
			status = "固定地基"
		elif model.distance[i] < 0:
			status = "与地基失联"
			status_color = RED
		elif model.utilization(i) > 1.0:
			status = "结构超载"
			status_color = RED
		lines.append("[color=#%s]%s[/color]" % [status_color.to_html(false), status])
		lines.append("")
		lines.append("剩余工作量   %d / %d" % [model.health[i], Mountain.WORK[kind]])
		lines.append("重量   %.0f   ·   基础黏结   %.0f" % [Mountain.WEIGHT[kind], Mountain.BOND[kind]])
		if model.distance[i] >= 0:
			lines.append("当前负荷 / 承重   %.1f / %.1f" % [model.load[i], model.bearing(i)])
			lines.append("承重 / 连接利用率   %d%% / %d%%" % [
				roundi(model.cell_ratio[i] * 100.0), roundi(model.bond_ratio[i] * 100.0)
			])
			lines.append("支撑距离   %d 格" % model.distance[i])
		if not Mountain.is_anchor(i):
			lines.append("移除后失联   %d 格" % model.cut_off[i])
			lines.append("初始扰动半径   %d 格" % model.influence_radius(i))
	report.text = "\n".join(lines)


func panel_at(rect: Rect2, fill: Color, border: Color, radius: int) -> void:
	var panel := Panel.new()
	panel.position = rect.position
	panel.size = rect.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", style(fill, border, radius))
	add_child(panel)


func label_at(content: String, rect: Rect2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = content
	label.position = rect.position
	label.size = rect.size
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	add_child(label)
	return label


func button_at(content: String, rect: Rect2, callback: Callable) -> Button:
	var button := Button.new()
	button.text = content
	button.position = rect.position
	button.size = rect.size
	button.focus_mode = Control.FOCUS_NONE
	apply_button_style(button)
	button.pressed.connect(callback)
	add_child(button)
	return button


func apply_button_style(button: Button) -> void:
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", INK)
	button.add_theme_color_override("font_pressed_color", INK)
	button.add_theme_stylebox_override("hover", style(Color("#2a4249"), Color("#53766e"), 5))
	button.add_theme_stylebox_override("pressed", style(Color("#365252"), Color("#81ae9f"), 5))
	set_active(button, false)


func set_active(button: Button, active: bool) -> void:
	var normal := style(Color("#1d3138"), LINE, 5)
	if active:
		normal = style(Color("#365252"), Color("#81ae9f"), 5)
		button.add_theme_color_override("font_color", INK)
	else:
		button.add_theme_color_override("font_color", MUTED)
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	button.add_theme_stylebox_override("normal", normal)


func slider_at(p: Vector2, low: float, high: float, value: float, increment: float) -> HSlider:
	var slider := HSlider.new()
	slider.position = p
	slider.size = Vector2(217, 20)
	slider.focus_mode = Control.FOCUS_NONE
	slider.min_value = low
	slider.max_value = high
	slider.step = increment
	slider.value = value
	add_child(slider)
	return slider


func style(fill: Color, border: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	return box
