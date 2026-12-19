extends Control

signal leave_sandbox

const Mountain := preload("res://mountain.gd")
const GridView := preload("res://grid_view.gd")
const SEA := Color("#a8dbcb")
const RED := Color("#ff907c")
const LIVE_INTERVAL := 0.40
const DEMO_INTERVAL := 0.80
const DEMO_WARNING_TIME := 1.25
const PARAMETERS := [
	"shape_seed", "geology_seed", "peak_height", "roughness",
	"soil_depth", "gravel_level", "gravel_thickness",
	"dip_angle", "fold_amplitude", "fault_count", "fault_throw", "weak_thickness"
]
const STRUCTURE_KEYS := ["dip_angle", "fold_amplitude", "fault_count", "fault_throw", "weak_thickness"]
const COMPLEX_GEOLOGY := {
	"gravel_level": 13,
	"dip_angle": 12, "fold_amplitude": 3, "fault_count": 2,
	"fault_throw": 3, "weak_thickness": 2
}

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

@onready var model: Mountain = board.model
var damage_demo_active := false
var preview := Mountain.new()
var tool_mode := 0
var running := false
var playing_demo := false
var time_to_step := 0.0


func _enter_tree() -> void:
	theme = theme.duplicate()
	theme.default_font = get_ui_font()
	_pixel_skin()


func _pixel_skin() -> void:
	const UI := preload("res://pixel_ui.gd")
	for type in ["Button","OptionButton"]:
		theme.set_stylebox("normal",type,UI.plate(UI.TEAL,UI.TEAL_HI))
		theme.set_stylebox("hover",type,UI.plate(UI.TEAL.lightened(0.13),UI.GOLD))
		theme.set_stylebox("pressed",type,UI.plate(UI.TEAL_HI,UI.GOLD))
		theme.set_color("font_color",type,Color("#d5e2d8"))
	get_node("Toolbar/CollapseDemo").add_theme_stylebox_override("normal",UI.plate(UI.RED,Color("#d98a52")))
	var flat := StyleBoxFlat.new()
	flat.bg_color = UI.INK
	$Background.add_theme_stylebox_override("panel",flat)
	for path in ["Toolbar/Background","MountainArea/Frame","CellInspector/Frame","AssessmentPanel","TerrainPanel"]:
		get_node(path).add_theme_stylebox_override("panel",UI.plate(UI.DEEP,UI.BRONZE))


func _ready() -> void:
	if leave_sandbox.get_connections().is_empty():
		$Header/Explore.pressed.connect(func(): get_tree().change_scene_to_file("res://exploration.tscn"))
	else:
		$Header/Explore.pressed.connect(leave_sandbox.emit)
	board.hover_changed.connect(_preview_build)
	$Toolbar/DamageDemo.pressed.connect(_damage_demo)
	%Seed.value = model.terrain_seed
	%ShapeSelect.select(model.mountain_shape)
	%ShapeSelect.item_selected.connect(_select_shape)
	board.font = theme.default_font
	%Generate.pressed.connect(_generate)
	%Shuffle.pressed.connect(_shuffle)
	%TerrainToggle.toggled.connect(_show_settings)
	%AssessmentToggle.toggled.connect(_show_assessment)
	%LocateRisk.pressed.connect(_locate_risk)
	_setup_assessment()
	%Defaults.pressed.connect(_restore_defaults)
	%StructureToggle.toggled.connect(_show_structure)
	%ComplexGeology.pressed.connect(_apply_complex_geology)
	for key in PARAMETERS:
		var field: SpinBox = %Settings.get_node(key + "/Value")
		field.value = model.get(key)
		var slider := %Settings.get_node_or_null(key + "_slider") as HSlider
		if slider:
			field.share(slider)
		else:
			var button: Button = field.get_parent().get_node("Random")
			button.pressed.connect(_randomize_seed.bind(field))
		field.value_changed.connect(_change_parameter.bind(key))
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


static func get_ui_font() -> Font:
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
			var tool := place_type.get_selected_id()
			if model.place(i, tool):
				event_line.text = "已完成%s · 累计用料 木 %d  石 %d  人工 %d" % [
					place_type.get_item_text(place_type.selected), model.construction_cost.x,
					model.construction_cost.y, model.construction_cost.z]
			else:
				event_line.text = model.construction_error(i, tool)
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
	running = false
	_advance_simulation()


func _advance_simulation() -> void:
	var before := model.collapsed_count
	var moved := model.advance()
	var broken := model.collapsed_count - before
	if not moved.is_empty():
		board.show_fall(moved, model.destinations)
	if broken > 0 or not moved.is_empty():
		event_line.text = "第 %d 步 · 新破碎 %d 格 · 下落 %d 格 · 累计破碎 %d 格" % [
			model.tick, broken, moved.size(), model.collapsed_count
		]
	elif model.at_risk >= 0:
		event_line.text = _warning_text()
	elif playing_demo:
		event_line.text = "演示完成 · %d 格已破碎。右键检查碎石，左键清理。" % model.collapsed_count
		_stop_demo()
	elif not running:
		event_line.text = "第 %d 步 · 本步没有坍塌" % model.tick
	_refresh()


func _show_settings(enabled: bool) -> void:
	if enabled:
		%AssessmentToggle.button_pressed = false
	%TerrainPanel.visible = enabled
	$CellInspector.visible = not enabled and not %AssessmentPanel.visible
	%TerrainToggle.text = "格子检视" if enabled else "生成参数"


func _show_assessment(enabled: bool) -> void:
	if enabled:
		%TerrainToggle.button_pressed = false
		_update_assessment()
	%AssessmentPanel.visible = enabled
	$CellInspector.visible = not enabled and not %TerrainPanel.visible
	%AssessmentToggle.text = "格子检视" if enabled else "山体评估"


func _add_row(grid: GridContainer, values: Array, color: Color) -> void:
	for column in 3:
		var label := Label.new()
		label.text = values[column]
		label.add_theme_color_override("font_color", color)
		label.add_theme_font_size_override("font_size", 13)
		if column == 0:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			label.custom_minimum_size.x = 60
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(label)


func _setup_assessment() -> void:
	_add_row(%Metrics, ["结构与工程", "开局", "当前"], SEA)
	for title in ["稳定性", "失联 / 超载", "临界格", "峰值利用率", "可挖格数", "工作量", "折合硬岩"]:
		_add_row(%Metrics, [title, "", ""], Color("#edf2e8"))
	%Metrics.tooltip_text = "临界格的利用率为 78%～100%。峰值取接地格的承重、连接与跨度利用率最大值。\n折合硬岩按每格 60 点工作量计算，便于比较不同山体。"
	_add_row(%Materials, ["当前材料", "格数", "剩余量"], SEA)
	%Materials.tooltip_text = "剩余量为挖除该材料所需的工作点数，含部分开挖和新放置材料。"
	for kind in range(1, Mountain.MATERIAL_NAMES.size()):
		_add_row(%Materials, [Mountain.MATERIAL_NAMES[kind], "", ""], Mountain.COLORS[kind].lightened(0.4))


func _update_metrics(snapshot: Mountain.Assessment, column: int) -> void:
	var status := "稳定"
	var color := SEA
	if snapshot.unstable():
		status = "失稳"
		color = RED
	elif snapshot.near_limit > 0:
		status = "临界"
		color = Color("#e8ab61")
	var values := [
		status, "%d / %d" % [snapshot.detached, snapshot.overloaded],
		str(snapshot.near_limit), "%.1f%%" % (100.0 * snapshot.peak_ratio),
		str(snapshot.cells), str(snapshot.work),
		"%.1f 格" % (float(snapshot.work) / Mountain.WORK[Mountain.CellKind.ROCK])
	]
	for row in values.size():
		var label: Label = %Metrics.get_child((row + 1) * 3 + column)
		label.text = values[row]
		if row == 0:
			label.add_theme_color_override("font_color", color)


func _update_assessment() -> void:
	%Note.text = "全山清除口径 · 扣除固定地基" if model.demo_map else (
		"开局硬岩 %d 列 · 易挖连续 ≤ %d 列" % [model.hard_outcrops, model.longest_easy_run])
	%Note.tooltip_text = "每列只统计最上方材料。工作量 ≤ 30 计为易挖，未考虑坡度与净空。统计不含固定地基。"
	_update_metrics(model.initial_assessment, 1)
	_update_metrics(model.assessment, 2)
	for kind in range(1, Mountain.MATERIAL_NAMES.size()):
		%Materials.get_child(kind * 3 + 1).text = str(model.assessment.counts[kind])
		%Materials.get_child(kind * 3 + 2).text = str(model.assessment.work_by_kind[kind])
	%LocateRisk.disabled = model.assessment.critical_cell < 0
	%LocateRisk.text = "定位失联格" if model.detached_count else "定位最高利用率格"


func _locate_risk() -> void:
	board.selected = model.assessment.critical_cell
	%AssessmentToggle.button_pressed = false
	_set_view(2)
	_refresh()


func _show_structure(enabled: bool) -> void:
	%StructureToggle.text = "基础参数" if enabled else "地质构造"
	%Settings.get_node("Auto").visible = not enabled
	%ComplexGeology.visible = enabled
	for key in PARAMETERS:
		var slider := %Settings.get_node_or_null(key + "_slider")
		if slider:
			var show_field: bool = (key in STRUCTURE_KEYS) == enabled
			%Settings.get_node(key).visible = show_field
			slider.visible = show_field


func _apply_complex_geology() -> void:
	for key in COMPLEX_GEOLOGY:
		var field: SpinBox = %Settings.get_node(key + "/Value")
		field.set_value_no_signal(COMPLEX_GEOLOGY[key])
		model.set(key, int(field.value))
	_generate()


func _randomize_seed(field: SpinBox) -> void:
	field.value = randi_range(1, 999999)


func _change_parameter(value: float, key: String) -> void:
	model.set(key, int(value))
	_generate()


func _select_shape(index: int) -> void:
	model.mountain_shape = index
	_generate()


func _restore_defaults() -> void:
	var defaults := Mountain.new()
	model.mountain_shape = defaults.mountain_shape
	%ShapeSelect.select(model.mountain_shape)
	for key in PARAMETERS:
		var field: SpinBox = %Settings.get_node(key + "/Value")
		field.set_value_no_signal(defaults.get(key))
		model.set(key, defaults.get(key))
	_generate()


func _generate() -> void:
	model.terrain_seed = int(%Seed.value)
	model.demo_map = false
	_set_view(0)
	_reset()


func _shuffle() -> void:
	%Seed.value = randi_range(1, 999999)
	_generate()


func _reset() -> void:
	damage_demo_active = false
	running = false
	playing_demo = false
	time_to_step = 0.0
	model.reset()
	board.selected = Mountain.index(Mountain.ENTRY) if model.demo_map else -1
	board.reset_fall()
	event_line.text = "点击「演示坍塌」观看右侧岩台掉落。也可以手动拆柱，再按 N 单步推进。"
	if not model.demo_map:
		%Resolved.text = "山形 %d   地层 %d" % [
			model.resolved_seed("shape", model.shape_seed),
			model.resolved_seed("geology", model.geology_seed)
		]
		event_line.text = "种子 %d · 地表硬岩 %d 列 · 陡坎 %d 处 · 易挖地表最长连续 %d 列" % [
			model.terrain_seed, model.hard_outcrops, model.cliff_count, model.longest_easy_run]
		if model.initial_assessment.unstable():
			event_line.text = "种子 %d · 开局失稳，运行后可能坍塌。打开「山体评估」定位风险格。" % model.terrain_seed
	_refresh()


func _prepare_demo() -> void:
	%AssessmentToggle.button_pressed = false
	%TerrainToggle.button_pressed = false
	model.demo_map = true
	capacity.set_value_no_signal(Mountain.DEFAULT_CAPACITY)
	shock.set_value_no_signal(Mountain.DEFAULT_SHOCK)
	model.capacity_scale = capacity.value
	model.shock_strength = shock.value
	_sync_parameters()
	_reset()
	_set_tool(0)
	_set_view(2)


func _damage_demo() -> void:
	_prepare_demo()
	var base := Mountain.index(Vector2i(54, 30))
	for x in [0, 8]:
		model.place(base + x, Mountain.CellKind.SUPPORT)
	for x in 9:
		model.place(base - Mountain.WIDTH + x, Mountain.CellKind.ROCK)
	board.selected = base - Mountain.WIDTH + 4
	place_type.select(place_type.get_item_index(Mountain.CellKind.SUPPORT))
	_set_tool(2)
	damage_demo_active = true
	model.construction_cost = Vector3i.ZERO
	_refresh()


func _start_demo() -> void:
	_prepare_demo()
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
	_preview_build()


func _preview_build() -> void:
	board.footprint.clear()
	board.changes.clear()
	board.preview_valid = false
	board.queue_redraw()
	var i := board.hovered
	var tool := place_type.get_selected_id()
	if tool_mode != 2 or not Mountain.COSTS.has(tool):
		_view_legend(board.mode)
		return
	var cost: Vector3i = Mountain.COSTS[tool]
	var prefix := "%s · 木 %d  石 %d  人工 %d   " % [
		place_type.get_item_text(place_type.selected), cost.x, cost.y, cost.z]
	if i < 0:
		if damage_demo_active and tool == Mountain.CellKind.SUPPORT and model.straining > 0:
			legend.text = prefix + "按 N 观察裂纹，破碎前左键点击 (58, 30) 补柱。"
		elif tool == Mountain.REINFORCE:
			legend.text = prefix + "点选岩层，修复 40 点损伤，安全跨度增加 2 格，每格限一次。"
		else:
			legend.text = prefix + "移动到施工点预览，梁和支撑架请对准梁中心。"
		return
	var error := model.construction_error(i, tool)
	board.preview_valid = error.is_empty()
	if not board.preview_valid:
		board.footprint.append(i)
		legend.text = prefix + error
		return
	board.footprint = model.footprint(i, tool)
	model.preview_into(preview, i, tool)
	var before := 0.0
	var after := 0.0
	for j in Mountain.COUNT - Mountain.WIDTH:
		if model.material[j] == Mountain.CellKind.AIR:
			continue
		var old := model.utilization(j)
		var next := preview.utilization(j)
		if absf(old - next) < 0.005 and model.distance[j] >= 0:
			continue
		if model.distance[j] < 0 and preview.distance[j] < 0:
			continue
		before = maxf(before, old)
		after = maxf(after, next)
		board.changes[j] = Color("#68ffd8") if next < old or model.distance[j] < 0 else RED
	if board.changes.is_empty():
		legend.text = prefix + "周围受力无明显变化 · 施工后危险格 %d" % preview.straining
		return
	legend.text = prefix + "受影响格峰值 %.0f%% → %.0f%%   危险格 %d → %d   绿框减压  红框增压" % [
		before * 100, after * 100, model.straining, preview.straining]


func _select_place_type(_item: int) -> void:
	_set_tool(2)


func _set_view(value: int) -> void:
	board.mode = value
	for i in view_buttons.size():
		set_active(view_buttons[i], i == value)
	_preview_build()


func _view_legend(value: int) -> void:
	match value:
		0:
			legend.text = "粉棕  松软土   棕  紧实土   浅褐  碎石   青灰  硬岩   深灰  基岩   橙  断层破碎带   紫  软弱夹层   金  支撑柱"
		1:
			legend.text = "青 → 红   承重、黏结或跨度风险升高   ·   右键查看主要传力路径     ·     红框  与地基失联"
		2:
			legend.text = "青  稳定    金  接近上限    红  超载    紫  严重受损且超载    黑纹  永久损伤    红框  失联"
		3:
			legend.text = "暗 → 金   挖除后的初始扰动半径由小到大     ·     红框  与地基失联"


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


func _warning_text() -> String:
	var i := model.at_risk
	var steps := model.steps_to_failure(i)
	var timing := "下步破碎" if steps == 1 else "按当前速率约 %d 步后破碎" % steps
	return "危险 %s · 损伤 %.0f%% · %s · 空格暂停，N 单步" % [
		str(Mountain.point(i)), model.damage[i], timing
	]


func _refresh() -> void:
	if model.at_risk >= 0 and not playing_demo:
		event_line.text = _warning_text()
	elif model.at_risk < 0 and event_line.text.begins_with("危险 "):
		event_line.text = "当前无新增损伤，已有裂纹保留。"
	if %AssessmentPanel.visible:
		_update_assessment()
	var run_status := "已暂停"
	if playing_demo:
		run_status = "演示中"
	elif running:
		run_status = "运行中"
	state.text = run_status + "   ·   第 %02d 步" % model.tick
	toggle_run.text = "暂停" if running else "运行"
	set_active(toggle_run, running)
	stats.text = "接地 %d  ·  失联 %d  ·  超载 %d  ·  破碎 %d  ·  现存 %.0f  ·  清运 %.0f" % [
		model.connected_count, model.detached_count, model.overloaded_count, model.collapsed_count, model.current_mass, model.cleared_mass
	]
	_preview_build()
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
		var status := "已加固" if model.reinforced[i] else "与地基连通"
		if Mountain.is_anchor(i):
			status = "固定地基"
		elif model.distance[i] < 0:
			status = "与地基失联"
			status_color = RED
		elif model.utilization(i) > 1.0:
			status = "受压超载"
			if model.span_ratio[i] > 1.0:
				status = "顶板跨度过大"
			elif model.bond_ratio[i] > model.cell_ratio[i]:
				status = "岩层连接超载"
			status_color = RED
		lines.append("[color=#%s]%s[/color]" % [status_color.to_html(false), status])
		if not Mountain.is_anchor(i) and kind != Mountain.CellKind.RUBBLE:
			lines.append("损伤 %.1f%% · 扰动 %.1f%%" % [model.damage[i], model.shock[i] * 100])
			var rate := model.damage_step(i)
			if rate > 0:
				lines.append("每步 +%.1f · 约剩 %d 步" % [minf(rate, 100.0 - model.damage[i]), model.steps_to_failure(i)])
		lines.append("剩余工作量   %d / %d" % [model.health[i], Mountain.WORK[kind]])
		if kind == Mountain.CellKind.RUBBLE:
			lines.append("碎石状态   压实" if model.compacted[i] else "碎石状态   松散")
		lines.append("硬度 %d · 重量 %.0f · 黏结 %.0f" % [Mountain.HARDNESS[kind], model.mass[i], Mountain.BOND[kind]])
		if model.distance[i] >= 0:
			lines.append("当前负荷 / 承重   %.1f / %.1f" % [model.cell_load[i], model.bearing(i)])
			lines.append("承重 / 连接利用率   %d%% / %d%%" % [
				roundi(model.cell_ratio[i] * 100.0), roundi(model.bond_ratio[i] * 100.0)
			])
			if model.roof_span[i] > 0:
				lines.append("跨度 %d 格 · 利用率 %.0f%%" % [model.roof_span[i], model.span_ratio[i] * 100])
			lines.append("支撑距离   %d 格" % model.distance[i])
		if not Mountain.is_anchor(i):
			lines.append("移除后失联   %d 格" % model.cut_off[i])
			lines.append("初始扰动半径   %d 格" % model.influence_radius(i))
	report.text = "\n".join(lines)


func set_active(button: Button, active: bool) -> void:
	button.set_pressed_no_signal(active)
