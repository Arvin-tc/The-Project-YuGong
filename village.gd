extends "res://village_art.gd"

const DARK := Color("#10282a")
const PANEL := Color("#1d3d3b")
const GOLD := Color("#ffd166")
const PALE := Color("#fff6d9")
const JADE := Color("#98e1ba")
const SOFT := Color("#bfd1c7")
var font: Font
var heading: Font
var mountain = preload("res://command.tscn").instantiate()
var mode := ""
var buttons: Array = []
var draft := []
var slot := 0
var page := 0
var note := ""

var mouse := Vector2.ZERO

var reclaiming := false
var scenery = preload("res://village_art.gd").new()
var scenery_key := []

func _ready() -> void:
	font = preload("res://sandbox.gd").get_ui_font()
	heading = UI.title_font(font)
	mountain.game.village = v
	mountain.hide()
	add_child(mountain)
	mountain.back_to_village.connect(_return)
	scenery.scenery_only = true
	scenery.v = v
	scenery.show_behind_parent = true
	scenery.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scenery)
	move_child(scenery,0)
	_sync_pause()

func _return() -> void:
	mountain.hide()
	_close()


func _sync_pause() -> void:
	mountain.set_process(mode == "")

func _process(_delta: float) -> void:
	scenery.visible = not mountain.visible
	if not mountain.visible:
		queue_redraw()
		var key: Array = scenery.scenery_state()
		if key != scenery_key:
			scenery_key = key
			scenery.queue_redraw()

func _open(panel: String) -> void:
	mode = panel
	reclaiming = false
	note = ""
	page = 0
	placing = -1
	hover = V.NONE
	if mode == "crew":
		draft = v.crew.duplicate()
		slot = 0
	_sync_pause()
	queue_redraw()

func _close() -> void:
	chosen = -1
	_open("")

func _go() -> void:
	_close()
	mountain.show()
	_sync_pause()

func _unhandled_key_input(e: InputEvent) -> void:
	if mountain.visible or not e.is_pressed() or e.is_echo():
		return
	match e.physical_keycode:
		KEY_ESCAPE: _close()
		KEY_SPACE:
			if mode == "":
				mountain._pause()
				_sync_pause()

func _gui_input(e: InputEvent) -> void:
	if mountain.visible or not e is InputEventMouse:
		return
	mouse = e.position
	hover = tile(mouse) if mode=="" else V.NONE
	if not e is InputEventMouseButton or not e.pressed:
		return
	if e.button_index == MOUSE_BUTTON_RIGHT:
		_close()
		return
	if e.button_index != MOUSE_BUTTON_LEFT:
		return
	for b in buttons:
		if b[0].has_point(mouse):
			b[1].call()
			accept_event()
			return
	if mode != "":
		return
	if reclaiming:
		v.last_report = v.reclaim(hover)
		return
	if placing >= 0:
		var error := v.build(placing,hover)
		if error != "":
			v.last_report = error
		else:
			v.last_report = V.TYPES[placing] + "落成。请安排人手或招募新居民。"
			_detail(v.sites.size()-1)
	else:
		var i := v.find_site(hover)
		if i<0:
			for j in v.sites.size():
				var center := screen(v.sites[j].p)
				if Rect2(center-Vector2(30,58),Vector2(60,58)).has_point(mouse):
					i=j
		if i>=0:
			_detail(i)

func _buy() -> void:
	if v.purchases<2 and v.stock[3] <= v.daily_need()*2 and v.pay(Vector3i(80,0,0)):
		v.stock[3] += 5
		v.purchases += 1
		v.last_report = "购入 5 粮"
	else:
		v.last_report = "铜钱不足或无需救济"

func _detail(i: int) -> void:
	chosen = i
	_open("detail")

func _place(k: int) -> void:
	_close()
	placing = k

func _select(id: int) -> void:
	if v.away:
		return
	var old := draft.find(id)
	if old>=0:
		draft[old] = draft[slot]
	draft[slot] = id
	slot = (slot+1)%5

func _save() -> void:
	if v.set_crew(draft):
		v.last_report = "编队已保存。出征时五人离岗，返村后自动复工。"
		_close()

func _job(id: int) -> void:
	var dest := chosen if v.people[id].job != chosen else -1
	note = "岗位已更新" if v.assign(id,dest) else "岗位已满或居民正在远征"

func _rect(r: Rect2,c: Color) -> void:
	draw_style_box(UI.plate(c,UI.BRONZE_LO),r)

func _title(x: int,y: int,t: String,sz: int) -> void:
	draw_string(heading,Vector2(x+2,y+2),t,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,Color(0,0,0,0.5))
	draw_string(heading,Vector2(x,y),t,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,GOLD)

func _txt(x: int,y: int,t: String,sz:=17,c:=PALE) -> void:
	draw_string(font,Vector2(x,y),t,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,c)

func _button(x:int,y:int,w:int,h:int,t:String,cb:Callable,accent:=false,sz:=17) -> void:
	var r := Rect2(x,y,w,h)
	var col := UI.GOLD if accent else UI.TEAL
	var lit := r.has_point(mouse)
	if lit:
		col = col.lightened(0.14)
	draw_style_box(UI.plate(col,UI.GOLD if lit else (UI.GOLD_LO if accent else UI.TEAL_HI.lightened(0.12))),r)
	draw_string(font,Vector2(x,y+h/2+sz*0.37),t,HORIZONTAL_ALIGNMENT_CENTER,w,sz,DARK if accent else PALE)
	buttons.append([r,cb])

func _cost(c: Vector3i) -> String:
	return "钱 %d   木 %d   石 %d" % [c.x,c.y,c.z]

func _describe(k: int,l: int) -> String:
	if k==0:
		return "可住 %d 人" % (3+l)
	if k==1:
		return ("冬季休耕" if v.season()==3 else "日产上限 %.2f"%((4+2*(l-1))*V.HARVEST[v.season()]))
	if k==5:
		return "到岗知识 +%d，上限 20" % l
	return "到岗%s +%d" % [V.GOODS[V.PRODUCT[k]],V.YIELD[k]*l]

func _draw() -> void:
	buttons.clear()
	if mountain.visible or not font:
		return
	draw_map()
	UI.bar(self,Rect2(0,0,1360,78),DARK)
	_title(38,36,"西山村",27)
	_txt(38,61,"愚公移山   /   村庄经营",14,SOFT)
	for j in 5:
		var x := 215+j*148
		var col: Color = [GOLD,Color("#e9c08d"),Color("#d3dfe2"),Color("#f3dc6b"),JADE][j]
		UI.icon(self,UI.ICONS[j],Vector2(x+3,40),36)
		_txt(x+28,31,"人口 / 床位" if j==4 else V.GOODS[j],14,SOFT)
		_txt(x+28,59,"%d / %d"%[v.people.size(),v.capacity()] if j==4 else str(v.stock[j]),23,col)
	UI.icon(self,"iron",Vector2(950,40),36)
	_txt(975,31,"山铁",14,SOFT)
	_txt(975,59,str(v.ore),23,GOLD)
	var winter_need := ceili(v.people.size()*1.25*V.DAYS)
	_txt(1034,31,"整冬口粮",14,SOFT)
	_txt(1034,59,str(winter_need),23,JADE if v.stock[3]>=winter_need else GOLD)
	_button(1122,19,90,40,"继续" if mountain.paused else "暂停",mountain._pause)
	_button(1224,19,98,40,"%d×"%mountain.speed,mountain._speed)
	UI.bar(self,Rect2(0,689,1360,111),DARK)
	_txt(34,719,"断粮 · 士气下降，通勤减速" if v.hunger>0 else v.last_report,16,GOLD if v.hunger>0 else JADE)
	_txt(34,757,v.date_text(),18,GOLD)
	_txt(34,782,"停时" if mountain.paused else "今日收粮 %d · 日耗 %.0f"%[v.today_food,v.daily_need()],14,SOFT)
	_button(761,696,175,33,"开垦 · 3 山铁",func(): _close(); reclaiming=true,false,15)
	if v.purchases<2 and v.stock[3]<=v.daily_need()*2:
		_button(510,696,231,33,"本季余%d次  80钱换5粮"%(2-v.purchases),_buy,false,15)
	_button(289,736,130,47,"建造",_open.bind("build"))
	_button(432,736,148,47,"建筑一览",_open.bind("list"))
	_button(593,736,153,47,"挖掘队  5人",_open.bind("crew"))
	_button(760,736,177,47,"进入挖山  →",_go,true)
	_txt(965,718,"东西贯通   /   山路已成" if mountain.game.victory else "一队   /   "+mountain.game.STATUS[mountain.game.state],16,GOLD)
	_txt(965,754,"远征中 · 五人离岗" if v.away else "最低 SAN %d · 出发需 55，宜 80 · 备粮 5"%int(v.min_san()),16)
	_txt(965,779,"已有新日志，进入挖山查看" if mountain.book.visible else "点建筑管理岗位与升级",14,SOFT)
	if (v.away or mountain.book.visible) and placing<0 and v.find_site(hover)<0:
		_rect(Rect2(377,88,606,44),DARK)
		var alert: String = "远征日志已送达，进入挖山查看。" if mountain.book.visible else mountain.game.bulletin
		_txt(394,116,alert,15,GOLD)
	if mode == "" and placing < 0:
		for i in v.sites.size():
			var b := v.sites[i]
			var pos := screen(b.p)
			if b.kind>0 and v.occupants(i).all(func(id): return v.busy(id)):
				_rect(Rect2(pos.x-24,pos.y-72,48,21),DARK)
				_txt(pos.x-17,pos.y-56,"缺工",14,GOLD)
	if reclaiming:
		_rect(Rect2(340,136,680,41),DARK)
		_txt(370,164,"点选与村地相邻的荒地 · 每格 3 山铁 · 右键结束开垦",17,GOLD)
	if mode != "":
		_modal()
	elif placing>=0:
		_rect(Rect2(346,89,668,42),DARK)
		_txt(370,117,"建造%s   /   %s    ·    点击空地放置    ·    右键取消"%[V.TYPES[placing],_cost(V.PRICE[placing])],17,GOLD)
	elif v.find_site(hover)>=0:
		var b := v.sites[v.find_site(hover)]
		_rect(Rect2(492,88,376,40),DARK)
		_txt(512,115,"%s   Lv.%d    ·    %s"%[V.TYPES[b.kind],b.level,_describe(b.kind,b.level)])

func _modal() -> void:
	draw_rect(Rect2(0,0,1360,800),Color("08151ac0"))
	UI.panel(self,Rect2(102,62,1156,674),DARK)
	var titles := {"build":"营建新屋","list":"建筑一览","detail":"建筑管理","crew":"挖掘队编制","staff":"安排岗位"}
	_title(144,111,titles[mode],28)
	_button(1145,81,76,39,"关闭",_close)
	match mode:
		"build":
			_txt(355,108,"选定建筑，再到村中点击空地。生产建筑需要安排居民。",16,SOFT)
			for k in 6:
				var x := 143+k%3*364
				var y := 152+floori(k/3.0)*267
				_rect(Rect2(x,y,345,244),PANEL)
				building(Vector2(x+77,y+103),k,1)
				_txt(x+142,y+55,V.TYPES[k],22)
				_txt(x+142,y+91,_describe(k,1),15,JADE)
				_txt(x+35,y+149,_cost(V.PRICE[k])+("  铁 2" if k==1 else ""),16,GOLD)
				_button(x+29,y+176,286,47,"选择位置",_place.bind(k))
		"detail":
			_detail_panel()
		"list":
			_txt(355,108,"共 %d 栋    ·    点击一行管理建筑"%v.sites.size(),16,SOFT)
			for j in 10:
				var i := page*10+j
				if i>=v.sites.size():
					break
				var b := v.sites[i]
				var y := 140+j*49
				var ids := v.occupants(i,b.kind==0)
				var active := ids.filter(func(id): return not v.busy(id))
				_button(144,y,1071,43,"",_detail.bind(i))
				_txt(166,y+28,"%02d     %s    Lv.%d"%[i+1,V.TYPES[b.kind],b.level])
				_txt(412,y+28,"地块 %s"%str(b.p),16,SOFT)
				_txt(615,y+28,_describe(b.kind,b.level),16,JADE)
				_txt(866,y+28,"居住 %d 人"%ids.size() if b.kind==0 else "在岗 %d / 编制 %d"%[active.size(),ids.size()])
				_txt(1130,y+28,"管理 ›",16,GOLD)
			_pages(v.sites.size(),10)
		"crew","staff":
			_roster()
	if note!="":
		_txt(147,649,note,16,GOLD)

func _detail_panel() -> void:
	var b := v.sites[chosen]
	var home: bool = b.kind==0
	var occupants := v.occupants(chosen,home)
	_rect(Rect2(145,151,320,409),PANEL)
	draw_set_transform(Vector2(304,330),0,Vector2(2.4,2.4))
	building(Vector2.ZERO,b.kind,b.level)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	_txt(200,442,"%s    Lv.%d"%[V.TYPES[b.kind],b.level],26,GOLD)
	_txt(193,493,_describe(b.kind,b.level),18,JADE)
	_txt(520,186,("住户" if home else "工作岗位")+"    %d / %d"%[occupants.size(),3+b.level],21)
	if occupants.is_empty():
		_txt(520,243,"还没有居民，请在下方安排。",18,SOFT)
	for j in occupants.size():
		var p := v.people[occupants[j]]
		var y := 220+j*50
		_rect(Rect2(518,y,666,42),PANEL)
		_txt(545,y+28,p.name)
		_txt(730,y+28,V.SKILL[p.skill],17,SOFT)
		_txt(946,y+28,"远征中" if v.busy(p.id) else _post(p),17,JADE)
	if b.level<3:
		_button(145,576,318,48,"升级   "+_cost(V.PRICE[b.kind]*b.level)+" 铁%d"%(2*b.level),_upgrade,true,15)
	else:
		_txt(225,603,"已达最高等级",18,GOLD)
	if home:
		_button(520,576,410,48,"招募新村民    ·    钱 12   粮 4",_recruit)
	else:
		_button(520,576,410,48,"调入或调离居民",_open.bind("staff"))
	_button(972,576,211,48,"全部建筑",_open.bind("list"))
	_txt(146,699,"稻田按到岗人数及田地上限收粮。春 100% · 夏 125% · 秋 175% · 冬停产，冬季口粮增加 25%。",16,SOFT)

func _upgrade() -> void:
	note = v.upgrade(chosen)
	if note=="":
		note = "升级完成"

func _recruit() -> void:
	note = v.recruit(chosen)
	if note=="":
		note = "新居民入住，可在工作建筑中安排岗位。"

func _post(p: Dictionary) -> String:
	if p.job<0:
		return "待分配"
	return "%s #%02d"%[V.TYPES[v.sites[p.job].kind],p.job+1]

func _pages(count: int, length: int) -> void:
	var total := ceili(float(count)/length)
	_button(710,666,88,40,"上一页",func(): page=maxi(0,page-1))
	_txt(815,692,"%d / %d"%[page+1,total])
	_button(878,666,88,40,"下一页",func(): page=mini(total-1,page+1))

func _roster() -> void:
	var team := mode=="crew"
	if team:
		_txt(350,108,"出征期间锁定编队" if v.away else "先选上方席位，再点下方村民。点选队内成员可交换席位。",16,SOFT)
		for j in 5:
			var x := 144+218*j
			var p := v.people[draft[j]]
			_button(x,137,201,127,"",func(): slot=j,j==slot)
			var color := DARK if slot==j else PALE
			_txt(x+16,165,"队长" if j==0 else "席位 %02d"%(j+1),14,color)
			_txt(x+16,204,p.name,24,color)
			_txt(x+16,241,"%s    挖掘 %d"%[V.SKILL[p.skill],p.dig],16,color)
			draw_set_transform(Vector2(x+160,226),0,Vector2.ONE*2)
			walker({"id":p.id,"location":Vector2.ONE,"walking":false},true)
			draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
		_txt(147,692,"开挖力 %d   ·   传令 %d 拍   ·   队长知识影响返程时机 · 五人离岗"%[v.dig_rate(draft),v.relay(draft)],17,JADE)
		if not v.away:
			_button(1005,662,208,46,"保存五人编队",_save,true)
	else:
		_txt(350,108,"调入%s #%02d  ·  点选已在岗者可调离"%[V.TYPES[v.sites[chosen].kind],chosen+1],17,SOFT)
		_button(1004,664,208,44,"返回建筑",_detail.bind(chosen))
	var top := 300 if team else 156
	var length := 7 if team else 10
	var xs := [164,293,485,617,756,886,996,1110]
	var headers := ["姓名","现岗位","专长","挖掘力","知识","士气","SAN","状态"]
	for j in xs.size():
		_txt(xs[j],top,headers[j],15,SOFT)
	for row in length:
		var id := page*length+row
		if id>=v.people.size():
			break
		var p := v.people[id]
		var y := top+12+row*45
		var status := "替换" if team else "调入"
		if team and id in draft:
			status = "席位 %d"%(draft.find(id)+1)
		if not team and p.job==chosen:
			status = "调离"
		if v.busy(id):
			status = "出征"
		var cells := [p.name,_post(p),V.SKILL[p.skill],p.dig,p.knowledge,int(p.morale),int(p.san),status]
		_button(144,y,1070,40,"",_select.bind(id) if team else _job.bind(id))
		for j in cells.size():
			_txt(xs[j],y+26,str(cells[j]),16,GOLD if j==7 else PALE)
	_pages(v.people.size(),length)
