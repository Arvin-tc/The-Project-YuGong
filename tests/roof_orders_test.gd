extends SceneTree
const F = preload("res://field_orders.gd")
const S = F.State
const R = F.Response
const M = F.M
const C = preload("res://command.gd")
var c: C
var f: F

func _initialize() -> void:
	call_deferred("_run")

func until(state: int) -> void:
	for n in 600:
		if f.state==state:
			return
		c._process(0.25)
	assert(false,"timeout "+str(state)+" "+f.bulletin)

func choose(action: int) -> void:
	var b := c.safety[action-1]
	assert(b.visible and not b.disabled)
	b.pressed.emit()
	assert(c.draft.visible)
	c.seal.pressed.emit()
	c._process(0.55)
	assert(f.eta>0)
	for n in f.eta:
		c._process(0.25)

func _case(action: int) -> void:
	var scene = load("res://village.tscn").instantiate()
	root.add_child(scene)
	scene._go()
	c = scene.mountain
	c.set_process(false)
	f = c.game
	until(S.READY)
	c._send(Vector2i.RIGHT)
	until(S.READY)
	c._close()
	c._send(Vector2i.RIGHT)
	until(S.CRACK)
	await process_frame
	var m := f.team.mountain
	var i := f.face
	var p := M.point(i)
	var v = scene.v
	var opened := f.team.opened
	var mass := m.current_mass
	var wood: int = v.stock[1]
	var preview := f.records.duplicate()
	assert(p==Vector2i(20,26) and f.team.pos!=p and not f.victory)
	assert(not f.team.nav.get_id_path(f.team.pos,F.E.HOME).is_empty())
	print("action ",action," face ",p," risk ",f.risk," SAN ",v.min_san())
	match action:
		R.BRACE:
			choose(R.BRACE)
			assert(m.arches.has(i) and v.stock[1]==wood-4 and m.collapsed_count==0)
			assert(m.roof_span[i-M.WIDTH]==0)
		R.DROP:
			choose(R.DROP)
			await process_frame
			assert(f.state==S.BLOCKED and m.material[i]==M.CellKind.RUBBLE)
			assert(m.current_mass==mass and m.collapsed_count==1 and f.team.nav.is_point_solid(p))
			assert(f.records==preview)
			choose(R.CLEAR)
			for n in 30:
				if f.clearing<0: break
				c._process(0.25)
			assert(m.material[i]==0 and not f.team.nav.is_point_solid(p))
			assert(f.team.opened==opened and not f.debris.has(i))
		R.BACK:
			choose(R.BACK)
			assert(f.state==S.RETURN)
		R.PUSH:
			f.risk=100
			var san: float = v.min_san()
			choose(R.PUSH)
			assert(f.state==S.BLOCKED and v.min_san()<san-7)
			choose(R.BACK)
		R.NONE:
			f.order(p+Vector2i.DOWN)
			for n in f.eta: c._process(0.25)
			assert(f.bypass==i and f.planner.is_point_solid(p))
	until(S.READY)
	assert(not v.away and f.team.pos==F.E.HOME and f.bypass==-1)
	assert(m.current_mass+m.cleared_mass==m.initial_mass)
	if action in [R.BACK,R.PUSH]:
		assert(f.records[i]==M.CellKind.RUBBLE and not f.victory)
		for id in v.crew: v.people[id].san=95.0
		c._close()
		f.order(p)
		until(S.SIGNAL)
		assert(f.team.pos==p and f.team.opened==opened and not f.debris.has(i))
	scene.free()

func _run() -> void:
	for action in [R.DROP,R.BRACE,R.PUSH,R.BACK,R.NONE]:
		await _case(action)
	print("PASS face warning, supports, debris, detour, failed rush, evacuation and re-entry")
	quit()
