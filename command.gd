extends Control

const F = preload("res://field_orders.gd")
const M = F.M
const E = F.E
const UI = preload("res://pixel_ui.gd")
const FX = preload("res://crew_fx.gd")
const S = F.State
const JADE := Color("#86d8c2")
const GOLD := Color("#ffd08c")
const TEXT := Color("#e5ede3")
const MUTED := Color("#a0b6b9")
const RIDGE := Color("#cfe9df")
const GLOW := Color("#5cf0c0")
const BASE := Color("#231a16")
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
var picture := 0
var next_picture: Button
var orders: Array[Button] = []
var lanes: Array[Button] = []
var echo_btn: Button

var plan_btn: Button
var speed_btn: Button
var pause_btn: Button
var log_btn: Button
var reset_btn: Button
var safety: Array[Button] = []
const R = F.Response
const RUST := Color("#ff9670")
var camp: Button
var release: Button
var fast: Button
var skipping := false
var speed := 1
var paused := false
var hover := -1
var left_col := 0
var drag_index := false
const STRIP := Rect2(505,99,507,35)

func _on_sheet(p: Vector2i) -> bool:
	return p.x>=left_col and p.x<left_col+64

func _focus(col: int) -> void:
	left_col = clampi(col-32,0,M.WIDTH-64)
	hover = -1
	queue_redraw()

func _strip() -> void:
	draw_rect(STRIP.grow(2),UI.BRONZE_LO)
	draw_rect(STRIP,Color("#0f1c1d"))
	var dx := STRIP.size.x/M.WIDTH
	for x in M.WIDTH:
		var y := 0
		while y < 31 and M.ROWS[y][x]=="0":
			y+=1
		var h := (32-y)*0.91
		var color := Color("#4d5f5b")
		if x<=game.base.x:
			color = Color("#5fa287")
		draw_rect(Rect2(505+x*dx,132-h,dx+0.3,h),color)
	draw_rect(Rect2(505+left_col*dx,99,64*dx,35),GOLD,false,2)
	draw_rect(Rect2(502+game.base.x*dx,124,6,6),GOLD)
const INK := Color("#352718")
const CIN := Color("#a43521")
const PAPER := Color("#f0dcae")
const FRAME := Color("#a9793a")
var draft := Control.new()
var seal: Button
var passage: Button
var intended := E.NONE
var stamp_time := -1.0
var via_echo := false
var use_ledge := false
var paper_texture: ImageTexture
var heading: Font
var choice := ""
var instruction := ""
var on_seal: Callable
var wood_texture: Texture2D

func _stationery() -> void:
	# Grain in chunky two-unit pixels, shared by the parchment and the wood.
	var img := Image.create(192,128,false,Image.FORMAT_RGB8)
	var planks := Image.create(192,128,false,Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 731
	for y in 128:
		var strip := rng.randf_range(-0.012,0.012)
		var grain := rng.randf_range(-0.05,0.05)
		for x in 192:
			var v := 0.95+strip
			if rng.randf() < 0.07:
				v -= rng.randf_range(0.02,0.08)
			img.set_pixel(x,y,Color(v,v,v))
			v = 0.84+grain+0.05*sin(x*0.045+floori(y/32.0)*2.1)
			if y%32 == 0:
				v = 0.55
			planks.set_pixel(x,y,Color(v,v,v))
	for sheet in [img,planks]:
		sheet.resize(384,256,Image.INTERPOLATE_NEAREST)
	paper_texture = ImageTexture.create_from_image(img)
	wood_texture = ImageTexture.create_from_image(planks)
	heading = UI.title_font(font)
	add_child(draft)
	draft.mouse_filter = Control.MOUSE_FILTER_IGNORE
	draft.hide()
	seal = _button(draft,"落印发令",738,575,154,_stamp)
	_button(draft,"撤回  Esc",472,575,120,_cancel)
	passage = _button(draft,"开挖 ▾",612,575,108,_toggle_passage)
	passage.tooltip_text = "借径会在首处合适的横向岩壁架绳，保留岩体，本趟无法再运料扎营。"

func _toggle_passage() -> void:
	use_ledge = not use_ledge
	passage.text = "借径 ▾" if use_ledge else "开挖 ▾"
	queue_redraw()

func _draft(title: String,body: String,action: Callable,target := E.NONE) -> void:
	if draft.visible or book.visible or finale.visible:
		return
	choice = title
	instruction = body
	on_seal = action
	intended = target
	use_ledge = false
	passage.text = "开挖 ▾"
	passage.visible = game.state == S.READY and target != E.NONE
	skipping = false
	tools.hide()
	draft.show()
	for b in draft.get_children():
		b.disabled = false
	queue_redraw()

func _propose(p: Vector2i, echo := false) -> void:
	if game.state != S.READY and not game.can_send():
		return
	if not game.in_range(p) or p == E.HOME or game.victory or (game.danger() and p==M.point(game.face)):
		game.order(p)
		_sync()
		return
	via_echo = echo
	var title := "进 山 令" if game.state == S.READY else "改 道 令"
	var body := "领粮五份，五人离岗。途中遇险，由队长保留返程余量。"
	if game.state != S.READY:
		body = "命令送达前仍按原令行事。若队长已撤离，此令作废。"
		if game.danger():
			body = "避开险段，碎石留在原地。队长将另择路线。"
	elif game.village:
		var now := game.outlook()
		body += "\n撤退线约 %d SAN，到前线约够凿 %d 格坚岩。" % [now.line,now.cells]
		if now.tired:
			body += "建议先休整到 80。"
	_draft("循 声 令" if echo else title,body,_dispatch,p)

func _dispatch() -> void:
	if game.state == S.READY:
		game.borrow_path = use_ledge
	game.order(intended)
	if via_echo:
		game.investigating = game.state == S.SENDING

func _lane(row: int) -> void:
	var p := game.pass_target(row)
	if not _on_sheet(p):
		_focus(p.x)
	_propose(p)

func _direction(d: Vector2i) -> void:
	if d==Vector2i.RIGHT and game.base.x>=75:
		_lane(26)
		return
	var p := game.frontier
	for n in game.limit():
		if not game.in_range(p+d):
			break
		p += d
	if p==game.frontier:
		game.bulletin = "此处已到边界，请另选方向。"
		queue_redraw()
		return
	_propose(p)

func _cancel() -> void:
	if stamp_time>=0:
		return
	draft.hide()
	tools.show()
	on_seal = Callable()
	_sync()

func _stamp() -> void:
	if stamp_time>=0 or not draft.visible:
		return
	stamp_time = 0.0
	for b in draft.get_children():
		b.disabled = true
	queue_redraw()

func _ink(x: float,y: float,s: String,pt := 17,col := INK) -> void:
	draw_string(heading,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,col)

func _paper(rect: Rect2) -> void:
	draw_rect(Rect2(rect.position+Vector2(8,10),rect.size),Color(0,0,0,0.48))
	draw_rect(rect.grow(4),Color("#5d3f22"))
	draw_rect(rect.grow(2),Color("#d9a95c"))
	draw_texture_rect(paper_texture,rect,true,Color("#f6e2b4"))
	draw_rect(rect.grow(-8),FRAME,false,2)
	draw_rect(rect.grow(-12),Color(FRAME,0.4),false,2)
	UI.corners(self,rect.grow(-8),FRAME)

func _art(n: int,rect: Rect2,alpha := 1.0) -> void:
	var sheet := UI.tex("plates")
	if sheet == null:
		return
	var tile := sheet.get_size()/Vector2(2,3)
	var src := Rect2(Vector2(n%2,floori(n/2.0))*tile,tile).grow(-5)
	var h := minf(src.size.y,src.size.x*rect.size.y/rect.size.x)
	src.position.y += (src.size.y-h)*0.5
	src.size.y = h
	draw_rect(rect.grow(2),Color("#4a3520"))
	draw_texture_rect_region(sheet,rect,src,Color(1,1,1,alpha))

func _seal(at: Vector2,scale_factor: float) -> void:
	draw_set_transform(at,-0.12,Vector2.ONE*scale_factor)
	draw_rect(Rect2(-38,-38,76,76),CIN,false,4)
	draw_rect(Rect2(-33,-33,66,66),CIN,false,2)
	for k in 4:
		_ink(-31+31*(k%2),-4+31*floori(k/2.0),["村","西","印","山"][k],30,CIN)
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	for i in 185:
		draw_rect(Rect2(rng.randf_range(-40,40),rng.randf_range(-40,40),rng.randf_range(0.4,2.3),1),Color(PAPER,0.65))
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)

func _draw_draft() -> void:
	draw_rect(Rect2(0,0,1360,800),Color(0.03,0.02,0.01,0.72))
	_paper(Rect2(362,91,636,600))
	_art(game.plate if game.danger() else (3 if choice=="扎 营 令" else (5 if choice=="采 集 令" else 0)),Rect2(381,111,598,118),0.84)
	_ink(408,262,"西山村  /  工事房      第 %03d 卷" % (game.journals.size()+1),15,CIN)
	_ink(604,306,choice,37)
	var names := PackedStringArray()
	if game.village:
		for id in game.village.crew:
			names.append(game.village.people[id].name)
	else:
		names = PackedStringArray(E.MEMBERS)
	_ink(411,351,"领队   "+names[0]+"     同行   "+" · ".join(names.slice(1)),18)
	var loc := str(intended) if intended!=E.NONE else ("险段 "+str(M.point(game.face)) if game.danger() else "前线就地")
	if choice=="采 集 令":
		_ink(411,389,"采集点   "+loc+"       仅走旧路   /   不开挖",18)
	else:
		_ink(411,389,"目标   "+loc+"       "+F.PLANS[game.plan]+"计划    /    半径 %d 格"%game.limit(),18)
	for y in [317,360,399,490]:
		draw_line(Vector2(409,y),Vector2(951,y),Color(FRAME,0.55))
	draw_multiline_string(font,Vector2(411,430),instruction,HORIZONTAL_ALIGNMENT_LEFT,511,17,3,INK)
	if passage.visible:
		_ink(411,520,"架绳绕过一处侧坡，返程撤绳，不能再扎营。" if use_ledge else "沿途开挖可扎营。点下方「开挖」可改为借径。",16,CIN)
	else:
		_ink(411,520,"以先保全队伍、再图进山为要。",16,CIN)
	if stamp_time>=0:
		_seal(Vector2(914,506),1.0+1.85*pow(maxf(0,1.0-stamp_time/0.19),2))
	_ink(487,652,"已落印，正在发令。" if stamp_time>=0 else "审令期间停时     ·     回车落印     /     Esc 撤回",15)



const G = F.Supplies
var filters: Array[Button] = []
var shown_kind := -1

func _filter(kind: int) -> void:
	shown_kind = kind
	for j in filters.size():
		filters[j].text = ("◆ " if j-1==kind else "") + (["全部","草木","兽迹","矿石","遗物","隐藏"][j])
	queue_redraw()

func _show_site(i: int) -> bool:
	return game.village!=null and game.resources.known.has(i) and (shown_kind==-1 or game.resources.known[i].kind==shown_kind)

func _gather_order(i: int) -> void:
	var issue := game.gather_issue(i)
	if not issue.is_empty():
		game.bulletin = issue
		return
	var site: Dictionary = game.resources.known[i]
	var n := mini(G.BATCH[site.kind],game.resources.remaining(i,game.village.day()))
	var target := M.point(i)
	var steps := game.team.nav.get_id_path(E.HOME,target).size()-1
	var body := "%s · 采集%s ×%d。单程 %d 格，作业 %d 拍。五人领粮 5 份，沿旧路往返，采毕即归。" % [M.ZONES[M.zone(target)].name,site.item,n,steps,G.WORK[site.kind]]
	_draft("采 集 令",body,game.gather.bind(i),target)
	passage.hide()

# The map is drawn at 0.8 scale. An icon's own origin has to go through it too.
func _pin_transform(center: Vector2) -> Transform2D:
	return Transform2D(0,Vector2.ONE*0.8,0,Vector2(40,143)+(center-MAP)*0.8)

func _pin(center: Vector2,kind: int,available: bool) -> void:
	draw_set_transform_matrix(_pin_transform(center))
	draw_rect(Rect2(-12,-10,24,20),BASE)
	draw_rect(Rect2(-10,-12,20,24),BASE)
	draw_rect(Rect2(-10,-10,20,20),Color(G.COLORS[kind],0.35) if available else Color("#5b5a54"))
	UI.icon(self,["herb","track","ore","relic"][kind],Vector2.ZERO,34,Color.WHITE if available else Color(0.6,0.6,0.6))
	if not available:
		draw_line(Vector2(-8,8),Vector2(8,-8),Color("#e0cfb5"),3)
	draw_set_transform(Vector2(40,143)-MAP*0.8,0,Vector2(0.8,0.8))

# ---- pixel pieces for the survey map ----

# Ring of square pixels.
func _ring(center: Vector2, radius: float, color: Color, unit := 2.0) -> void:
	var n := maxi(12,roundi(TAU*radius/unit))
	var seen := {}
	for k in n:
		var p := (Vector2.from_angle(TAU*k/n)*radius/unit).round()*unit
		if not seen.has(p):
			seen[p] = true
			draw_rect(Rect2(center+p-Vector2.ONE*unit*0.5,Vector2.ONE*unit),color)

# The party stands where it last reported from, never where it is now. What it
# does there follows the status line, which the player can already read.
func _party(on: CanvasItem, mark: Vector2) -> void:
	var t: float = fx.clock
	var left := clampf(mark.x-44,MAP.x+16,MAP.x+1216-104)
	var ground := mark.y+9
	if game.danger() and _on_sheet(M.point(game.face)):
		# Wait clear of the falling rock, on the village side when there is room.
		var rock := _at(M.point(game.face)).x+9
		left = rock-128 if rock-128 > MAP.x+16 else rock+40
	var digging: bool = game.state==S.WORK and game.gathering<0
	var homeward: bool = game.state==S.RETURN
	var marching: bool = homeward or (game.state==S.WORK and game.gathering>=0)
	# Diggers step to the front while they work.
	var order := [3,2,0,4,1] if digging else [4,3,2,1,0]
	for k in 5:
		var who: int = order[4-k if homeward else k]
		var foot := Vector2(left+k*22,ground)
		var row := 1
		if marching:
			row = FX.stride(t+who*0.17)
			foot.y -= UI.ART if row==1 else 0.0
		elif digging and who in [1,4]:
			var phase := fposmod(t/FX.SWING+(0.5 if who==4 else 0.0),1.0)
			row = 4 if FX.struck(phase) else 3
			UI.sprite(on,"crew",5,5,who+5*row,foot)
			var hand := foot+Vector2(7 if row==4 else 3,-14)
			FX.tool(on,hand,phase,3)
			FX.chips(on,hand+Vector2(13,5),phase,who+floori(t/FX.SWING),Color("9aa7a4"))
			continue
		elif game.danger():
			# Pressed back from the bad roof, glancing up.
			foot.y -= UI.ART if fposmod(t*1.4+k*0.23,1.0) > 0.8 else 0.0
		elif fposmod(t*0.5+k*0.2,1.0) > 0.85:
			foot.y -= UI.ART
		UI.sprite(on,"crew",5,5,who+5*row,foot,homeward)
	if game.state==S.REST:
		FX.fire(on,Vector2(left+122 if left < MAP.x+1070 else left-24,ground),t)

func _hazard(on: CanvasItem) -> void:
	if not game.danger() or not _on_sheet(M.point(game.face)):
		return
	var a := _at(M.point(game.face))
	on.draw_rect(Rect2(a-Vector2(3,3),Vector2(25,25)),RUST,false,3)
	var since: float = fx.clock-crash
	if game.state == S.CRACK:
		var glow := RUST.lerp(Color("fff0b8"),0.5+0.5*sin(fx.clock*6.0))
		on.draw_polyline(PackedVector2Array([a+Vector2(4,-17),a+Vector2(12,-10),a+Vector2(6,-5),a+Vector2(12,3)]),glow,3)
		on.draw_polyline(PackedVector2Array([a+Vector2(12,-10),a+Vector2(19,-14),a+Vector2(24,-9)]),glow,2)
		FX.trickle(on,a+Vector2(9,4),fx.clock)
	else:
		if since >= FX.FALL:
			_rubble(on,a)
		if since < FX.SETTLE:
			FX.rockfall(on,a+Vector2(9,11),since,Color("9a6a52"))

# Figures and falling rock live on their own small canvas above the map.
var fx := FX.new()
var crash := -100.0
var fx_state := S.UNSURVEYED

func _setup_fx() -> void:
	add_child(fx)
	move_child(fx,0)
	fx.position = Vector2(40,143)
	fx.size = Vector2(973,486)
	fx.frozen = func(): return paused
	fx.paint = _draw_fx

func _draw_fx(on: CanvasItem) -> void:
	if game.state != fx_state:
		if game.state == S.BLOCKED:
			crash = fx.clock
		fx_state = game.state
	var shake := Vector2.ZERO
	var since: float = fx.clock-crash
	if since > FX.FALL-0.2 and since < FX.FALL+0.35:
		shake = Vector2(sin(since*90.0),cos(since*71.0))*4.0*(1.0-(since-FX.FALL+0.2)/0.55)
	on.draw_set_transform(-MAP*0.8+shake.round(),0,Vector2(0.8,0.8))
	if game.village and game.village.away and _on_sheet(game.reported):
		_party(on,_at(game.reported)+Vector2(9,9))
	_hazard(on)

# The order scroll, journal and tooltips are painted by this node, under its
# children, so the figures step aside while one of them is open.
func _fx_shown() -> bool:
	return tools.visible and not draft.visible and not book.visible and not finale.visible and not _show_site(hover)

func _site_tip(i: int) -> void:
	var site: Dictionary = game.resources.known[i]
	var p := M.point(i)
	var remaining := game.resources.remaining(i,game.village.day())
	var a := Vector2(40,143)+(_at(p)-MAP+Vector2(9,9))*0.8
	var x := clampf(a.x-152,42,704)
	var y := a.y-139 if a.y>294 else a.y+23
	_paper(Rect2(x,y,304,120))
	_ink(x+18,y+35,"%s  ·  %s   %s" % [G.LABELS[site.kind],site.item,str(p)],18,CIN)
	var held: int = game.village.ore if site.kind==G.MINERAL else game.village.specimens.get(site.item,0)
	_ink(x+18,y+59,"余 %d   /   村存 %d   /   %s" % [remaining,held,game.resources.renewal(i)],14)
	var action := "归队后可拟采集令"
	if game.state==S.READY:
		action = game.gather_issue(i)
		if action.is_empty():
			action = "点击采集 ×%d   ·   Shift 点击普通派令" % mini(remaining,G.BATCH[site.kind])
	_ink(x+18,y+83,site.note,13)
	_ink(x+18,y+103,action,13,CIN)

func _ready() -> void:
	font = preload("res://sandbox.gd").get_ui_font()
	_setup_fx()
	add_child(tools)
	tools.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stationery()
	game.prepare_map()
	for k in 6:
		var b := _button(tools,"",114+64*k,97,61,_filter.bind(k-1))
		b.add_theme_font_size_override("font_size",13)
		b.size.y = 34
		b.add_theme_color_override("font_color",G.COLORS[k-1] if k in [1,2,3,4] else PAPER)
		if k in [1,2,3,4]:
			UI.skin(b,Color(G.COLORS[k-1]).darkened(0.78),Color(G.COLORS[k-1]).darkened(0.35))
		filters.append(b)
	_filter(-1)
	plan_btn = _button(tools, "常规", 588, 32, 91, _plan)
	speed_btn = _button(tools, "1×", 688, 32, 59, _speed)
	pause_btn = _button(tools, "暂停", 756, 32, 75, _pause)
	log_btn = _button(tools, "探索日志", 840, 32, 114, _log)
	reset_btn = _button(tools, "定位前线", 963, 32, 106, _reset)
	_button(tools, "练习场", 1083, 32, 92, _switch)
	if game.village:
		_button(tools, "回村经营", 1186, 32, 115, func(): back_to_village.emit())
	for k in 4:
		var d: Vector2i = [Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT][k]
		orders.append(_button(tools, ["向东推进", "向上探查", "向下探查", "向西探查"][k], 72 + 104*k, 724, 96, _direction.bind(d)))
	for k in 3:
		var b := _button(tools,["栈道 · 木","矿脊 · 铁","暗河 · 涉水"][k],605+134*k,724,124,_lane.bind([20,26,29][k]))
		b.tooltip_text = ["上行至第 20 行，借栈道空隙回收木料。","沿第 26 行直进，硬岩中有额外山铁。","下探第 29 行，水涨费时，砂层好挖。"][k]
		lanes.append(b)
	echo_btn = _button(tools, "循声探查", 488, 724, 103, _echo)
	fast = _button(tools, "等到下条消息  F", 804, 724, 181, _skip)
	for k in range(1,F.RESPONSES.size()):
		var x: int = [0,72,230,382,72,534][k]
		var b := _button(tools,F.RESPONSES[k],x,724,144,_respond.bind(k))
		b.tooltip_text = ["","消耗 4 木，架设 8 拍。同层再保护两格。","抢进不耗木材。失败损失约 8 SAN，整队 10 拍，还需清障。","安全放落危岩，随后可清障或改道。","按挖掘力清掉 20 工作量的碎石，不增加山铁。","留下碎石，沿原路返村。"][k]
		safety.append(b)
	camp = _button(tools,"就地扎营",72,724,142,_camp)
	camp.tooltip_text = "送达时在山内落脚。新建消耗 4 木、2 粮，重用只需 2 粮。每趟限一次，SAN +30，最多恢复至 80。"
	camp.icon = UI.icon_tex("tent",20)
	fast.icon = UI.icon_tex("letter",20)
	release = _button(tools,"交给队长",224,724,112,_release)
	release.tooltip_text = "结束等待，由队长按原计划返村。"
	_setup_book()
	_setup_finale()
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
	var strong := title in ["落印发令","向东推进","就地扎营","清理碎石"]
	UI.skin(b,UI.RED if strong else UI.WOOD_HI,Color("#d98a52") if strong else UI.BRONZE)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _setup_book() -> void:
	add_child(book)
	book.position = Vector2(188,94)
	book.size = Vector2(984,615)
	var style := StyleBoxFlat.new()
	style.bg_color = Color.TRANSPARENT
	page.add_theme_color_override("default_color",INK)
	style.set_border_width_all(2)
	style.border_color = Color.TRANSPARENT
	style.set_corner_radius_all(10)
	book.add_theme_stylebox_override("panel", style)
	page.position = Vector2(342,76)
	page.size = Vector2(606,448)
	page.add_theme_font_override("normal_font", font)
	page.add_theme_font_size_override("normal_font_size", 18)
	page.add_theme_constant_override("line_separation", 7)
	book.add_child(page)
	next_picture = _button(book,"翻看附图",35,418,113,_flip)
	_button(book, "上一篇", 34,543,105, _turn.bind(-1))
	_button(book, "下一篇", 151,543,105, _turn.bind(1))
	_button(book, "收起日志  Esc", 765,543,173, _close)
	book.hide()


func _flip() -> void:
	picture = (picture+1)%game.trip_plates[index].size()
	queue_redraw()

func _turn(delta: int) -> void:
	index = clampi(index + delta, 0, game.journals.size()-1)
	picture = 0
	next_picture.visible = game.trip_plates[index].size()>1
	page.text = game.journals[index]
	page.scroll_to_line(0)
	queue_redraw()


func _log() -> void:
	if game.journals.is_empty():
		return
	index = game.journals.size()-1
	book.show()
	tools.hide()
	_turn(0)


func _close() -> void:
	book.hide()
	if game.victory and not finale_seen:
		finale_seen = true
		finale.show()
	else:
		tools.show()
	queue_redraw()

# Closing scroll after the last journal. Time stands still while it is open.
var finale := Control.new()
var finale_seen := false

func _setup_finale() -> void:
	add_child(finale)
	finale.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_button(finale,"再开一局",472,620,154,func(): get_tree().reload_current_scene())
	_button(finale,"继续经营  Esc",738,620,154,_end_finale)
	finale.hide()

func _end_finale() -> void:
	finale.hide()
	tools.show()
	queue_redraw()
	if game.village:
		back_to_village.emit()

func _draw_finale() -> void:
	draw_rect(Rect2(0,0,1360,800),Color(0.03,0.02,0.01,0.78))
	_paper(Rect2(332,61,696,640))
	_art(0,Rect2(351,81,658,170),0.9)
	_ink(541,312,"东 西 贯 通",50,CIN)
	_ink(448,352,"子子孙孙无穷匮也，而山不加增，何苦而不平？",21)
	_ink(798,380,"《列子 · 汤问》",15)
	draw_line(Vector2(379,399),Vector2(981,399),Color(FRAME,0.55))
	var m := game.team.mountain
	var lines := PackedStringArray(["远征 %d 趟      开挖 %d 格"%[game.journals.size(),game.team.opened],
		"木拱 %d 座      营地 %d 处      塌方 %d 次"%[m.arches.size(),game.camps.size(),m.collapsed_count]])
	if game.village:
		var v = game.village
		lines[0] = v.date_text().get_slice("  ",0)+"      "+lines[0]
		var names := PackedStringArray()
		for id in v.crew:
			names.append(v.people[id].name)
		lines.append("村民 %d 人      标本 %d 种"%[v.people.size(),v.specimens.size()])
		lines.append("末次同行      "+" · ".join(names))
	for k in lines.size():
		_ink(411,440+k*38,lines[k],20)
	_seal(Vector2(926,462),1.0)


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
	_focus(game.base.x if game.state==S.READY else game.reported.x)

func _send(direction: Vector2i) -> void:
	game.send_direction(direction)
	_sync()


func _echo() -> void:
	var p := game.echo_target()
	if p != E.NONE:
		if not _on_sheet(p):
			_focus(p.x)
		_propose(p,true)
	_sync()


func _skip() -> void:
	if not paused and not game.danger() and game.state not in [S.READY,S.UNSURVEYED]:
		skipping = not skipping
		_sync()


func _respond(choice: int) -> void:
	_draft(F.RESPONSES[choice],safety[choice-1].tooltip_text,game.respond.bind(choice))
	_sync()

func _camp() -> void:
	_draft("扎 营 令",camp.tooltip_text,game.request_camp)
	_sync()

func _release() -> void:
	if game.state == S.SIGNAL and game.can_send():
		game.delay = 1
		game.bulletin = "已结束等待，队长将在下一拍带队返村。"
	_sync()

func _sync() -> void:
	var field: bool = game.village != null and game.village.away
	for k in safety.size():
		var b := safety[k]
		var action := k+1
		b.visible = game.danger() and (action == R.BACK or (game.state == S.BLOCKED)==(action == R.CLEAR))
		b.disabled = game.eta > 0 or (action == R.BRACE and field and game.village.stock[1]<game.brace_cost())
	safety[R.BRACE-1].text = "支护 · %d 木" % game.brace_cost()
	safety[R.BRACE-1].tooltip_text = "消耗 %d 木，架设 8 拍。同层再保护两格。越往山里，运木越费。" % game.brace_cost()
	safety[R.PUSH-1].text = "抢进 · %d%% 塌" % game.risk
	camp.visible = field and not game.danger() and game.gathering<0
	camp.disabled = game.team.ledge>=0 or not game.can_send() or game.provisioned
	camp.text = "本趟已补给" if game.provisioned else "扎营 · 4木 2粮"
	if game.state == S.SIGNAL and game.camps.has(game.team.pos) and not game.provisioned:
		camp.text = "重用 · 2粮"
	release.visible = field and game.state == S.SIGNAL
	release.disabled = not game.can_send()
	echo_btn.visible = not field
	fast.visible = game.state not in [S.READY,S.UNSURVEYED] and not game.danger()
	if not fast.visible or paused:
		skipping = false
	fast.text = "取消快进  F" if skipping else "等到下条消息  F"
	for b in lanes:
		b.visible = game.state==S.READY and game.base.x>=35 and game.base.x<75
	for b in orders:
		b.visible = not field
		b.disabled = game.state != S.READY || game.victory
	echo_btn.disabled = game.victory or game.state != S.READY or game.clue == E.NONE
	reset_btn.disabled = false
	plan_btn.disabled = game.state not in [S.READY,S.UNSURVEYED]
	plan_btn.text = F.PLANS[game.plan]+" ▾"
	log_btn.disabled = game.journals.is_empty()
	log_btn.text = "日志 · %d" % game.journals.size()
	queue_redraw()


# One fixed clock drives both the village and the mine, including fast-forward.
var fraction := 0.0
var substep := 0
func _process(delta: float) -> void:
	if draft.visible:
		if stamp_time>=0:
			stamp_time += delta
			queue_redraw()
			if stamp_time >= 0.52:
				stamp_time = -1.0
				on_seal.call()
				_cancel()
		return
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
		var before := game.state
		game.tick()
		if before!=game.state and game.danger():
			if not _on_sheet(M.point(game.face)):
				_focus(M.point(game.face).x)
		if before!=game.state and game.state in [S.SIGNAL,S.READY,S.SENDING]:
			var x := game.reported.x if game.state==S.SIGNAL else game.base.x
			if x<left_col+13 or x>=left_col+49:
				_focus(x)
		if game.danger() and speed > 1:
			speed = 1
			speed_btn.text = "1×"
		if game.bulletin != last or game.state == S.READY:
			if skipping:
				fraction = 0.0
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
	if draft.visible:
		if event.physical_keycode == KEY_ESCAPE:
			_cancel()
		elif event.physical_keycode in [KEY_ENTER,KEY_KP_ENTER]:
			_stamp()
		return
	if finale.visible:
		if event.physical_keycode == KEY_ESCAPE:
			_end_finale()
	elif book.visible and event.physical_keycode == KEY_ESCAPE:
		_close()
	elif tools.visible:
		match event.physical_keycode:
			KEY_SPACE: _pause()
			KEY_L: _log()
			KEY_F: _skip()


func _gui_input(event: InputEvent) -> void:
	if not tools.visible or not event is InputEventMouse:
		return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:
			drag_index = event.pressed and STRIP.has_point(event.position)
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_focus(left_col+32+(6 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -6))
			return
	if drag_index and event.button_mask&MOUSE_BUTTON_MASK_LEFT or (event is InputEventMouseButton and drag_index):
		_focus(floori((event.position.x-505)*M.WIDTH/507.0))
		return
	var p := Vector2i((((event.position - Vector2(40,143))/0.8) / TILE).floor())
	hover = M.index(p+Vector2i(left_col,0)) if p.x>=0 and p.x<64 else -1
	p.x += left_col
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT and hover >= 0:
			game.refocus(p)
		elif event.button_index == MOUSE_BUTTON_LEFT and hover >= 0:
			if _show_site(hover) and game.state==S.READY and not event.shift_pressed:
				_gather_order(hover)
			else:
				_propose(p)
	_sync()


func _label(x: float, y: float, s: String, size := 16, color := TEXT) -> void:
	draw_string(font, Vector2(x,y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _at(p: Vector2i) -> Vector2:
	return MAP + Vector2(p-Vector2i(left_col,0)) * TILE


func _draw() -> void:
	fx.visible = _fx_shown()
	if not font or (direct and direct.visible):
		return
	draw_rect(Rect2(Vector2.ZERO,size),BASE)
	draw_texture_rect(wood_texture,Rect2(0,0,1360,800),true,Color("#3a2b23"))
	draw_rect(Rect2(8,8,1344,784),UI.BRONZE_LO,false,2)
	UI.corners(self,Rect2(8,8,1344,784),UI.BRONZE)
	draw_rect(Rect2(28,87,1304,2),FRAME)
	draw_string(heading,Vector2(40,58),"愚公移山",HORIZONTAL_ALIGNMENT_LEFT,-1,34,Color(0,0,0,0.6))
	_ink(38,56,"愚公移山",34,GOLD)
	for x in [196,372]:
		draw_rect(Rect2(x,30,2,44),UI.BRONZE_LO)
	_label(211,43,"西山村    /    双岫关",15,TEXT)
	if game.village:
		_label(211,68,game.village.date_text(),14,GOLD)
		_label(386,47,"粮 %d   木 %d"%[game.village.stock[3],game.village.stock[1]],16,PAPER)
	_label(386,71,"暂停中" if paused else F.STATUS[game.state],14,JADE)
	_ink(42,121,"物产",19,PAPER)
	_strip()
	draw_rect(Rect2(36,139,981,494),UI.BRONZE_LO)
	draw_rect(Rect2(38,141,977,490),Color("#d9a95c"))
	draw_rect(Rect2(40,143,973,486),Color("#14272b"))
	var painting := UI.tex("mountain")
	if painting:
		# The painting is wider than the window and drifts slowly as the map scrolls.
		var whole := painting.get_size()
		var part := Vector2(973/UI.ART,whole.y)
		var drift := (whole.x-part.x)*left_col/float(M.WIDTH-64)
		draw_texture_rect_region(painting,Rect2(40,143,973,486),Rect2(Vector2(drift,0),part))
		draw_rect(Rect2(40,143,973,486),Color(0.02,0.07,0.09,0.42))
	draw_rect(Rect2(40,143,973,16),Color(0.02,0.07,0.09,0.5))
	draw_set_transform(Vector2(40,143)-MAP*0.8,0,Vector2(0.8,0.8))
	# The map consumes only delivered records and the coarse field sketch.
	for x in range(left_col,left_col+64):
		if x % 4 == 0:
			draw_line(_at(Vector2i(x,0)),_at(Vector2i(x,32)),Color("#b8d4cc",0.17))
			_label(74+(x-left_col)*TILE,119,str(x),13,TEXT)
		if x < game.outline.size():
			var y := game.outline[x]
			draw_rect(Rect2(_at(Vector2i(x,0)),Vector2(TILE,y*TILE)),Color("#a9cfc9",0.1))
			draw_line(_at(Vector2i(x,y)), _at(Vector2i(x+1,y)), RIDGE, 3)
			if x>left_col:
				draw_line(_at(Vector2i(x,game.outline[x-1])), _at(Vector2i(x,y)), RIDGE, 3)
	for y in range(0,32,4):
		_label(44,119+y*TILE,str(y),13,MUTED)
		draw_line(_at(Vector2i(left_col,y)),_at(Vector2i(left_col+64,y)),Color("#b8d4cc",0.17))
	if not game.victory and (game.state == S.READY or game.can_send()):
		for x in range(left_col,left_col+64):
			var dy := game.limit() - absi(x - game.base.x)
			if dy < 0:
				continue
			var top := maxi(0, game.base.y - dy)
			var bottom := mini(30, game.base.y + dy)
			draw_rect(Rect2(_at(Vector2i(x,top)),Vector2(TILE,(bottom-top+1)*TILE)), Color(GLOW,0.15))
			for y in [top,bottom]:
				draw_rect(Rect2(_at(Vector2i(x,y))+Vector2(7,7),Vector2(5,5)),GLOW)
	for i in M.COUNT:
		var k := game.records[i]
		if k < 0 or not _on_sheet(M.point(i)):
			continue
		var cell := _at(M.point(i))
		draw_texture_rect(UI.rock(k,M.COLORS[k]),Rect2(cell,Vector2(19,19)),false)
	for p in game.roads:
		if not _on_sheet(p) or game.records[M.index(p)] != 0:
			continue
		var center := _at(p)+Vector2(9,9)
		for d in [Vector2i.RIGHT,Vector2i.DOWN]:
			if _on_sheet(p+d) and game.roads.has(p+d) and game.records[M.index(p+d)] == 0:
				draw_line(center,center+Vector2(d)*TILE,Color("#7d5a30"),6)
				draw_line(center,center+Vector2(d)*TILE,Color("#e3c07a"),3)
	for p in game.camps:
		if not _on_sheet(p): continue
		var center := _at(p)+Vector2(9,9)
		draw_rect(Rect2(center-Vector2(14,12),Vector2(28,24)),BASE)
		draw_rect(Rect2(center-Vector2(14,12),Vector2(28,24)),UI.BRONZE,false,2)
		UI.icon(self,"tent",center,26)
	for i in game.team.mountain.arches:
		if not _on_sheet(M.point(i)) or game.records[i] != 0:
			continue
		var a := _at(M.point(i))
		for part in [Rect2(2,4,4,15),Rect2(13,4,4,15),Rect2(0,1,19,5)]:
			draw_rect(Rect2(a+part.position,part.size),Color("#6b4423"))
			draw_rect(Rect2(a+part.position,Vector2(part.size.x,2)),GOLD)
	for i in game.debris:
		if _on_sheet(M.point(i)) and game.records[i] == M.CellKind.RUBBLE:
			_rubble(self,_at(M.point(i)))
	var home := _at(E.HOME)
	if _on_sheet(E.HOME):
		_ring(home+Vector2(9,9),21,GLOW)
		draw_rect(Rect2(home+Vector2(1,1),Vector2(17,17)),GOLD,false,3)
		draw_rect(Rect2(home+Vector2(7,7),Vector2(5,5)),GOLD)
		_label(home.x-32,572,"西山村",16,GOLD)
	if _on_sheet(E.GOAL.position):
		draw_rect(Rect2(_at(E.GOAL.position),Vector2(E.GOAL.size)*TILE),JADE,false,2)
		_label(_at(E.GOAL.position).x-9,547,"东麓",16,JADE)
	if game.state==S.READY and _on_sheet(game.base):
		_ring(_at(game.base)+Vector2(9,9),13,GLOW,3)
	for id in game.discoveries:
		if not id is int: continue
		var loc: Vector2i = game.discoveries[id]
		if not _on_sheet(loc): continue
		var z: Dictionary = M.ZONES[id]
		var at := _at(loc)
		var tag := Vector2(clampf(at.x,74,1208),165+32*(id%3))
		draw_dashed_line(tag+Vector2(36,4),at+Vector2(9,9),Color(z.color,0.65),1,6)
		draw_style_box(UI.plate(BASE,Color(z.color).lightened(0.1)),Rect2(tag-Vector2(8,21),Vector2(84,30)))
		_label(tag.x+4,tag.y,z.name,17,Color(z.color).lightened(0.45))
	if _on_sheet(game.goal) and game.goal != E.NONE and not game.investigating:
		var mark := _at(game.goal)+Vector2(9,9)
		_ring(mark,16,GOLD,3)
		draw_rect(Rect2(mark-Vector2(3,3),Vector2(6,6)),GOLD)
	elif left_col==0 and game.state == S.READY and game.journals.is_empty():
		draw_dashed_line(home+Vector2(22,9),_at(Vector2i(10,26))+Vector2(9,9),GOLD,2,7)
	for i in game.old_ledges:
		if _on_sheet(M.point(i)) and game.records[i]>0:
			_ring(_at(M.point(i))+Vector2(9,9),9,GOLD,3)
	if game.village and game.village.away and _on_sheet(game.reported):
		var mark := _at(game.reported)+Vector2(9,9)
		draw_circle(mark,24,Color(GLOW,0.16))
		_ring(mark,24,GLOW,3)
		if not fx.visible:
			_party(self,mark)
		if game.pending != E.NONE and _on_sheet(game.pending):
			var dest := _at(game.pending)+Vector2(9,9)
			draw_dashed_line(mark,dest,GOLD,2,6)
			draw_rect(Rect2(dest-Vector2(7,7),Vector2(14,14)),GOLD,false,2)
	if not fx.visible:
		_hazard(self)
	for i in game.resources.known:
		var p := M.point(i)
		if _on_sheet(p) and _show_site(i) and game.face!=i:
			_pin(_at(p)+Vector2(9,9),game.resources.known[i].kind,game.resources.remaining(i,game.village.day())>0)
	if hover>=0:
		draw_rect(Rect2(_at(M.point(hover)),Vector2(19,19)),TEXT,false,1)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	_draw_dispatch()
	if _show_site(hover) and tools.visible:
		_site_tip(hover)
	if draft.visible:
		_draw_draft()
	elif finale.visible:
		_draw_finale()
	elif book.visible:
		draw_rect(Rect2(0,0,1360,800),Color(0,0,0,0.7))
		_paper(Rect2(book.position,book.size))
		_ink(222,157,"山  行  录",33,CIN)
		var images := game.trip_plates[index]
		_art(images[picture],Rect2(222,189,270,178))
		_ink(222,411,"西山村    /    第 %02d 卷"%(index+1),18)
		_ink(222,448,"%s   /   %d · %d" % [["山前草图","顶板裂缝","落石封路","山中营地","天然溶洞","草木兽迹"][images[picture]],picture+1,images.size()],16)
		_seal(Vector2(423,532),0.95)
		draw_line(Vector2(510,123),Vector2(510,612),FRAME)
		_ink(530,144,"归 队 手 记",23,CIN)
		_ink(946,143,"滚动查看全卷",14)

func _draw_dispatch() -> void:
	var ready := game.state==S.READY
	var plate := 0 if ready else game.plate
	var title: String = ["山前候令","顶板开裂","落石封路","前线营地","发现溶洞","草木兽迹"][plate]
	if game.victory:
		title = "东西贯通"
	elif not ready and plate==0:
		title = "山中传讯"
	elif not game.danger() and plate in [1,2]:
		title = "险段纪要"
	_paper(Rect2(1034,108,294,654))
	_ink(1059,147,"西山村  ·  前线报房",17,CIN)
	_art(plate,Rect2(1053,165,256,171))
	_ink(1058,378,title,26)
	var status: String = F.STATUS[game.state]
	if game.eta>0:
		status = "令在途中   /   还需 %d 拍"%game.eta
	elif game.danger():
		status = "%d 拍后队长%s"%[game.delay,"卸顶清障" if game.state==S.CRACK else "清障"]
	elif game.delay>0:
		status += "   /   %d 拍"%game.delay
	_ink(1059,411,status,16,CIN)
	draw_line(Vector2(1059,429),Vector2(1305,429),FRAME)
	draw_multiline_string(font,Vector2(1059,458),game.bulletin,HORIZONTAL_ALIGNMENT_LEFT,244,16,5,INK)
	var info := "点图拟令，落印后发出。"
	var detail := "开挖可修路，借径可绕岩。"
	var area: Dictionary = M.ZONES[M.zone(game.base) if ready else game.last_region]
	if ready:
		info = area.name+" · "+area.rock
		detail = area.flora+" / "+area.fauna
	if game.danger():
		info = "支护保三格，耗 %d 木。" % game.brace_cost() if game.state==S.CRACK else "清障后继续原计划。"
		detail = "抢进失败约损 8 SAN。" if game.state==S.CRACK else "清障不重复产出山铁。"
	elif not ready:
		info = area.name+" · "+str(game.reported)+" 附近"
		detail = "约 %d SAN  ·  %d 拍前"%[game.report_san,game.clock-game.report_tick]
	draw_line(Vector2(1059,584),Vector2(1305,584),FRAME)
	_ink(1059,617,info,16)
	_ink(1059,647,detail,16)
	_ink(1059,693,"第 %02d 趟  ·  %s计划"%[game.journals.size()+1,F.PLANS[game.plan]],16,CIN)
	_ink(1059,727,"空格 停时     F 快进     L 卷宗",14)
	var hint := "点青色范围拟令，或从下方择一路向。右击已通道路可回探支线。"
	if game.danger():
		hint = "点图绕行会留下碎石。可按空格暂停，阅令时也会停时。"
	elif not ready:
		hint = "青圈为上次报位，金圈为目标。点青色范围拟改道令。"
	if ready and game.base.x>=35 and game.base.x<75:
		hint = "三岔口 (43,26) · 点上层 y20 寻木，直行 y26 采铁，下层 y29 走暗河。"
	if ready and game.base.x>=75 and game.base.x<90:
		hint = "三路合流 · 向东推进会回到第 26 行。回雷峡上方有一处绕行洞。"
	if game.gathering>=0:
		hint = "采集%s · 沿永久通路往返，采毕自动返村。" % game.resources.known[game.gathering].item
	elif ready and not game.resources.known.is_empty() and game.base.x<35:
		hint = "悬停看物产，点击拟采集令。右击回探，滚轮移图。"
	if game.victory:
		hint = "西山村与东麓之间已有通路。"
	_ink(42,668,"拟 令" if ready else "调 度",21,GOLD)
	_label(122,667,hint,16,TEXT)
	if hover>=0:
		var k := game.records[hover]
		var desc: String = "未回报" if k<0 else ("已通行" if k==0 else M.MATERIAL_NAMES[k])
		if game.camps.has(M.point(hover)):
			desc = "补给点"
		elif k==0 and game.team.mountain.arches.has(hover):
			desc = "木拱支护"
		_label(795,667,"%s  %s"%[str(M.point(hover)),desc],15,JADE)
	if game.village:
		var v = game.village
		var san: float = v.min_san() if ready else game.report_san
		var plan_text := "本趟已行 %d 拍"%(game.clock-game.started)
		if game.victory:
			plan_text = "山路已成"
		elif ready:
			var now := game.outlook()
			plan_text = "出发需 55 SAN、5 粮    ·    到前线约够凿 %d 格坚岩%s"%[now.cells,"，宜先休整" if now.tired else ""]
		_label(42,700,"队长 %s   /   五人    ·    最低 SAN %s%d    ·    %s"%[v.people[v.crew[0]].name,"" if ready else "约 ",roundi(san),plan_text],15,PAPER)

func _rubble(on: CanvasItem, a: Vector2) -> void:
	for part in [Rect2(1,11,8,7),Rect2(10,10,8,8),Rect2(5,3,9,8)]:
		on.draw_rect(Rect2(a+part.position,part.size),Color("#7a3a24"))
		on.draw_rect(Rect2(a+part.position,part.size-Vector2(2,2)),RUST)
