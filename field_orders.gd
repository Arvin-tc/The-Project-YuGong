extends RefCounted

const E = preload("res://expedition.gd")
const M = E.M
enum State { UNSURVEYED, SURVEY, READY, SENDING, WORK, SIGNAL, RETURN, REST, CRACK, BLOCKED }
const STATUS := ["等待探查", "山前测绘中", "村口待命", "指令传递中", "执行任务中", "等待续令", "正在返村", "补给休整","顶板开裂","碎石封路"]
const CONTACT_DELAY := 7
var dig_power := 3
var village: RefCounted
var state := State.UNSURVEYED
var team: E
var planner := AStarGrid2D.new()
const PLANS := ["稳妥","常规","深入"]
const LIMIT := [7,12,14]
const RESERVE := [30,22,16]
var plan := 1
var start_san := 100.0
var reason_back := ""


# Orders travel independently of work. Only the last delivered position is drawn.
const WAIT_TICKS := 48
const REST_TICKS := 20
var pending := E.NONE
var eta := 0
var camp_request := false
var reported := E.HOME
var report_tick := 0
var camps := {}
var roads := {}
var provisioned := false
var supply_start := 0
var road_steps := 0
var original_base := E.HOME
var report_san := 0

const ARCH_WOOD := 4
# Timber is carried in from the village: one more load every 32 columns.
func brace_cost() -> int:
	return ARCH_WOOD*(1+floori(maxi(0,M.point(face).x)/32.0))

# Stone and iron per cleared cell. Hard ground builds, broken ground holds ore.
const HAUL := {
	M.CellKind.SOFT: Vector2i(0,1), M.CellKind.COMPACT: Vector2i(1,1), M.CellKind.GRAVEL: Vector2i(2,1),
	M.CellKind.ROCK: Vector2i(2,1), M.CellKind.BEDROCK: Vector2i(3,1),
	M.CellKind.FRACTURED: Vector2i(1,3), M.CellKind.WEAK: Vector2i(1,2)
}
var haul := Vector2i.ZERO

func haul_of(cleared: Dictionary) -> Vector2i:
	var total := Vector2i.ZERO
	for kind in cleared:
		total += HAUL.get(kind,Vector2i.ZERO)*cleared[kind]
	return total

const ROOF_WAIT := 48
enum Response { NONE, BRACE, PUSH, DROP, CLEAR, BACK }
const RESPONSES := ["","架设支护","冒险推进","主动卸顶","清理碎石","撤离"]
var response := Response.NONE
var face := -1
var risk := 0
var bypass := -1
var debris := {}
var clearing := -1

func danger() -> bool:
	return state in [State.CRACK,State.BLOCKED]

func _warn(i: int) -> bool:
	var m := team.mountain
	var roof := i - M.WIDTH
	if not village or roof < 0 or roof == team.ledge or m.material[roof] in [M.CellKind.AIR,M.CellKind.RUBBLE] or m.reinforced[roof]:
		return false
	# The arch also shelters two adjacent cuts along the same heading.
	for arch in m.arches:
		var d := (M.point(arch)-M.point(i)).abs()
		if d.y == 0 and d.x <= 2:
			return false
	var load := m.utilization(roof)
	if load < M.WARNING_RATIO and m.distance[roof]>=0:
		return false
	var knowledge: int = village.people[village.crew[0]].knowledge
	risk = clampi(roundi(40 + (load-M.WARNING_RATIO)*50) - knowledge,25,95)
	if m.distance[roof]<0:
		risk = 100
	face = i
	_illustrate(1)
	state = State.CRACK
	delay = ROOF_WAIT
	_report()
	var cause := "顶板承压过高"
	if m.distance[roof]<0:
		cause = "岩块已失去支承"
	elif m.span_ratio[roof] >= load:
		cause = "悬空跨度太大"
	elif m.bond_ratio[roof] >= load:
		cause = "岩层接缝松动"
	bulletin = "%s · %s，悬顶 %d 格。逾时将卸顶清障。" % [cause,M.MATERIAL_NAMES[m.material[roof]],m.roof_span[roof]]
	notes.append("%s · %s 冒进坍塌风险 %d%%。" % [str(M.point(i)),bulletin,risk])
	return true

func respond(choice: Response) -> void:
	if not danger() or eta or choice == Response.NONE:
		return
	if choice != Response.BACK and (state == State.BLOCKED) != (choice == Response.CLEAR):
		return
	if choice == Response.BRACE and village.stock[1] < brace_cost():
		bulletin = "木材不足，可卸顶、改道或撤离。"
		return
	response = choice
	eta = village.relay(village.crew)
	bulletin = RESPONSES[choice]+"令在途 · 队伍在安全侧等候。"

func _drop(shaken: bool) -> void:
	var m := team.mountain
	if not m.fall_at_face(face):
		return
	var p := M.point(face)
	team.nav.set_point_solid(p,true)
	team.nav.set_point_solid(M.point(face-M.WIDTH),true)
	_illustrate(2)
	debris[face] = true
	_observe()
	if shaken:
		village.strain(8.0)
		hazards += 10
	bulletin = ("冒进遇塌 · 全队受惊，整队需 10 拍。" if shaken else "安全卸顶 · 碎石堵住前路。")
	notes.append("%s · %s" % [str(p),bulletin])
	_report()

func _resume() -> void:
	face = -1
	response = Response.NONE
	state = State.WORK
	delay = 0
	work_start = clock

func _resolve() -> void:
	var choice := response
	response = Response.NONE
	if choice == Response.BACK:
		_return_order("依令放弃施工面")
		return
	if state == State.BLOCKED:
		clearing = face
		bulletin = "先清障再按原令推进 · 碎石不产山铁。"
		notes.append(bulletin)
		_resume()
		return
	var m := team.mountain
	if choice == Response.BRACE and village.stock[1] < brace_cost():
		bulletin = "木材已另作他用，请改令。逾时将卸顶清障。"
		delay = ROOF_WAIT
		return
	if choice == Response.BRACE:
		village.stock[1] -= brace_cost()
		m.arches[face] = true
		m.recalculate()
		hazards += 8
		bulletin = "架设木拱 · 耗 %d 木、8 拍，沿同层再保护两格。" % brace_cost()
	elif choice == Response.PUSH and abs(hash(Vector2i(seed_id,face))) % 100 >= risk:
		bulletin = "抢在落石前通过 · 这段顶板暂时稳住了。"
	else:
		_drop(choice == Response.PUSH)
		state = State.BLOCKED
		delay = 1 if choice == Response.NONE else ROOF_WAIT
		return
	notes.append("%s · %s" % [str(M.point(face)),bulletin])
	team._reveal(face)
	_observe()
	_resume()

func _clear_step() -> void:
	village.strain(0.12)
	team.mountain.excavate(clearing,dig_power)
	if team.mountain.health[clearing] == 0:
		team._reveal(clearing)
		debris.erase(clearing)
		bulletin = "碎石已清，通道恢复。"
		notes.append(bulletin)
		clearing = -1
		_observe()

func _end_bypass() -> void:
	if bypass >= 0:
		planner.set_point_solid(M.point(bypass),false)
		bypass = -1


func _report() -> void:
	last_region = M.zone(team.pos)
	reported = Vector2i(roundi(team.pos.x / 2.0)*2, roundi(team.pos.y / 2.0)*2).clamp(Vector2i.ZERO, Vector2i(M.WIDTH-1,M.HEIGHT-2))
	report_tick = clock
	if village:
		report_san = roundi(village.min_san()/5.0)*5

# The team keeps its notes private until it physically returns.
const Supplies = preload("res://gathering.gd")
var resources := Supplies.new()
var gathering := -1
var labor := 0

func gather_issue(i: int) -> String:
	if not village or state != State.READY or victory:
		return "队伍当前不能出发。"
	if not resources.known.has(i):
		return "此处尚无采集记录。"
	if resources.remaining(i,village.day())<=0:
		return "已采尽。"+resources.renewal(i)
	if records[i]!=0 or team.nav.get_id_path(E.HOME,M.point(i)).is_empty():
		return "缺少永久通路，请先开挖或清障。"
	if village.min_san()<55:
		return "最低 SAN 不足 55，请休养或换人。"
	if village.stock[3]<5:
		return "出发需要 5 粮。"
	return ""

func gather(i: int) -> void:
	var issue := gather_issue(i)
	if not issue.is_empty():
		bulletin = issue
		return
	order(M.point(i),true)

func _gather_step() -> void:
	var site: Dictionary = resources.known[gathering]
	if team.pos != goal:
		for step in 2:
			if team.path.is_empty() or team.nav.is_point_solid(team.path[0]):
				_return_order("旧路不通，未能采集")
				return
			if step and not _on_road(team.pos,team.path[0]):
				break
			team.pos = team.path.pop_front()
			road_steps += step
			if team.pos==goal:
				_report()
				bulletin = "已抵达 %s · 采集%s，需 %d 拍。" % [str(goal),site.item,labor]
				break
		if clock%16==0:
			_report()
		return
	labor -= 1
	village.strain(0.12)
	if labor>0:
		return
	var quantity := resources.take(gathering,village.day())
	var item: String = site.item
	if site.kind==Supplies.MINERAL:
		cargo.z += quantity
	else:
		collected[item] = quantity
	completed = 1
	sightings.append("定点采集 %s · %s ×%d" % [str(goal),item,quantity])
	_illustrate(5 if site.kind!=Supplies.MINERAL else 4)
	_return_order("已取得%s ×%d" % [item,quantity])

func can_send() -> bool:
	return gathering<0 and village != null and state in [State.WORK, State.SIGNAL, State.CRACK, State.BLOCKED] and eta == 0 and not victory

func _post(p: Vector2i, camp: bool) -> void:
	pending = p
	camp_request = camp
	eta = village.relay(village.crew) + floori(reported.distance_to(E.HOME)/6.0)
	bulletin = "军令在途 · 队长仍按原计划行动。"
	notes.append("第 %d 拍 · 发令%s" % [clock-started,"就地扎营" if camp else "转向 "+str(p)])

func request_camp() -> void:
	if team.ledge >= 0:
		bulletin = "绳径不能运送木料，返村后请先开通实路。"
		return
	if not can_send() or provisioned or danger():
		return
	_post(E.NONE,true)

func _deliver() -> void:
	_report()
	if response != Response.NONE:
		_resolve()
		return
	_end_bypass()
	if danger():
		if state == State.CRACK:
			_drop(false)
		if not camp_request and pending != M.point(face):
			bypass = face
			planner.set_point_solid(M.point(face),true)
			notes.append("改道 · 避开落石点 %s。" % str(M.point(face)))
		_resume()
	if camp_request:
		camp_request = false
		var wood := 0 if camps.has(team.pos) else 4
		if team.ledge >= 0:
			bulletin = "绳径无法运料，本次不能扎营。"
		elif team.pos == E.HOME or not team.interior[M.index(team.pos)]:
			bulletin = "队长拒绝扎营 · 尚未进入山体。"
		elif village.stock[1] < wood or village.stock[3] < 2:
			bulletin = "补给未发出 · 需 %d 木、2 粮。" % wood
		else:
			village.stock[1] -= wood
			village.stock[3] -= 2
			_illustrate(3)
			state = State.REST
			delay = REST_TICKS + team.nav.get_id_path(E.HOME,team.pos).size()
			bulletin = ("架设补给点" if wood else "重用补给点") + " · 送粮、整路并休整。"
		notes.append(bulletin)
		if state == State.REST:
			notes.append("村中拨出木材 %d、粮食 2，休整需 %d 拍。" % [wood,delay])
		return
	goal = pending
	pending = E.NONE
	investigating = false
	best_range = _range_to_goal()
	detour = 0
	state = State.WORK
	delay = 0
	work_start = clock
	bulletin = "队长接令 · 转向 %s，仍按原有补给和返程余量判断。" % str(goal)
	notes.append("第 %d 拍 · %s" % [clock-started,bulletin])

func _finish_rest() -> void:
	provisioned = true
	camps[team.pos] = true
	for p in team.nav.get_id_path(E.HOME,team.pos):
		roads[p] = true
	var before: float = village.min_san()
	for id in village.crew:
		var person: Dictionary = village.people[id]
		person.san = maxf(person.san,minf(80.0,person.san+30.0))
	# The field map expands around the camp, but survey records stay sealed.
	base = team.pos
	_route_bounds()
	spent = 0
	supply_start = clock
	_report()
	notes.append("补给点 %s · 最低 SAN %.0f → %.0f，村口至此已整路。" % [str(base),before,village.min_san()])
	state = State.SIGNAL
	delay = WAIT_TICKS
	goal = E.NONE
	reached = true
	bulletin = "休整完成 · 点青色范围续派，或让队长带队返村。"

func _on_road(a: Vector2i,b: Vector2i) -> bool:
	return roads.has(a) and roads.has(b)

func _return_step() -> void:
	if team.pos == E.HOME:
		return
	team.step()
	if not team.path.is_empty() and _on_road(team.pos,team.path[0]):
		team.step()
		road_steps += 1

func limit() -> int:
	return LIMIT[plan]

func _return_order(why: String) -> void:
	if state == State.CRACK:
		_drop(false)
	_end_bypass()
	face = -1
	clearing = -1
	response = Response.NONE
	if eta:
		why += " · 在途令作废"
	eta = 0
	camp_request = false
	pending = E.NONE
	reason_back = why
	state = State.RETURN
	delay = 0
	team.recall()
	bulletin = "队长决定返村 · " + why
	notes.append(bulletin)

# SAN the captain keeps in hand before counting the walk home.
func retreat_line() -> int:
	return RESERVE[plan] + maxi(0,12-village.people[village.crew[0]].knowledge)

# What the crew can still do on arrival at the front, in tiles of hard rock.
# Below four tiles a trip is mostly walking, and resting first pays off.
func outlook() -> Dictionary:
	var road := team.nav.get_id_path(E.HOME,base)
	var walk := 0.0
	for n in range(1,road.size()):
		walk += 0.5 if _on_road(road[n-1],road[n]) else 1.0
	var line := retreat_line()+maxi(0,road.size()-1)*0.12
	var spare: float = village.min_san()-line-walk*0.10
	var rock: float = ceilf(float(M.WORK[M.CellKind.ROCK])/village.dig_rate(village.crew))*(0.10+dig_strain())
	return {"line":ceili(line),"spare":maxi(0,floori(spare)),"cells":maxi(0,floori(spare/rock)),"tired":spare<rock*4 and village.min_san()<79.0}

func dig_strain() -> float:
	return [0.10,0.15,0.23][plan] + (0.07 if village.season()==3 else 0.0)

func _captain() -> bool:
	if not village:
		return false
	var home_path := team.nav.get_id_path(team.pos,E.HOME)
	var last_dist := maxi(0,home_path.size()-1)
	var return_san := last_dist*0.12 + hazards*0.5
	if village.min_san() <= retreat_line() + return_san:
		_return_order("为全队保留返程所需的精神余量")
		return true
	if clock-supply_start+last_dist+hazards >= 340:
		_return_order("补给不足，趁早撤离")
		return true
	return false


var spent := 0
var frontier := E.HOME
var base := E.HOME
var trail := {}
var clue := E.NONE
var investigating := false
var dispatch_note := ""
var work_start := 0
var goal := E.NONE
var seed_id: int
var clock := 0
var delay := 0
var outline := PackedInt32Array()
var records := PackedInt32Array()
var surveyed := PackedByteArray()
var journals: Array[String] = []
var notes := PackedStringArray()
var bulletin := "派人去山前探查，先带回一段山脊的草图。"
var reached := false
var best_range := 0
var detour := 0
var victory := false
var started := 0
var start_work := 0
var farthest := E.HOME.x
var hazards := 0
var bonus := 0
var completed := 0
var landmarks := {}
var materials := {}


func _init(number := 1) -> void:
	seed_id = number
	team = E.new(number)
	records.resize(M.COUNT)
	records.fill(-1)
	surveyed.resize(M.COUNT)
	planner.region = Rect2i(0, 0, M.WIDTH, M.HEIGHT - 1)
	planner.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	planner.update()
	for i in range(M.COUNT - M.WIDTH):
		planner.set_point_weight_scale(M.point(i), 20.0)
	_observe()


func _route_bounds() -> void:
	# A short cut through unworked rock can look cheaper than the known
	# switchback. Exclude cuts the captain is not authorised to make.
	for i in M.COUNT-M.WIDTH:
		var p := M.point(i)
		var old_path := records[i]==0 or trail.has(i) or old_ledges.has(i) or p==E.HOME
		planner.set_point_solid(p,i==bypass or (not old_path and not in_range(p)) or (surveyed[i] and not team._allowed(p)))

func _observe() -> void:
	# Only the team's local observations enter the planner. The village reads records.
	for i in range(M.COUNT - M.WIDTH):
		if not team.visible[i]:
			continue
		surveyed[i] = 1
		planner.set_point_weight_scale(M.point(i), 1.0 if i == team.ledge else 1.0 + ceilf(float(team.mountain.health[i]) / dig_power))
	for j in team.mountain.neighbors[M.index(team.pos)]:
		if not team._allowed(M.point(j)) and not M.is_anchor(j):
			planner.set_point_solid(M.point(j))


func _sketch(end: int) -> void:
	# One sample per four columns, rounded to two rows. Unknown ground stays blank.
	while outline.size() < mini(end, M.WIDTH):
		var x := outline.size()
		var y := 0
		while y < M.HEIGHT - 1 and not team.interior[M.index(Vector2i(x, y))]:
			y += 1
		for k in 4:
			outline.append(mini(30, roundi(y / 2.0) * 2))


var borrow_path := false
var old_ledges := {}
var sightings := PackedStringArray()
var collected := {}
var sites_seen := {}
var trip_plates: Array[PackedInt32Array] = []
var plates := PackedInt32Array()
var plate := 0
var discoveries := {}
var region_events := {}
var harvest_year := {}
var cargo := Vector3i.ZERO
var regional_news := ""
var just_found := false
var last_region := 0

func _region(p: Vector2i) -> void:
	var id := M.zone(p)
	var z: Dictionary = M.ZONES[id]
	if not discoveries.has(id):
		discoveries[id] = p
		sightings.append("初入%s · %s / %s / %s" % [z.name,z.flora,z.fauna,z.rock])
		regional_news = "初入%s · %s，见%s踪迹。" % [z.name,z.flora,z.fauna]
	if id==2 and p.x>=36 and not discoveries.has("fork"):
		discoveries["fork"] = p
		regional_news = "前方三岔 · 向上寻栈木，直行采山铁，下探暗河。"
		notes.append("白砾坪东口 (43,26) · 上栈道 y20，矿脊 y26，暗河 y29。三路在回雷峡前会合。")
	if p.x < z.x or (id in [3,4,5] and p.x>74):
		return
	# Renewable gathering follows the village year. Relics and ore are unique.
	var year: int = floori(village.day()/16.0) if village else 0
	if id in [0,1,2,3,5,6,8] and harvest_year.get(id,-1)<year:
		harvest_year[id] = year
		if year>0 or id not in [0,1]:
			collected[z.item] = collected.get(z.item,0)+1
			sightings.append("%s · %s / %s ×1" % [str(p),z.name,z.item])
		if id in [0,8] and region_events.has(id):
			cargo.x += 2
			sightings.append("新岁采集 · 野果折粮 2 份。")
	if region_events.has(id):
		return
	region_events[id] = p
	if id in [2,3,5,6]:
		resources.record(p,z.item,Supplies.TRACK,z.fauna+"活动留下的痕迹，可在附近寻找"+z.item+"。")
	elif id==4:
		resources.record(p,"山铁",Supplies.MINERAL,"岩壁露出红黑矿带，可开采山铁。")
	elif id==7:
		resources.record(p,z.item,Supplies.RELIC,"旧窑旁还散落着陶片。")
	elif id==8:
		resources.record(p,z.item,Supplies.PLANT,"野桃树下有落果。")
	just_found = true
	if id in [4,7]:
		collected[z.item] = 1
		sightings.append("%s · %s ×1" % [str(p),z.item])
	_illustrate(z.art)
	regional_news = "%s · %s。%s" % [z.name,z.event,z.note]
	notes.append(str(p)+" "+regional_news)
	match z.effect:
		"粮": cargo.x += z.amount
		"木": cargo.y += z.amount
		"铁": cargo.z += z.amount
		"凿": bonus += z.amount
		"阻": hazards += z.amount
		"水":
			hazards += z.amount
			bonus += 8


func _illustrate(n: int) -> void:
	plate = n
	if not plates.has(n):
		plates.append(n)

func prepare_map() -> void:
	if state == State.UNSURVEYED:
		_sketch(24)
		state = State.READY
		bulletin = "西坡草图已铺开。点选青色范围，或从下方选定方向拟令。"

func _find(p: Vector2i, category: String, item: String, note: String) -> void:
	var key := str(p)+item
	if sites_seen.has(key) or collected.has(item):
		return
	sites_seen[key] = true
	resources.record(p,item,Supplies.TRACK if category=="兽迹" else Supplies.PLANT,note)
	collected[item] = collected.get(item,0)+1
	sightings.append("%s  %s · %s ×1　%s" % [str(p),category,item,note])

func _note_trail(p: Vector2i) -> void:
	var i := M.index(p)
	if not team.interior[i]:
		if p.x==5 and p.y>=24:
			_find(p,"草木","松果","坡脚松林，树下散落松果。")
		if p.x==7 and p.y>=24:
			_find(p,"药草","车前草","潮湿石缝里长着一簇宽叶草。")
		if p.x==8 and p.y>=24:
			_find(p,"兽迹","雉羽","灌木下留着足印和斑羽。")
	elif M.zone(p)==1 and team.cave[i] and not collected.has("洞苔"):
		_find(p,"草木","洞苔","洞口滴水，岩壁上生着青苔。")
	elif M.zone(p)==1 and p.y<23 and not collected.has("蝠翼残骨"):
		_find(p,"兽迹","蝠翼残骨","石隙下见细碎翼骨。")

func survey() -> void:
	if state == State.UNSURVEYED:
		state = State.SURVEY
		delay = 12
		bulletin = "斥候正在西坡测绘。草图只能估计山势。"


# Only a confirmed, permanently connected cell can anchor a side survey.
# Departure and all travel costs still start at the village.
func refocus(p: Vector2i) -> bool:
	if state != State.READY or victory:
		return false
	var i := M.index(p)
	if i<0 or records[i]!=0 or team.nav.get_id_path(E.HOME,p).is_empty():
		bulletin = "请右击与村口相通的已测道路。临时绳径不能作为回探起点。"
		return false
	base = p
	frontier = p
	bulletin = "改从 %s 附近回探。仍从西山村出发，返村后恢复最东端前线。" % str(p)
	return true

func in_range(p: Vector2i) -> bool:
	if not planner.region.has_point(p):
		return false
	var delta := (p - base).abs()
	return delta.x + delta.y <= limit()


# A waypoint, not an autopilot. Switching levels also consumes survey radius.
func pass_target(row: int) -> Vector2i:
	var y := clampi(row,base.y-limit(),base.y+limit())
	var reach := limit()-absi(base.y-y)
	return Vector2i(mini(M.GOAL.position.x,base.x+reach),y)

func send_direction(d: Vector2i) -> void:
	if state != State.READY:
		return
	var dest := frontier
	for step in limit():
		if not in_range(dest + d):
			break
		dest += d
	if dest == frontier:
		bulletin = "这个方向已到边界，请换方向。"
		return
	order(dest)


# An old echo may lie behind the front. Survey it from the road below it.
func echo_target() -> Vector2i:
	if state != State.READY or clue == E.NONE or (not in_range(clue) and not refocus(clue)):
		return E.NONE
	var p := clue + Vector2i.UP*4
	while not in_range(p) and p.y<clue.y:
		p.y += 1
	return p

func follow_echo() -> void:
	var p := echo_target()
	if p != E.NONE:
		order(p)
		investigating = state == State.SENDING


func order(p: Vector2i, harvest := false) -> void:
	if harvest and not gather_issue(M.index(p)).is_empty():
		return
	if victory or (state != State.READY and not can_send()):
		return
	if not planner.region.has_point(p) or p == E.HOME:
		bulletin = "请在基岩上方点选远征目标。"
		return
	if not harvest and not in_range(p):
		bulletin = "目标超出本次半径。请在青色范围内派令，返村交图后可延伸。"
		return
	if can_send():
		if danger() and p == M.point(face):
			bulletin = "请用下方命令处理险情，或点击其他目标绕行。"
			return
		_post(p,false)
		return
	if state == State.READY:
		if village:
			var reason: String = village.depart()
			if reason != "":
				bulletin = reason
				return
			dig_power = village.dig_rate(village.crew)
			start_san = village.min_san()
			_observe()
		spent = 0
		trail.clear()
		_route_bounds()
		started = clock
		original_base = base
		provisioned = false
		road_steps = 0
		supply_start = clock
		_report()
		start_work = team.opened
		notes.clear()
		materials.clear()
		sightings.clear()
		collected.clear()
		cargo = Vector3i.ZERO
		plate = 0
		plates.clear()
		completed = 0
	clue = E.NONE
	investigating = false
	dispatch_note = ""
	goal = p
	best_range = _range_to_goal()
	detour = 0
	if harvest:
		gathering = M.index(p)
		labor = Supplies.WORK[resources.known[gathering].kind]
		team.path = team.nav.get_id_path(E.HOME,p)
		team.path.pop_front()
		notes.append("采集令 · 沿旧路前往 %s，采集%s。" % [str(p),resources.known[gathering].item])
	else:
		notes.append("受命前往 %s 附近。" % str(p))
	state = State.SENDING
	delay = village.relay(village.crew) if village else CONTACT_DELAY
	bulletin = "命令已送出。队长将根据现场岩层自行选择路线。"


func _events() -> void:
	for id in team.found:
		if landmarks.has(id):
			continue
		landmarks[id] = true
		notes.append("在 %s 附近发现天然洞穴。" % str(team.pos))


func _signal(success: bool) -> void:
	reached = success
	state = State.SIGNAL
	_report()
	delay = WAIT_TICKS if village else CONTACT_DELAY
	if just_found:
		bulletin = M.ZONES[M.zone(team.pos)].event + " · " + M.ZONES[M.zone(team.pos)].note
		return
	bulletin = ("已抵达" if success else "前路受阻") + (" · 可点图改令，逾时自主返村。" if provisioned else " · 可就地扎营或点图改令，逾时自主返村。")
	if success:
		completed += 1
	notes.append(("抵达 %s。" if success else "在 %s 停下，目标无法进入。") % str(team.pos))


func _range_to_goal() -> int:
	var delta := (goal - team.pos).abs()
	return delta.x + delta.y


func _advance(extra := false) -> void:
	just_found = false
	var duration := clock - work_start
	if not extra and duration > 0 and duration % 16 == 0:
		_report()
		bulletin = "传讯 · 仍在旧路上赶路。" if records[M.index(team.pos)] == 0 else "传讯 · 前方凿击声断续，仍在设法推进。"
	if team.pos == goal:
		_signal(true)
		return
	if planner.is_point_solid(goal):
		_signal(false)
		return
	var route := planner.get_id_path(team.pos, goal)
	if route.size() < 2:
		_signal(false)
		return
	var p := route[1]
	var i := M.index(p)
	var fast_step := _on_road(team.pos,p)
	if extra:
		if not fast_step:
			return
		road_steps += 1
	if not surveyed[i]:
		notes.append("前方尚未探明 "+str(p))
		_signal(false)
		return
	var fresh := records[i] != 0 and not trail.has(i) and p != E.HOME
	if fresh and not old_ledges.has(i) and (spent >= limit()+4 or not in_range(p)):
		_signal(false)
		return
	var kind := team.mountain.material[i]
	if borrow_path and team.ledge < 0 and kind in [M.CellKind.SOFT,M.CellKind.COMPACT,M.CellKind.GRAVEL,M.CellKind.FRACTURED,M.CellKind.WEAK] and team.mountain.health[i]==M.WORK[kind] and p.y==team.pos.y:
		team.ledge = i
		team.nav.set_point_solid(p,false)
		notes.append("%s · 沿背坡架绳借径，岩块保留，返村撤绳。" % str(p))
		dispatch_note = "发现侧坡窄径，已架绳绕过岩块。本趟不能运料扎营。"
	if i == team.ledge:
		kind = 0
	if kind == M.CellKind.RUBBLE:
		clearing = i
		_clear_step()
		return
	if kind and team.mountain.health[i] == M.WORK[kind] and M.WORK[kind] >= 60:
		_report()
		bulletin = "传讯 · 岩面坚实。继续凿进耗神，可点选侧方目标绕行。"
	if kind:
		if village:
			village.strain(dig_strain())
		team.mountain.excavate(i, dig_power * (2 if bonus > 0 else 1))
		bonus = maxi(0, bonus - 1)
		if team.mountain.health[i]:
			_observe()
			return
		team.opened += 1
		materials[kind] = materials.get(kind, 0) + 1
		if _warn(i):
			return
		team._reveal(i)
	if fresh:
		trail[i] = true
		spent += 1
	var heard := team.echoes.size()
	var discovered := team.found.size()
	team.pos = p
	_note_trail(p)
	farthest = maxi(farthest, p.x)
	team._look()
	victory = team.connected
	_observe()
	_events()
	if team.found.size() > discovered:
		_illustrate(4)
		dispatch_note = "通道受阻，队伍正在清障。" if hazards else "风声变响，似乎有开阔地。"
	elif team.echoes.size() > heard:
		clue = p
		dispatch_note = "头顶有回声，值得向上追查。"
	_region(p)
	if not regional_news.is_empty():
		dispatch_note = regional_news
		regional_news = ""
	if not dispatch_note.is_empty():
		_report()
		bulletin = "传讯 · " + dispatch_note
		dispatch_note = ""
	# Known switchbacks may lead away from the goal. Count only new cuts
	# and new exploration against the eight-step detour allowance.
	var gap := _range_to_goal()
	if gap < best_range:
		best_range = gap
		detour = 0
	elif fresh:
		detour += 1
	if victory:
		_return_order("两侧已贯通，任务完成")
	elif p == goal or (investigating and team.found.size() > discovered):
		_signal(true)
	elif spent >= limit()+4:
		_signal(false)
	elif detour >= 8:
		notes.append("连续绕行八格未能接近目标，队长决定返村。")
		_signal(false)
	elif fast_step and not extra and not hazards:
		_advance(true)


func _publish() -> void:
	resources.publish()
	if gathering>=0 and not completed:
		notes.append("采集未完成，未动用该点储量。")
	gathering = -1
	if team.ledge >= 0:
		var ledge_point := M.point(team.ledge)
		old_ledges[team.ledge] = true
		team.nav.set_point_solid(ledge_point,true)
		planner.set_point_weight_scale(ledge_point,1.0+ceilf(float(team.mountain.health[team.ledge])/dig_power))
		team.ledge = -1
	borrow_path = false
	var fresh := 0
	for i in M.COUNT:
		if surveyed[i]:
			if records[i] < 0:
				fresh += 1
			records[i] = team.mountain.material[i]
	_sketch(farthest + 10)
	victory = team.connected
	var summary := PackedStringArray()
	for k in materials:
		summary.append("%s ×%d" % [M.MATERIAL_NAMES[k], materials[k]])
	team.trips = journals.size() + 1
	var lines := PackedStringArray([
		"第 %02d 次远征    /    全队五人归村" % team.trips,
		"历时 %d 拍    ·    抵达 %d 处    ·    新测 %d 格    ·    开挖 %d 格" % [clock - started, completed, fresh, team.opened - start_work],
		"、".join(summary), ""
	])
	if village:
		var team_names := PackedStringArray()
		for id in village.crew:
			team_names.append(village.people[id].name)
		haul = haul_of(materials)
		lines.append("队长 %s · %s计划 · 最低 SAN %.0f → %.0f" % [team_names[0], PLANS[plan],start_san,village.min_san()])
		village.settle(haul.x,haul.y)
		village.stock[3] += cargo.x
		village.stock[1] += cargo.y
		village.ore += cargo.z
		if cargo != Vector3i.ZERO:
			lines.append("沿途另获 · 粮 %d，木 %d，山铁 %d。" % [cargo.x,cargo.y,cargo.z])
		team_names.remove_at(0)
		lines.append("同行  " + "、".join(team_names))
		lines.append("领用 5 行粮，石料 +%d，山铁 +%d。" % [haul.x,haul.y])
	lines.append("\n山途见闻")
	if sightings.is_empty():
		lines.append("沿途未见新的标本。")
	else:
		lines.append_array(sightings)
		if village:
			for item in collected:
				village.specimens[item] = village.specimens.get(item,0)+collected[item]
	if not sightings.is_empty():
		plates.insert(0,5)
	if plates.is_empty():
		plates.append(0)
	trip_plates.append(plates.duplicate())
	lines.append("\n行程纪要")
	lines.append_array(notes)
	if road_steps:
		lines.append("整修路段快行，共节省 %d 拍。" % road_steps)
	clue = E.NONE
	for id in team.echoes:
		if not team.found.has(id):
			clue = team.echoes[id]
			lines.append("在 %s 上方听到空响，可再派队调查。" % str(team.echoes[id]))
	lines.append("西山村与东麓之间已有通路。" if victory else "带回沿途记录，已补绘村中地图。")
	journals.append("\n".join(lines))
	base = original_base
	# Extend from the easternmost confirmed walkable point, never the hidden tip.
	for i in records.size():
		var candidate := M.point(i)
		if records[i] == 0 and surveyed[i] and (candidate.x > base.x or (candidate.x == base.x and absi(candidate.y-26) < absi(base.y-26))):
			base = M.point(i)
	frontier = base
	state = State.READY
	goal = E.NONE
	bulletin = "远征结束 · 已归档最后一份测绘记录。" if victory else "远征日志已归档。可沿旧路再出发，或另选方向。"


func tick() -> void:
	if state in [State.UNSURVEYED, State.READY]:
		return
	clock += 1
	if village and village.away and state != State.REST:
		village.strain(0.42 if hazards>0 and state in [State.WORK,State.RETURN] else 0.10)
	if (state in [State.WORK, State.SIGNAL] or danger()) and _captain():
		return
	if eta > 0:
		eta -= 1
		if eta == 0:
			_deliver()
			return
		if state == State.SIGNAL or danger():
			return
	if delay > 0:
		delay -= 1
		if delay:
			return
	match state:
		State.SURVEY:
			_sketch(24)
			state = State.READY
			bulletin = "草图已送达。试试「向东推进」，也可点选青色范围内的目标。"
		State.SENDING:
			state = State.WORK
			work_start = clock
			bulletin = "队伍沿旧路前往采集%s。" % resources.known[gathering].item if gathering>=0 else "队伍已接令。抵达后将发回简讯，详情待返村。"
		State.CRACK, State.BLOCKED:
			_resolve()
		State.WORK:
			if gathering>=0:
				_gather_step()
			elif hazards > 0:
				hazards -= 1
			elif clearing >= 0:
				_clear_step()
			else:
				_advance()
		State.REST:
			_finish_rest()
		State.SIGNAL:
			_return_order("完成计划，带回测绘记录" if reached else "已至探索边界或前路受阻")
		State.RETURN:
			if hazards > 0:
				hazards -= 1
			elif team.pos != E.HOME:
				_return_step()
			if team.pos == E.HOME:
				_publish()
