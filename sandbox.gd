extends Control

const Mountain := preload("res://mountain.gd")
const GridView := preload("res://grid_view.gd")
const SEA := Color("#a8dbcb")
const RED := Color("#ff907c")
const LIVE_INTERVAL := 0.40
const DEMO_INTERVAL := 0.80
const DEMO_WARNING_TIME := 1.25

@onready var board: GridView = %MountainGrid
@onready var report: RichTextLabel = %Report
@onready var stats: Label = %Stats
@onready var state: Label = %State
@onready var event_line: Label = %EventLine
@onready var capacity_label: Label = %CapacityLabel
@onready var shock_label: Label = %ShockLabel
@onready var legend: Label = %Legend
@onready var toggle_run: Button = %ToggleRun
@onready var place_type: OptionButton = %PlaceType
@onready var capacity: HSlider = %Capacity
@onready var shock: HSlider = %Shock
@onready var tool_buttons: Array[Button] = [%Dig, %Chip, %Place]
@onready var view_buttons: Array[Button] = [%Geology, %Load, %Stability, %Importance]

var model := Mountain.new()
var tool_mode := 0
var running := false
var playing_demo := false
var time_to_step := 0.0


func _enter_tree() -> void:
	theme = theme.duplicate()
	theme.default_font = get_ui_font()


func _ready() -> void:
	board.model = model
	board.font = theme.default_font
	%Generate.pressed.connect(_generate)
	%Shuffle.pressed.connect(_shuffle)
	for i in tool_buttons.size():
		tool_buttons[i].pressed.connect(_set_tool.bind(i))
	for i in view_buttons.size():
		view_buttons[i].pressed.connect(_set_view.bind(i))
	model.capacity_scale = capacity.value
	model.shock_strength = shock.value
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
	time_to_step -= delta
	if time_to_step > 0.0:
		return
	time_to_step = DEMO_INTERVAL if playing_demo else LIVE_INTERVAL
	_advance_simulation()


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
		_stop_demo()
		if tool_mode == 2:
			if model.place(i, place_type.get_selected_id()):
				event_line.text = "已放置 %s，结构已重算。" % Mountain.MATERIAL_NAMES[model.material[i]]
			else:
				event_line.text = "请选择一个空格来放置材料。"
		elif Mountain.is_anchor(i):
			event_line.text = "底部基岩是固定地基。"
		elif model.excavate(i, 8 if tool_mode == 1 else 1000):
			if model.last_radius > 0 and model.detached_count > 0 and not running:
				event_line.text = "%d 格已失联 · 点击「单步」或按 N，让岩块开始坍塌。" % model.detached_count
			elif model.last_radius > 0:
				event_line.text = "已挖除 %s，初始扰动半径 %d 格。" % [str(Mountain.point(i)), model.last_radius]
			else:
				event_line.text = "已投入 8 点工作量，当前剩余 %d。" % model.health[i]
	_refresh()


func _step_once() -> void:
	_stop_demo()
	_advance_simulation()


func _advance_simulation() -> void:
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
	if playing_demo and model.detached_count == 0 and model.overloaded_count == 0:
		event_line.text = "演示完成 · 岩台坍塌 %d 格。按 R 重置，或再次点击「演示坍塌」。" % model.collapsed_count
		_stop_demo()
	elif removed.is_empty() and not running:
		event_line.text = "第 %d 步 · 本步没有坍塌" % model.tick
	_refresh()


func _generate() -> void:
	model.terrain_seed = int(%Seed.value)
	model.demo_map = false
	_set_view(0)
	_reset()


func _shuffle() -> void:
	%Seed.value = randi_range(1, 999999)
	_generate()


func _reset() -> void:
	running = false
	playing_demo = false
	time_to_step = 0.0
	model.reset()
	board.selected = Mountain.index(Mountain.ENTRY) if model.demo_map else -1
	board.reset_fall()
	event_line.text = "点击「演示坍塌」观看右侧岩台掉落。也可以手动拆柱，再按 N 单步推进。"
	if not model.demo_map:
		event_line.text = "山体种子 %d · 左键开挖，右键查看岩层。" % model.terrain_seed
	_refresh()


func _start_demo() -> void:
	model.demo_map = true
	capacity.set_value_no_signal(Mountain.DEFAULT_CAPACITY)
	shock.set_value_no_signal(Mountain.DEFAULT_SHOCK)
	model.capacity_scale = capacity.value
	model.shock_strength = shock.value
	_sync_parameters()
	_reset()
	_set_tool(0)
	_set_view(2)
	model.excavate(Mountain.index(Mountain.ENTRY), Mountain.WORK[Mountain.CellKind.SUPPORT])
	playing_demo = true
	running = true
	time_to_step = DEMO_WARNING_TIME
	event_line.text = "独柱已拆除 · 右侧 %d 格失联标红，随后会分批坍塌。" % model.detached_count
	_refresh()


func _stop_demo() -> void:
	if playing_demo:
		running = false
		playing_demo = false


func _toggle_run() -> void:
	running = not running
	playing_demo = false
	time_to_step = LIVE_INTERVAL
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
	_stop_demo()
	model.capacity_scale = value
	model.recalculate()
	_sync_parameters()
	_refresh()


func _set_shock(value: float) -> void:
	_stop_demo()
	model.shock_strength = value
	_sync_parameters()
	_refresh()


func _sync_parameters() -> void:
	capacity_label.text = "承重与连接强度 × %.2f" % model.capacity_scale
	shock_label.text = "挖除扰动强度  %.0f%%" % (100.0 * model.shock_strength)


func _refresh() -> void:
	var run_status := "已暂停"
	if playing_demo:
		run_status = "演示中"
	elif running:
		run_status = "运行中"
	state.text = run_status + "   ·   第 %02d 步" % model.tick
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
			lines.append("当前负荷 / 承重   %.1f / %.1f" % [model.cell_load[i], model.bearing(i)])
			lines.append("承重 / 连接利用率   %d%% / %d%%" % [
				roundi(model.cell_ratio[i] * 100.0), roundi(model.bond_ratio[i] * 100.0)
			])
			lines.append("支撑距离   %d 格" % model.distance[i])
		if not Mountain.is_anchor(i):
			lines.append("移除后失联   %d 格" % model.cut_off[i])
			lines.append("初始扰动半径   %d 格" % model.influence_radius(i))
	report.text = "\n".join(lines)


func set_active(button: Button, active: bool) -> void:
	button.set_pressed_no_signal(active)
