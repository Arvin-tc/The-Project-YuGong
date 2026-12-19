extends RefCounted

const TYPES := ["民居", "稻田", "伐木场", "采石场", "集市", "学堂"]
const GOODS := ["铜钱", "木材", "石料", "粮食"]
const PRODUCT := [-1,3,1,2,0,-1]
const YIELD := [0,4,3,2,7,0]
const PRICE := [Vector3i(35,12,5),Vector3i(20,6,0),Vector3i(28,10,3),Vector3i(30,8,6),Vector3i(42,15,6),Vector3i(60,20,15)]
const NAMES := ["阿山","石青","木生","小满","长川","青禾","阿梅","大牛","阿竹","春桃","松柏","谷雨","秋实","平安","小蓉","春生","阿林","小溪","冬青","云娘","石头","陆遥","南星","文竹"]
const SKILL := ["凿岩","耕作","木工","经商","识岩","搬运"]
const SITE := [3,1,2,4,5,3]
const NONE := Vector2i(-1,-1)
var stock := [120,45,24,35]
var sites: Array[Dictionary] = []
var people: Array[Dictionary] = []
var crew := [0,1,2,3,4]
var away := false
var road := AStarGrid2D.new()
var time := 0.0
var last_report := "开春了，派队挖山铁升级稻田，为冬季备粮。"
var journeys := 0

const DAY := 40.0
const DAYS := 4
const SEASONS := ["春","夏","秋","冬"]
const HARVEST := [1.0,1.25,1.75,0.0]
const LAND_COST := 3
var land := {}
var ore := 0
var specimens := {}
var appetite := 0.0
var harvest := 0.0
var missed := 0
# Meals owed right now. Capped, so one bad winter cannot slow the fields for years.
var hunger := 0
var purchases := 0
var today_food := 0
var yesterday_food := 0
var last_day := 0

func day() -> int:
	return floori(time / DAY)

func season() -> int:
	return floori(day() / float(DAYS)) % 4

func date_text() -> String:
	return "%d年 · %s%d日  %02d时" % [1+floori(day()/16.0),SEASONS[season()],day()%DAYS+1,floori(fmod(time,DAY)*24/DAY)]

func daily_need() -> float:
	return people.size() * (1.25 if season()==3 else 1.0)

func reclaim(p: Vector2i) -> String:
	if not Rect2i(0,0,10,10).has_point(p) or land.has(p):
		return "请选择未开垦的荒地"
	for d in [Vector2i.UP,Vector2i.DOWN,Vector2i.RIGHT,Vector2i.LEFT]:
		if land.has(p+d):
			if ore < LAND_COST:
				return "开垦需要 3 山铁，请先派队开挖。"
			ore -= LAND_COST
			land[p] = true
			return "已开垦一格，消耗 3 山铁。"
	return "请从已开垦土地的相邻格开始。"

func _subsistence(delta: float) -> void:
	appetite += daily_need()*delta/DAY
	time = snappedf(time+delta,0.000001)
	if day() != last_day:
		last_day = day()
		if day()%DAYS==0:
			purchases = 0
		yesterday_food = today_food
		today_food = 0
		for b in sites:
			b.crop = 0.0
	while appetite >= 1.0-0.0000001:
		appetite -= 1.0
		if stock[3] > 0:
			stock[3] -= 1
			missed = maxi(0,missed-1)
			hunger = maxi(0,hunger-1)
		else:
			missed += 1
			hunger = mini(people.size(),hunger+1)
			for p in people:
				p.morale = maxi(15,p.morale-2)
	for p in people:
		if busy(p.id):
			continue
		# Rest still helps on an empty stomach, at less than a third of the pace.
		p.san = minf(100.0,p.san + delta*(0.85 if stock[3]>0 else 0.26))
		if stock[3]>0:
			p.morale = minf(100.0,p.morale + delta*0.045)

func _farm(b: Dictionary, specialist: bool) -> void:
	# Output is limited by both the number of deliveries and the plot area.
	var cap: float = (4.0+2*(b.level-1))*HARVEST[season()]
	var amount := minf(cap-b.crop,(0.85 if specialist else 0.65)*HARVEST[season()]*(1+0.4*(b.level-1)))
	b.crop += amount
	harvest += amount
	var whole := floori(harvest+0.00001)
	stock[3] += whole
	today_food += whole
	harvest -= whole

func min_san() -> float:
	var lowest := 100.0
	for id in crew:
		lowest = minf(lowest,people[id].san)
	return lowest

func strain(amount: float) -> void:
	for id in crew:
		var p := people[id]
		p.san = maxf(0,p.san-amount*(1.18-p.morale*0.002))


func _init() -> void:
	road.region = Rect2i(0,0,21,21)
	road.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	road.update()
	for x in 10:
		for y in 10:
			road.set_point_solid(Vector2i(x*2+1,y*2+1))
	for spec in [[0,2,4],[0,5,6],[1,2,2],[1,1,3],[2,5,2],[3,7,3],[4,4,4],[5,3,7],[0,7,6]]:
		_add(spec[0],Vector2i(spec[1],spec[2]))
	for p in [Vector2i(3,4),Vector2i(4,5),Vector2i(5,5),Vector2i(4,3),Vector2i(5,3),Vector2i(6,3)]:
		land[p] = true
	for i in 12:
		_person([0,1,8][i%3],[5,2,4,6,7,3,2,5,4,6,7,3][i])

func _add(kind: int, p: Vector2i) -> void:
	land[p] = true
	sites.append({"crop":0.0,"kind":kind,"p":p,"level":1,"door":p*2+Vector2i(1,2)})

func _person(home: int, job: int) -> void:
	var i := people.size()
	var skill := i%6
	var start: Vector2i = sites[home].door
	people.append({"id":i,"name":NAMES[i],"home":home,"job":job,"skill":skill,
		"dig":4+(i*7)%6+int(skill==0)*4,"knowledge":3+(i*5)%8+int(skill==4)*3,
		"morale":70+(i*13)%29,"san":80+(i*9)%21,"cell":start,"location":Vector2(start),
		"route":[],"outbound":true,"progress":0.0,"wait":i*0.31,"walking":false})

func capacity() -> int:
	var n := 0
	for b in sites:
		if b.kind == 0:
			n += 3 + b.level
	return mini(n,NAMES.size())

func occupants(index: int, home := false) -> Array:
	var ids := []
	for p in people:
		if p["home" if home else "job"] == index:
			ids.append(p.id)
	return ids

func find_site(p: Vector2i) -> int:
	for i in sites.size():
		if sites[i].p == p:
			return i
	return -1

func pay(cost: Vector3i) -> bool:
	for j in 3:
		if stock[j] < cost[j]:
			return false
	for j in 3:
		stock[j] -= cost[j]
	return true

func build(kind: int, p: Vector2i) -> String:
	if not Rect2i(0,0,10,10).has_point(p) or find_site(p)>=0:
		return "请另选空地"
	if not land.has(p):
		return "请先开垦这块地"
	if kind==1 and ore<2:
		return "新稻田需要 2 山铁制作农具"
	if not pay(PRICE[kind]):
		return "材料或铜钱不足"
	if kind==1:
		ore-=2
	_add(kind,p)
	return ""

func upgrade(i: int) -> String:
	var b := sites[i]
	if b.level >= 3:
		return "已达最高等级"
	if ore < b.level*2:
		return "升级缺少山铁"
	if not pay(PRICE[b.kind] * b.level):
		return "材料或铜钱不足"
	ore -= b.level*2
	b.level += 1
	return ""

func recruit(i: int) -> String:
	if sites[i].kind != 0 or occupants(i,true).size() >= 3+sites[i].level or people.size() >= NAMES.size():
		return "这间民居已满，或全村已达 24 人上限"
	if stock[3]<4 or not pay(Vector3i(12,0,0)):
		return "招募需要 12 铜钱和 4 粮食"
	stock[3]-=4
	_person(i,-1)
	return ""

func busy(id: int) -> bool:
	return away and id in crew

func assign(id: int, i: int) -> bool:
	if busy(id) or (i>=0 and (sites[i].kind==0 or occupants(i).size()>=3+sites[i].level)):
		return false
	var p := people[id]
	p.job = i
	p.wait = 0.0
	p.route = []
	p.location = Vector2(p.cell)
	p.walking = false
	p.outbound = i>=0
	p.progress = 0.0
	return true

func set_crew(ids: Array) -> bool:
	if away or ids.size()!=5:
		return false
	for id in ids:
		if id<0 or id>=people.size() or ids.count(id)!=1:
			return false
	crew = ids.duplicate()
	return true

func power(ids: Array) -> int:
	var n := 0
	for id in ids:
		if id>=0:
			n += people[id].dig
	return maxi(1,roundi(n/5.0))

func dig_rate(ids: Array) -> int:
	return maxi(2,roundi(power(ids)*0.45))

func relay(ids: Array) -> int:
	var total := 0
	for id in ids:
		total += people[id].knowledge
	return clampi(10 - floori(total/12.0), 3, 9)

func depart() -> String:
	if min_san()<55:
		return "有人精神疲惫，最低 SAN 须恢复至 55 或换人。"
	if away or stock[3]<5:
		return "出发需要 5 粮食，请回村安排稻田生产。"
	stock[3]-=5
	away = true
	journeys += 1
	last_report = "五人出征，原岗位暂时停工，已拨 5 粮食。"
	return ""

func settle(stone: int, iron: int) -> void:
	if not away:
		return
	away = false
	stock[2] += stone
	ore += iron
	for id in crew:
		var p := people[id]
		p.cell = sites[p.home].door
		p.location = Vector2(p.cell)
		p.route = []
		p.wait = 0.0
		p.walking = false
		p.outbound = true
	last_report = "一队归村，石料 +%d，山铁 +%d，已复工。" % [stone,iron]

func tick(delta: float) -> void:
	_subsistence(delta)
	for p in people:
		if busy(p.id):
			continue
		if p.wait > 0:
			p.wait -= delta
			continue
		if p.route.is_empty():
			if p.job < 0 and p.cell == sites[p.home].door:
				continue
			var site := sites[p.job if p.outbound and p.job>=0 else p.home]
			p.route = road.get_id_path(p.cell,site.door)
			p.route.pop_front()
			p.progress = 0.0
		p.walking = not p.route.is_empty()
		if p.walking:
			p.progress += delta*3.6*(0.6 if hunger>0 else 1.0)
			p.location = Vector2(p.cell).lerp(Vector2(p.route[0]),minf(1.0,p.progress))
			if p.progress < 1.0:
				continue
			p.cell = p.route.pop_front()
			p.progress -= 1.0
			if not p.route.is_empty():
				continue
		p.walking = false
		if p.outbound and p.job>=0:
			var b := sites[p.job]
			var amount: int = YIELD[b.kind]*b.level + int(SITE[p.skill]==b.kind)
			if b.kind == 1:
				_farm(b,p.skill==1)
			elif b.kind == 5:
				p.knowledge = mini(20,p.knowledge+b.level)
			else:
				stock[PRODUCT[b.kind]] += amount
			p.wait = 4.0
		else:
			p.wait = 1.5
		p.outbound = not p.outbound
