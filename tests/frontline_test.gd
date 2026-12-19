extends SceneTree
const F = preload("res://field_orders.gd")
const S = F.State
const V = preload("res://village_model.gd")
var m := F.new()
var v := V.new()

func step() -> void:
	for i in 5:
		v.tick(0.05)
	m.tick()

func until(state: int) -> void:
	for i in 600:
		if m.state == state:
			return
		step()
	assert(false,"Timed out in "+str(m.state)+" "+m.bulletin)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	m.village = v
	m.survey()
	until(S.READY)
	var blank := m.records.duplicate()
	m.send_direction(Vector2i.RIGHT)
	until(S.WORK)
	var old := m.goal
	var target := Vector2i(10,26)
	m.order(target)
	var ticks := m.eta
	assert(ticks>1 and v.away and not v.set_crew(v.crew))
	for i in ticks-1:
		step()
		assert(m.goal == old)
	step()
	assert(m.goal == target and m.eta == 0)
	until(S.SIGNAL)
	print("At ",m.team.pos," SAN ",v.min_san()," time ",m.clock," interior ",m.team.interior[F.M.index(m.team.pos)])
	assert(m.team.pos == target)
	m.request_camp()
	for i in m.eta-1:
		step()
	var wood: int = v.stock[1]
	step()
	assert(m.state == S.REST and v.stock[1]==wood-4)
	var before := v.min_san()
	until(S.SIGNAL)
	assert(m.camps.has(target) and m.base==target and m.roads.has(F.E.HOME))
	assert(v.min_san()>before and v.away and m.records==blank)
	m.request_camp()
	assert(m.eta==0)
	m.order(target+Vector2i(4,0))
	until(S.WORK)
	until(S.READY)
	print(m.journals[0])
	assert(m.road_steps>0 and not v.away and m.team.pos==F.E.HOME)
	assert(m.records!=blank and m.camps.has(target))
	for id in v.crew:
		v.people[id].san=95.0
	m.order(target)
	until(S.SIGNAL)
	assert(m.road_steps>0)
	m.request_camp()
	for i in m.eta-1:
		step()
	wood = v.stock[1]
	step()
	assert(m.state==S.REST and v.stock[1]==wood)
	until(S.SIGNAL)
	m.order(target+Vector2i.RIGHT)
	v.people[0].san = 15.0
	step()
	assert(m.state==S.RETURN and m.eta==0 and m.pending==F.E.NONE)
	until(S.READY)
	print("PASS delayed retarget, camp, relief, fog, crew, roads, reuse, captain override")
	quit()
