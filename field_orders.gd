extends RefCounted

const E = preload("res://expedition.gd")
const M = E.M
enum State { UNSURVEYED, SURVEY, READY, SENDING, WORK, SIGNAL, WAIT, RECALL, RETURN }
const STATUS := ["等待探查", "山前测绘中", "村口待命", "指令传递中", "执行任务中", "执行任务中", "等候新令", "召回令传递中", "正在返村"]
const CONTACT_DELAY := 7
var dig_power := 6
var village: RefCounted
var state := State.UNSURVEYED
var team: E
var planner := AStarGrid2D.new()
const BUDGET := 16
const LEG := 8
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
		planner.set_point_weight_scale(M.point(i), 7.0)
	_observe()


func _observe() -> void:
	# Only the team's local observations enter the planner. The village reads records.
	for i in range(M.COUNT - M.WIDTH):
		if not team.visible[i]:
			continue
		surveyed[i] = 1
		planner.set_point_weight_scale(M.point(i), 1.0 + ceilf(float(team.mountain.health[i]) / dig_power))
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


func survey() -> void:
	if state == State.UNSURVEYED:
		state = State.SURVEY
		delay = 12
		bulletin = "斥候正在西坡测绘。草图只能估计山势。"


func remaining() -> int:
	return BUDGET if state == State.READY else BUDGET - spent


func in_range(p: Vector2i) -> bool:
	if not planner.region.has_point(p):
		return false
	var delta := (p - base).abs()
	return delta.x + delta.y <= BUDGET


func send_direction(d: Vector2i) -> void:
	if state not in [State.READY, State.WAIT]:
		return
	var dest := frontier
	for step in mini(LEG, remaining()):
		if not in_range(dest + d):
			break
		dest += d
	if dest == frontier:
		bulletin = "这个方向已到边界，请换方向或召回。"
		return
	order(dest)


func follow_echo() -> void:
	if state != State.WAIT or clue == E.NONE or remaining() <= 0:
		return
	var p := clue + Vector2i.UP * 4
	while not in_range(p) and p.y < clue.y:
		p.y += 1
	order(p)
	if state == State.SENDING:
		investigating = true
		bulletin = "已令队长折回听到空响的地方，查明来源。"


func order(p: Vector2i) -> void:
	if state not in [State.READY, State.WAIT]:
		return
	if not planner.region.has_point(p) or p == E.HOME:
		bulletin = "请在基岩上方点选目标，返村请按 R。"
		return
	if remaining() <= 0:
		bulletin = "本次开拓额度已用完，请召回交图。"
		return
	if not in_range(p):
		bulletin = "目标超出本次半径。请在青色范围内派令，返村交图后可延伸。"
		return
	if state == State.READY:
		if village:
			var reason: String = village.depart()
			if reason != "":
				bulletin = reason
				return
			dig_power = village.power(village.crew)
			_observe()
		spent = 0
		trail.clear()
		started = clock
		start_work = team.opened
		notes.clear()
		materials.clear()
		completed = 0
	clue = E.NONE
	investigating = false
	dispatch_note = ""
	goal = p
	best_range = _range_to_goal()
	detour = 0
	notes.append("受命前往 %s 附近。" % str(p))
	state = State.SENDING
	delay = village.relay(village.crew) if village else CONTACT_DELAY
	bulletin = "命令已送出。队长将根据现场岩层自行选择路线。"


func recall() -> void:
	if state in [State.SENDING, State.WORK, State.SIGNAL, State.WAIT]:
		state = State.RECALL
		delay = village.relay(village.crew) if village else CONTACT_DELAY
		bulletin = "召回令已发出，等待确认。"


func _events() -> void:
	for id in team.found:
		if landmarks.has(id):
			continue
		landmarks[id] = true
		notes.append("在 %s 附近发现天然洞穴。" % str(team.pos))
		match (id + seed_id) % 4:
			0:
				hazards += 10
				notes.append("洞口涌水，排水耽搁 10 拍。")
			1:
				bonus += 10
				notes.append("拾得旧铁凿，接下来 10 次凿击效率翻倍。")
			2:
				bonus += 6
				notes.append("找到顺纹岩缝，接下来 6 次凿击效率翻倍。")
			3:
				hazards += 6
				notes.append("碎石滑落，清障耽搁 6 拍。")


func _signal(success: bool) -> void:
	reached = success
	state = State.SIGNAL
	delay = village.relay(village.crew) if village else CONTACT_DELAY
	if success:
		completed += 1
	notes.append(("抵达 %s。" if success else "在 %s 停下，目标无法进入。") % str(team.pos))


func _range_to_goal() -> int:
	var delta := (goal - team.pos).abs()
	return delta.x + delta.y


func _advance() -> void:
	var duration := clock - work_start
	if duration > 0 and duration % 16 == 0:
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
	if not surveyed[i]:
		_signal(false)
		return
	var fresh := records[i] != 0 and not trail.has(i) and p != E.HOME
	if fresh and (spent >= BUDGET or not in_range(p)):
		_signal(false)
		return
	var kind := team.mountain.material[i]
	if kind and team.mountain.health[i] == M.WORK[kind] and M.WORK[kind] >= 60:
		bulletin = "传讯 · 岩面坚实，可能需要多花些时间。"
	if kind:
		team.mountain.excavate(i, dig_power * (2 if bonus > 0 else 1))
		bonus = maxi(0, bonus - 1)
		if team.mountain.health[i]:
			_observe()
			return
		team.opened += 1
		materials[kind] = materials.get(kind, 0) + 1
		team._reveal(i)
	if fresh:
		trail[i] = true
		spent += 1
	var heard := team.echoes.size()
	var discovered := team.found.size()
	team.pos = p
	farthest = maxi(farthest, p.x)
	team._look()
	_observe()
	_events()
	if team.found.size() > discovered:
		dispatch_note = "通道受阻，队伍正在清障。" if hazards else "风声变响，似乎有开阔地。"
	elif team.echoes.size() > heard:
		clue = p
		dispatch_note = "头顶有回声，值得向上追查。"
	if not dispatch_note.is_empty():
		bulletin = "传讯 · " + dispatch_note
	# The captain may detour, but must request new orders after eight moves
	# without improving the closest approach to a possibly impossible target.
	var gap := _range_to_goal()
	if gap < best_range:
		best_range = gap
		detour = 0
	else:
		detour += 1
	if p == goal or (investigating and team.found.size() > discovered):
		_signal(true)
	elif spent >= BUDGET:
		_signal(false)
	elif detour >= 8:
		notes.append("连续绕行八格未能接近目标，队长决定暂停。")
		_signal(false)


func _publish() -> void:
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
		var stone := team.opened - start_work
		village.settle(stone)
		lines.append("同行  " + "、".join(team_names))
		lines.append("领用 5 粮食，交回 %d 石料。" % stone)
	lines.append_array(notes)
	for id in team.echoes:
		if not team.found.has(id):
			lines.append("在 %s 上方听到空响，可再派队调查。" % str(team.echoes[id]))
	lines.append("西山村与东麓之间已有通路。" if victory else "带回沿途记录，已补绘村中地图。")
	journals.append("\n".join(lines))
	# Extend from the easternmost confirmed walkable point, never the hidden tip.
	for i in records.size():
		if records[i] == 0 and M.point(i).x > base.x and surveyed[i]:
			base = M.point(i)
	frontier = base
	state = State.READY
	goal = E.NONE
	bulletin = "远征日志已归档。可沿旧路再出发，或另选方向。"


func tick() -> void:
	if state in [State.UNSURVEYED, State.READY, State.WAIT]:
		return
	clock += 1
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
			bulletin = "队伍已接令。抵达后将发回简讯，详情待返村。"
		State.WORK:
			if hazards > 0:
				hazards -= 1
			else:
				_advance()
		State.SIGNAL:
			state = State.WAIT
			if reached and not investigating:
				frontier = goal
			bulletin = "简讯 · " + ("抵达目标。" if reached else "推进受阻。") + dispatch_note
			bulletin += "请召回交图。" if spent >= BUDGET else "可续令或召回。"
		State.RECALL:
			team.recall()
			state = State.RETURN
			bulletin = "已接到回令，正沿旧路返村。"
		State.RETURN:
			if hazards > 0:
				hazards -= 1
			elif team.pos != E.HOME:
				team.step()
			if team.pos == E.HOME:
				_publish()
