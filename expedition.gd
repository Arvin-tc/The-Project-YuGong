extends RefCounted

const M = preload("res://pass_map.gd")
const K = M.CellKind
const HOME := Vector2i(2, 26)
const GOAL := M.GOAL
const MEMBERS := ["阿山", "石青", "木生", "小满", "长川"]
const NONE := Vector2i(-1, -1)
var mountain := M.Model.new(M.terrain())
var nav := AStarGrid2D.new()
var known := PackedByteArray()
var visible := PackedByteArray()
var interior := PackedByteArray()
var cave := PackedInt32Array()
var found := {}
var pos := HOME
var path: Array[Vector2i] = []
var face := NONE
var heading := Vector2i.ZERO
var returning := false
var connected := false
# A rope ledge passes behind one intact cell. It only belongs to this trip.
var ledge := -1
var message := ""
var phase := ""
var elapsed := 0
var opened := 0
var burst := 0
var steps_left := 0
var trips := 0
var echoes := {}


func _init(_seed_value := 1) -> void:
	known.resize(M.COUNT)
	visible.resize(M.COUNT)
	interior.resize(M.COUNT)
	cave.resize(M.COUNT)
	for i in M.COUNT:
		var p := M.point(i)
		interior[i] = int(M.ROWS[p.y][p.x] != "0")
	# Number each connected chamber once; only outdoor cells start revealed.
	var chamber := 0
	for i in M.COUNT:
		if not interior[i] or mountain.material[i] or cave[i]:
			continue
		chamber += 1
		var pending := [i]
		cave[i] = chamber
		while not pending.is_empty():
			var here: int = pending.pop_back()
			for j in mountain.neighbors[here]:
				if interior[j] and not mountain.material[j] and not cave[j]:
					cave[j] = chamber
					pending.append(j)
	nav.region = Rect2i(0, 0, M.WIDTH, M.HEIGHT)
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	nav.update()
	nav.fill_solid_region(nav.region)
	# Both approach areas are known, but the mountain between them is hidden.
	for i in M.COUNT:
		var p := M.point(i)
		if not interior[i] and _allowed(p):
			_reveal(i)
	_look()
	phase = "村口待命"
	message = "按 D 向东开挖，或点击亮起的岩壁指定任务。"


func _allowed(p: Vector2i) -> bool:
	var i := M.index(p)
	if i < 0 or M.is_anchor(i):
		return false
	# Rope travel inside the mountain. No climbing across the sky.
	return interior[i] != 0 or (p.y >= 24 and p.y <= 28 and (p.x <= 12 or p.x >= 120 or p.y == HOME.y))


func _reveal(i: int) -> void:
	known[i] = 1
	var p := M.point(i)
	if mountain.material[i] == K.AIR and _allowed(p):
		nav.set_point_solid(p, false)


func _look() -> bool:
	visible.fill(0)
	var queue := PackedInt32Array([M.index(pos)])
	var start := found.size()
	visible[queue[0]] = 1
	for depth in 5:
		var more := PackedInt32Array()
		for i in queue:
			_reveal(i)
			if cave[i]:
				found[cave[i]] = true
			if depth == 4 or (mountain.material[i] != K.AIR and i != ledge):
				continue
			for j in mountain.neighbors[i]:
				if visible[j] or not _allowed(M.point(j)):
					continue
				visible[j] = 1
				more.append(j)
		queue = more
	# A muffled echo is a clue, not a revealed tile or a navigable target.
	for offset in range(2, 6):
		var above := M.index(pos + Vector2i.UP * offset)
		if above >= 0 and cave[above] and not found.has(cave[above]):
			if not echoes.has(cave[above]):
				echoes[cave[above]] = pos
				if heading == Vector2i.RIGHT:
					stop()
					message = "上方有空响。按 W 向上探查，或按 D 继续东进。"
			break
	if not connected:
		if ledge >= 0:
			nav.set_point_solid(M.point(ledge),true)
		for x in range(GOAL.position.x, GOAL.end.x):
			for y in range(GOAL.position.y, GOAL.end.y):
				if not nav.get_id_path(HOME, Vector2i(x,y)).is_empty():
					connected = true
		if ledge >= 0:
			nav.set_point_solid(M.point(ledge),false)
		if connected:
			return true
	return found.size() > start


func stop() -> void:
	heading = Vector2i.ZERO
	face = NONE
	path.clear()
	returning = false
	phase = "村口待命" if pos == HOME else "前线待命"


func direct(d: Vector2i) -> void:
	stop()
	heading = d
	steps_left = burst
	phase = "定向探索"
	message = "逐格前进，发现新洞穴时停下。按 R 召回。"


func dispatch(p: Vector2i) -> void:
	var i := M.index(p)
	if not _allowed(p) or not known[i]:
		message = "目标不可达或尚未探明。请先探索相邻岩壁。"
		return
	var dig := mountain.material[i] != K.AIR
	var choices := mountain.neighbors[i] if dig else PackedInt32Array([i])
	var best: Array[Vector2i] = []
	for j in choices:
		var route := nav.get_id_path(pos, M.point(j))
		if not route.is_empty() and (best.is_empty() or route.size() < best.size()):
			best = route
	if best.is_empty():
		message = "没有已知通路，请先打通沿途岩层。"
		return
	stop()
	best.pop_front()
	path = best
	face = p if dig else NONE
	phase = "指定挖掘" if dig else "前往标记"
	message = "目标 %d, %d · 沿已知路线行进" % [p.x, p.y]


func recall() -> void:
	if pos == HOME:
		stop()
		message = "全员已在村口。"
		return
	dispatch(HOME)
	if pos != HOME:
		returning = true
		phase = "返村途中"
		message = "沿已开通的最短路线返回村庄。"


func step() -> void:
	if path.is_empty() and heading == Vector2i.ZERO and face == NONE:
		return
	elapsed += 1
	var target := pos + heading
	if not path.is_empty():
		target = path.pop_front()
	elif face != NONE:
		target = face
	var i := M.index(target)
	if not _allowed(target) or not known[i] or pos.distance_squared_to(target) != 1:
		stop()
		message = "抵达可探索边界，请调整方向。"
		return
	if i != ledge and mountain.material[i] != K.AIR:
		mountain.excavate(i, 6)
		phase = "凿岩施工"
		message = "%s · 剩余工作量 %d" % [M.MATERIAL_NAMES[mountain.material[i]], mountain.health[i]]
		if mountain.material[i] != K.AIR:
			return
		opened += 1
		_reveal(i)
	if heading != Vector2i.ZERO and steps_left > 0:
		steps_left -= 1
	pos = target
	if pos == face:
		face = NONE
	var was_connected := connected
	var previous_heading := heading
	var discovery := _look()
	if previous_heading != Vector2i.ZERO and heading == Vector2i.ZERO and not connected:
		return
	if connected and not was_connected:
		stop()
		message = "两侧已贯通！按 R 可沿通路返回。"
	elif discovery and not returning and heading != Vector2i.ZERO:
		stop()
		message = "发现天然洞穴！观察周围岩壁，重新选择方向。"
	elif heading != Vector2i.ZERO and burst > 0 and steps_left == 0:
		stop()
		message = "短探结束。观察新岩壁，再选方向或点击目标。"
	elif path.is_empty() and face == NONE and heading == Vector2i.ZERO:
		if returning:
			trips += 1
		stop()
		message = "全员已返村，探明的路线将保留。" if pos == HOME else "抵达目标，等待下一道指令。"
	elif heading != Vector2i.ZERO:
		phase = "定向探索"
		message = "探索中 · 点击已知格改派，按 R 召回。"
