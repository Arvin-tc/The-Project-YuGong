extends Control

const E = preload("res://expedition.gd")
const M = E.M
const UI = preload("res://pixel_ui.gd")
const FX = preload("res://crew_fx.gd")
const ORIGIN := Vector2(40, 91)
const GOLD := Color("#ffca77")
const INK := Color("#10282a")
const JADE := Color("#7bdec2")
const PALE := Color("#e7e7d8")
const DIM := Color("#9caeb3")
const TILE := 20
var world := E.new()
var font: Font
var heading: Font
var fx := FX.new()
var walked_from := Vector2i.ZERO
var walked_to := Vector2i.ZERO
var walked_at := -10.0
var face_left := false
var paused := false
var timer := 0.0
var speed := 1
var hover := -1
var pause_button: Button
var speed_button: Button
var new_button: Button
var stride: Button
var confirm_new := false


func _ready() -> void:
	font = preload("res://sandbox.gd").get_ui_font()
	heading = UI.title_font(font)
	_button("召回 R", 654, 86, _recall)
	pause_button = _button("暂停 Space", 748, 112, _pause)
	speed_button = _button("1×", 868, 56, _speed)
	new_button = _button("回到村口", 932, 98, _recall)
	_button("重开本图", 1038, 103, _restart)
	_button("物理沙盒", 1149, 104, _sandbox)
	_button("停步", 1261, 59, _halt)
	add_child(fx)
	move_child(fx,0)
	fx.position = ORIGIN
	fx.size = Vector2(1280,640)
	fx.frozen = func(): return paused
	fx.paint = _draw_fx
	walked_from = world.pos
	walked_to = world.pos
	world.burst = 5
	stride = _button("短探 5 格", 1180, 130, _stride, 738)
	for k in 4:
		var direction: Vector2i = [Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN, Vector2i.RIGHT][k]
		_button(["西 A", "上 W", "下 S", "东 D"][k], 40 + 72 * k, 65, _direct.bind(direction), 741)


func _button(title: String, x: int, width: int, action: Callable, y := 25) -> Button:
	var b := Button.new()
	b.text = title
	b.position = Vector2(x, y)
	b.size = Vector2(width, 38)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", PALE)
	UI.skin(b,UI.TEAL,UI.TEAL_HI.lightened(0.12))
	b.pressed.connect(action)
	add_child(b)
	return b


func _process(delta: float) -> void:
	if paused:
		return
	timer += delta * speed
	if timer >= 0.22:
		timer = 0
		var old := world.elapsed
		world.step()
		if world.elapsed != old:
			queue_redraw()


func _stride() -> void:
	world.burst = 0 if world.burst else 5
	world.steps_left = world.burst
	stride.text = "短探 5 格" if world.burst else "连续推进"
	queue_redraw()


func _direct(d: Vector2i) -> void:
	world.direct(d)
	queue_redraw()


func _recall() -> void:
	world.recall()
	queue_redraw()


func _halt() -> void:
	world.stop()
	world.message = "已停止任务，选择方向或点击探明的格子。"
	queue_redraw()


func _pause() -> void:
	paused = not paused
	pause_button.text = "继续 Space" if paused else "暂停 Space"
	queue_redraw()


func _speed() -> void:
	speed = 1 if speed == 4 else speed * 2
	speed_button.text = "%d×" % speed


func _new_map() -> void:
	_restart()

func _restart() -> void:
	_load_map(world.mountain.terrain_seed)


func _load_map(number: int) -> void:
	var previous := world.burst
	world = E.new(number)
	world.burst = previous
	if paused:
		_pause()
	timer = 0
	queue_redraw()


func _sandbox() -> void:
	var lab := preload("res://sandbox.tscn").instantiate()
	hide()
	process_mode = Node.PROCESS_MODE_DISABLED
	lab.leave_sandbox.connect(func():
		lab.queue_free()
		process_mode = Node.PROCESS_MODE_INHERIT
		show())
	get_parent().add_child(lab)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	match event.physical_keycode:
		KEY_W: _direct(Vector2i.UP)
		KEY_A: _direct(Vector2i.LEFT)
		KEY_S: _direct(Vector2i.DOWN)
		KEY_D: _direct(Vector2i.RIGHT)
		KEY_R: _recall()
		KEY_SPACE: _pause()
		KEY_ESCAPE: _halt()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		var p := Vector2i(((event.position - ORIGIN) / TILE).floor())
		if p.x<0 or p.x>=64:
			hover = -1
			return
		p.x += _scroll()
		hover = M.index(p)
		if event is InputEventMouseButton and event.pressed and hover >= 0:
			if event.button_index == MOUSE_BUTTON_LEFT:
				world.dispatch(p)
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				_recall()
		queue_redraw()


func _label(x: float, y: float, text: String, size := 16, color := PALE) -> void:
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


# The leader walks between cells and swings at the rock being cut.
func _draw_fx(on: CanvasItem) -> void:
	if world.pos != walked_to:
		# After a recall or a scrolled map there is no short step to show.
		var near := world.pos.distance_squared_to(walked_to) == 1 and (world.pos.x < 32 or world.pos.x > M.WIDTH-32)
		walked_from = walked_to if near else world.pos
		walked_to = world.pos
		walked_at = fx.clock
	var span := 0.22/speed
	var part := clampf((fx.clock-walked_at)/span,0.0,1.0)
	var foot := (_at(walked_from)-ORIGIN).lerp(_at(walked_to)-ORIGIN,part)+Vector2(10,20)
	on.draw_circle(foot-Vector2(0,10),17,Color(GOLD,0.18))
	var digging: bool = world.phase == "凿岩施工"
	var target: Vector2i = world.face if world.face != E.NONE else world.pos+world.heading
	var ahead := target-world.pos
	if digging:
		face_left = ahead.x < 0 if ahead.x else face_left
	elif walked_to.x != walked_from.x:
		face_left = walked_to.x < walked_from.x
	if digging:
		var phase := fposmod(fx.clock/FX.SWING*minf(speed,2),1.0)
		var row := 4 if FX.struck(phase) else 3
		UI.sprite(on,"crew",5,5,1+5*row,foot,face_left)
		var hand := foot+Vector2((7 if row==4 else 3)*(-1 if face_left else 1),-14)
		FX.tool(on,hand,phase,3,face_left)
		var at := _at(target)-ORIGIN+Vector2(10,10)-Vector2(ahead)*9.0
		FX.chips(on,at,phase,floori(fx.clock/FX.SWING),M.COLORS[world.mountain.material[M.index(target)]],face_left)
		return
	var moving := fx.clock-walked_at < span+0.12
	var stride := FX.stride(fx.clock*1.3) if moving else 1
	UI.sprite(on,"crew",5,5,5*stride,foot-Vector2(0,UI.ART if moving and stride==1 else 0.0),face_left)

func _scroll() -> int:
	return clampi(world.pos.x-32,0,M.WIDTH-64)

func _at(p: Vector2i) -> Vector2:
	return ORIGIN + Vector2(p-Vector2i(_scroll(),0)) * TILE


func _draw() -> void:
	if not font:
		return
	draw_rect(Rect2(0, 0, 1360, 800), INK)
	UI.corners(self,Rect2(6,6,1348,788))
	draw_string(heading,Vector2(40,42),"愚公移山",HORIZONTAL_ALIGNMENT_LEFT,-1,27,GOLD)
	_label(41, 66, "山行录    /    双岫关 · 练习场", 14, DIM)
	_label(275, 39, "一队   %d 人   ·   " % E.MEMBERS.size() + ("已暂停" if paused else world.phase), 19)
	_label(275, 65, "开挖 %d 格     洞穴 %d     返村 %d 次" % [world.opened, world.found.size(), world.trips], 15, JADE)
	draw_rect(Rect2(ORIGIN, Vector2(1280, 640)).grow(4),UI.BRONZE_LO)
	draw_rect(Rect2(ORIGIN, Vector2(1280, 640)).grow(2),UI.BRONZE)
	draw_rect(Rect2(ORIGIN, Vector2(1280, 640)), Color("#1a3034"))
	var painting := UI.tex("mountain")
	if painting:
		draw_texture_rect(painting,Rect2(ORIGIN,Vector2(1280,640)),false,Color(0.55,0.62,0.64))
	var m := world.mountain
	for i in M.COUNT:
		var p := M.point(i)
		var at := _at(p)
		if at.x<40 or at.x>=1320: continue
		if M.is_anchor(i):
			draw_texture_rect(UI.rock(M.CellKind.BEDROCK,M.COLORS[M.CellKind.BEDROCK]),Rect2(at,Vector2(20,20)),false,Color(0.75,0.75,0.75))
			continue
		if not world.interior[i]:
			continue
		var c := Color("#121e26").lightened(float(i * 53 % 13) * 0.002)
		if world.known[i]:
			var k := m.material[i]
			c = M.COLORS[k] if k else Color("#38665e")
			if not world.visible[i]:
				c = c.darkened(0.37)
			if k:
				draw_texture_rect(UI.rock(k,M.COLORS[k]),Rect2(at,Vector2(20,20)),false,Color.WHITE if world.visible[i] else Color(0.62,0.62,0.66))
				if m.health[i] < M.WORK[k]:
					draw_rect(Rect2(at + Vector2(1,16), Vector2(18.0*m.health[i]/M.WORK[k],3)), GOLD)
				continue
		if world.known[i]:
			draw_texture_rect(UI.rock(0,Color.BLACK),Rect2(at,Vector2(20,20)),false,Color.WHITE if world.visible[i] else Color(0.62,0.62,0.66))
		else:
			draw_rect(Rect2(at, Vector2(20,20)), c)
		if world.known[i] and world.cave[i]:
			draw_rect(Rect2(at + Vector2(7,7),Vector2(6,6)), JADE)
	for id in world.echoes:
		if not world.found.has(id):
			var hint := _at(world.echoes[id]) + Vector2(10,-4)
			draw_arc(hint, 7, PI, TAU, 12, GOLD, 2)
			draw_arc(hint, 12, PI, TAU, 12, GOLD, 1)
	for p in world.path:
		draw_rect(Rect2(_at(p) + Vector2(7,7),Vector2(6,6)), GOLD)
	draw_rect(Rect2(_at(E.GOAL.position), Vector2(E.GOAL.size)*TILE), JADE, false, 2)
	if _scroll()==0: _label(53, 560, "村口", 16, GOLD)
	if _scroll()>=61: _label(1259, 560, "东麓", 16, JADE)
	draw_rect(Rect2(_at(E.HOME), Vector2(20,20)), GOLD, false, 2)
	if world.face != E.NONE:
		draw_rect(Rect2(_at(world.face), Vector2(20,20)), GOLD, false, 2)
	draw_rect(Rect2(40,91,1280,66),Color(0.04,0.1,0.11,0.72))
	_label(59, 121, "西山村   →   打通至东麓绿框的通路" if not world.connected else "山路已贯通   ·   西山村与东麓相连", 19, JADE if world.connected else PALE)
	_label(59, 147, "斗笠小人为队伍   ·   亮格可见   ·   暗格为记录   ·   青点为洞穴", 14, DIM)
	_label(986, 121, "左键派遣   /   右键召回   /   Esc 停步", 15, DIM)
	_label(346, 766, world.message, 17, GOLD)
	if hover >= 0:
		draw_rect(Rect2(_at(M.point(hover)), Vector2(20,20)), PALE, false, 1)
		var tip := "未知岩层" if world.interior[hover] else "山外"
		if world.known[hover]:
			tip = "通道" if not m.material[hover] else "%s · 工量 %d" % [M.MATERIAL_NAMES[m.material[hover]], m.health[hover]]
		if M.point(hover) == world.pos:
			tip = " · ".join(E.MEMBERS)
		_label(934, 766, tip, 15, JADE)
