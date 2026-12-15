extends Control

const F = preload("res://field_orders.gd")
const M = F.M
const E = F.E
const S = F.State
const JADE := Color("#86d8c2")
const GOLD := Color("#ffd08c")
const TEXT := Color("#e5ede3")
const MUTED := Color("#a0b6b9")
const BASE := Color("#101b21")
const MAP := Vector2(72, 105)
const TILE := 19
signal back_to_village
var game := F.new()
var font: Font
var direct: Control
var tools := Control.new()
var book := Panel.new()
var page := RichTextLabel.new()
var index := 0
var orders: Array[Button] = []
var echo_btn: Button
var survey: Button
var plan_btn: Button
var speed_btn: Button
var pause_btn: Button
var log_btn: Button
var reset_btn: Button
var fast: Button
var skipping := false
var speed := 1
var paused := false
var hover := -1


func _ready() -> void:
	font = preload("res://sandbox.gd").get_ui_font()
	add_child(tools)
	tools.mouse_filter = Control.MOUSE_FILTER_IGNORE
	survey = _button(tools, "山前探查", 471, 32, 108, _survey)
	plan_btn = _button(tools, "常规", 588, 32, 91, _plan)
	speed_btn = _button(tools, "1×", 688, 32, 59, _speed)
	pause_btn = _button(tools, "暂停", 756, 32, 75, _pause)
	log_btn = _button(tools, "探索日志", 840, 32, 114, _log)
	reset_btn = _button(tools, "换山", 963, 32, 106, _reset)
	_button(tools, "练习场", 1083, 32, 92, _switch)
	if game.village:
		_button(tools, "回村经营", 1186, 32, 115, func(): back_to_village.emit())
	for k in 4:
		var d: Vector2i = [Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT][k]
		orders.append(_button(tools, ["向东推进", "向上探查", "向下探查", "向西探查"][k], 72 + 104*k, 754, 96, _send.bind(d)))
	echo_btn = _button(tools, "循声探查", 488, 754, 103, _echo)
	fast = _button(tools, "等到下条消息  F", 811, 754, 176, _skip)
	_setup_book()
	_sync()


func _button(parent: Control, title: String, x: int, y: int, width: int, action: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.position = Vector2(x,y)
	b.size = Vector2(width,40)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", GOLD if x == 471 else TEXT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#294149")
	style.set_corner_radius_all(6)
	b.add_theme_stylebox_override("normal", style)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _setup_book() -> void:
	add_child(book)
	book.position = Vector2(325,132)
	book.size = Vector2(710,527)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#1b3037")
	style.set_border_width_all(2)
	style.border_color = JADE
	style.set_corner_radius_all(10)
	book.add_theme_stylebox_override("panel", style)
	page.position = Vector2(34,26)
	page.size = Vector2(642,411)
	page.add_theme_font_override("normal_font", font)
	page.add_theme_font_size_override("normal_font_size", 18)
	page.add_theme_constant_override("line_separation", 7)
	book.add_child(page)
	_button(book, "上一篇", 34,458,105, _turn.bind(-1))
	_button(book, "下一篇", 151,458,105, _turn.bind(1))
	_button(book, "收起日志  Esc", 500,458,173, _close)
	book.hide()


func _turn(delta: int) -> void:
	index = clampi(index + delta, 0, game.journals.size()-1)
	page.text = game.journals[index]
	page.scroll_to_line(0)


func _log() -> void:
	if game.journals.is_empty():
		return
	index = game.journals.size()-1
	book.show()
	tools.hide()
	_turn(0)


func _close() -> void:
	book.hide()
	tools.show()


func _switch() -> void:
	if not direct:
		direct = preload("res://exploration.tscn").instantiate()
		add_child(direct)
		_button(direct, "返回指挥", 525, 25, 111, _switch)
		direct.hide()
	direct.visible = not direct.visible
	direct.process_mode = Node.PROCESS_MODE_INHERIT if direct.visible else Node.PROCESS_MODE_DISABLED
	tools.visible = not direct.visible
	hover = -1
	queue_redraw()


func _survey() -> void:
	game.survey()
	_sync()


func _plan() -> void:
	game.plan = (game.plan+1)%3
	game.bulletin = "计划：%s · 半径 %d 格 · SAN 预留至少 %d 点。队长会根据返程距离提前撤退。" % [F.PLANS[game.plan],game.limit(),F.RESERVE[game.plan]]
	_sync()


func _speed() -> void:
	speed = 1 if speed == 4 else speed * 2
	speed_btn.text = "%d×" % speed


func _pause() -> void:
	paused = not paused
	pause_btn.text = "继续" if paused else "暂停"
	_sync()


func _reset() -> void:
	if game.village and game.village.away:
		return
	if reset_btn.text == "换山":
		reset_btn.text = "确认换山"
		get_tree().create_timer(3).timeout.connect(func(): reset_btn.text = "换山")
		return
	reset_btn.text = "换山"
	var village := game.village
	game = F.new(game.seed_id + 1)
	game.village = village
	if paused:
		_pause()
	_sync()


func _send(direction: Vector2i) -> void:
	game.send_direction(direction)
	_sync()


func _echo() -> void:
	game.follow_echo()
	_sync()


func _skip() -> void:
	if not paused and game.state not in [S.READY,S.UNSURVEYED]:
		skipping = not skipping
		_sync()


func _sync() -> void:
	fast.visible = game.state not in [S.READY,S.UNSURVEYED]
	if not fast.visible or paused:
		skipping = false
	fast.text = "取消快进  F" if skipping else "等到下条消息  F"
	for b in orders:
		b.disabled = game.state != S.READY
	echo_btn.disabled = game.state != S.READY or game.clue == E.NONE
	reset_btn.disabled = game.village != null and game.village.away
	survey.disabled = game.state != S.UNSURVEYED
	plan_btn.disabled = game.state not in [S.READY,S.UNSURVEYED]
	plan_btn.text = F.PLANS[game.plan]+" ▾"
	log_btn.disabled = game.journals.is_empty()
	log_btn.text = "日志 · %d" % game.journals.size()
	queue_redraw()


# One fixed clock drives both the village and the mine, including fast-forward.
var fraction := 0.0
var substep := 0
func _process(delta: float) -> void:
	if paused or (not tools.visible and is_visible_in_tree()):
		return
	fraction += minf(delta,0.25) * (12 if skipping else speed)
	while fraction >= 0.05-0.0000001:
		fraction -= 0.05
		if game.village:
			game.village.tick(0.05)
		substep = (substep + 1) % 5
		if substep != 0:
			continue
		var count := game.journals.size()
		var last := game.bulletin
		game.tick()
		if game.bulletin != last or game.state == S.READY:
			skipping = false
		_sync()
		if game.journals.size() > count:
			_log()
			break


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if not event.is_pressed() or event.is_echo():
		return
	if book.visible and event.physical_keycode == KEY_ESCAPE:
		_close()
	elif tools.visible:
		match event.physical_keycode:
			KEY_SPACE: _pause()
			KEY_L: _log()
			KEY_F: _skip()


func _gui_input(event: InputEvent) -> void:
	if not tools.visible or not event is InputEventMouse:
		return
	var p := Vector2i(((event.position - MAP) / TILE).floor())
	hover = M.index(p)
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and hover >= 0:
			game.order(p)
	_sync()


func _label(x: float, y: float, s: String, size := 16, color := TEXT) -> void:
	draw_string(font, Vector2(x,y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _at(p: Vector2i) -> Vector2:
	return MAP + Vector2(p) * TILE


func _draw() -> void:
	if not font or (direct and direct.visible):
		return
	draw_rect(Rect2(Vector2.ZERO,size),BASE)
	_label(72,44,"愚公移山",26,GOLD)
	_label(73,70,"远征指挥   /   山种 %03d" % game.seed_id,15,MUTED)
	_label(262,43,"一队   ·   五人",18)
	if game.village:
		_label(375,43,"粮 %d"%game.village.stock[3],15,GOLD)
		_label(72,22,game.village.date_text(),14,JADE)
	_label(262,70,"暂停中" if paused else F.STATUS[game.state],16,JADE)
	draw_rect(Rect2(MAP,Vector2(1216,608)),Color("#17282f"))
	# The map consumes only delivered records and the coarse field sketch.
	for x in M.WIDTH:
		if x % 4 == 0:
			draw_line(_at(Vector2i(x,0)),_at(Vector2i(x,32)),Color("#20363e"))
			_label(74+x*TILE,99,str(x),12,MUTED)
		if x < game.outline.size():
			var y := game.outline[x]
			draw_rect(Rect2(_at(Vector2i(x,0)),Vector2(TILE,y*TILE)),Color("#29424b"))
			draw_line(_at(Vector2i(x,y)), _at(Vector2i(x+1,y)), MUTED, 2)
			if x:
				draw_line(_at(Vector2i(x,game.outline[x-1])), _at(Vector2i(x,y)), MUTED, 2)
	for y in range(0,32,4):
		_label(42,119+y*TILE,str(y),13,MUTED)
		draw_line(_at(Vector2i(0,y)),_at(Vector2i(64,y)),Color("#33474c"))
	if game.state == S.READY:
		for x in M.WIDTH:
			var dy := game.limit() - absi(x - game.base.x)
			if dy < 0:
				continue
			var top := maxi(0, game.base.y - dy)
			var bottom := mini(30, game.base.y + dy)
			draw_rect(Rect2(_at(Vector2i(x,top)),Vector2(TILE,(bottom-top+1)*TILE)), Color(JADE,0.13))
			for y in [top,bottom]:
				draw_circle(_at(Vector2i(x,y))+Vector2(9,9),2,JADE)
	for i in M.COUNT:
		var k := game.records[i]
		if k < 0:
			continue
		var cell := _at(M.point(i))
		draw_rect(Rect2(cell,Vector2(18,18)), M.COLORS[k] if k else Color("#448b7e"))
		if not k:
			draw_circle(cell + Vector2(9,9),2,JADE)
	var home := _at(E.HOME)
	draw_rect(Rect2(home,Vector2(19,19)),GOLD,false,2)
	draw_rect(Rect2(_at(E.GOAL.position),Vector2(E.GOAL.size)*TILE),JADE,false,2)
	_label(85,582,"西山村",16,GOLD)
	_label(1212,547,"东麓",16,JADE)
	if game.goal != E.NONE and not game.investigating:
		var mark := _at(game.goal)+Vector2(9,9)
		draw_circle(mark,14,GOLD,false,2)
		draw_circle(mark,3,GOLD)
	elif game.state == S.READY and game.journals.is_empty():
		draw_dashed_line(home+Vector2(22,9),_at(Vector2i(10,26))+Vector2(9,9),GOLD,2,7)
	if game.state in [S.UNSURVEYED,S.SURVEY]:
		_label(469,362,"山中尚无记录",28,GOLD)
		_label(469,400,"先探查山势，再下方向令或点选目标。",18)
		_label(469,434,"前线只传简讯，队员回村后才会补绘地图。",16,MUTED)
	if game.state in [S.SENDING, S.WORK, S.SIGNAL, S.RETURN]:
		var dots := "·".repeat(1 + floori(game.clock / 3.0) % 3)
		_label(1050,777,"本次远征  %d 拍  %s" % [game.clock-game.started,dots],15,JADE)
	if game.victory:
		_label(274,19,"西山村与东麓已贯通",16,JADE)
	_label(72,740,game.bulletin,17,GOLD)
	if game.state == S.READY:
		_label(610,781,"%s计划  ·  半径 %d 格  ·  队长自主返村  ·  顶部切换计划" % [F.PLANS[game.plan],game.limit()],15,MUTED)
	else:
		_label(610,781,"返村后补绘地图",15,MUTED)
	if hover >= 0:
		var p := M.point(hover)
		draw_rect(Rect2(_at(p),Vector2(19,19)),TEXT,false,1)
		var k := game.records[hover]
		var name_text: String = "未回报" if k < 0 else ("已探通道" if not k else M.MATERIAL_NAMES[k])
		_label(1040,740,"%s   %s" % [str(p),name_text],16,JADE)
