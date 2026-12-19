extends SceneTree
const F=preload("res://field_orders.gd")
const S=F.State
func run_lane(row: int):
	var f:=F.new()
	var v:=preload("res://village_model.gd").new()
	f.village=v
	f.prepare_map()
	assert(F.M.COUNT==4096 and not f.team.mountain.assessment.unstable())
	assert(f.team.mountain.material.size()==4096)
	for z in F.M.ZONES:
		assert(F.M.ZONES[F.M.zone(Vector2i(z.x,z.y))].name==z.name)
	for trip in 40:
		for t in 600:
			if v.stock[3]>=5 and v.min_san()>=79: break
			v.tick(0.25)
		if f.base.x>=35:
			f.order(f.pass_target(row if f.base.x<75 else 26))
		else:
			f.send_direction(Vector2i.RIGHT)
		for t in 750:
			if f.state==S.READY:break
			if f.danger() and f.eta==0:
				f.respond(F.Response.CLEAR if f.state==S.BLOCKED else (F.Response.BRACE if v.stock[1]>=4 else F.Response.DROP))
			if f.state==S.SIGNAL and not f.eta:f.delay=1
			for j in 5:v.tick(0.05)
			f.tick()
		for k in [2,3,2,3]:v.upgrade(k)
		print(row, " / ",trip," ",v.day()," ",f.base," ",v.stock," ",v.ore," ",f.reason_back," ",f.region_events.keys())
		if f.victory:break
	assert(f.victory and not v.away)
	assert(f.region_events.has({20:3,26:4,29:5}[row]))
	assert(f.region_events.has(8))
	assert(f.team.mountain.initial_mass==f.team.mountain.current_mass+f.team.mountain.cleared_mass)
	print("PASS valley ",row," trips ",v.journeys," days ",v.day()," missed ",v.missed)

func _initialize():
	var lanes:=OS.get_cmdline_user_args()
	if lanes.is_empty():
		for row in [20,26,29]:
			run_lane(row)
	else:
		run_lane(int(lanes[0]))
	quit()
