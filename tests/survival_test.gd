extends SceneTree

const V = preload("res://village_model.gd")
const F = preload("res://field_orders.gd")

func _initialize():
	call_deferred("_run")

func _year(invest: bool):
	var m := F.new()
	var v := V.new()
	m.village = v
	m.survey()
	var winter_food := 0
	var retreats := 0
	for t in 2560:
		if invest and m.state==F.State.READY and m.journals.size()<3 and v.stock[3]>=5 and v.min_san()>=55:
			m.send_direction(Vector2i.RIGHT)
		for i in 5:
			v.tick(0.05)
		var count := m.journals.size()
		m.tick()
		if count<m.journals.size():
			assert(v.min_san()<m.start_san and not v.away)
			if "精神" in m.reason_back:
				retreats+=1
			for k in [2,3,2,3]:
				v.upgrade(k)
		if t==1919:
			assert(v.season()==3)
			winter_food=v.stock[3]
	assert(v.day()==16 and v.season()==0)
	assert(winter_food-60==v.stock[3]-v.missed)
	if invest:
		assert(retreats>0 and v.missed==0 and m.journals.size()==3)
	else:
		assert(v.missed>0 and v.stock[3]==0)
	print("Year 1 / trips ", m.journals.size(), " winter stock ",winter_food," remaining ",v.stock[3]," shortage ",v.missed)

func _run():
	var s = load("res://village.tscn").instantiate()
	root.add_child(s)
	var v: V = s.v
	var c = s.mountain
	assert(v.land.size()==15)
	v.ore=3
	v.reclaim(Vector2i.ZERO)
	assert(v.ore==3)
	v.reclaim(Vector2i(2,3))
	assert(v.ore==0 and v.land.size()==16)
	c._process(0.25)
	s._go()
	c._speed()
	c._process(0.25)
	c._pause()
	s._return()
	c._process(0.25)
	assert(is_equal_approx(v.time,0.75))
	c._pause()
	c._survey()
	c._skip()
	c._process(0.25)
	assert(is_equal_approx(v.time,3.75) and c.game.state==F.State.READY)
	c._send(Vector2i.RIGHT)
	s._go()
	for frame in 10:
		c._process(0.25)
	s._return()
	assert(v.away and v.ore==0)
	for frame in 200:
		c._process(0.25)
		if not v.away:
			break
	assert(not v.away and v.ore>0 and c.book.visible)
	v.people[0].san=35.0
	var food: int=v.stock[3]
	c._send(Vector2i.RIGHT)
	assert(not v.away and food==v.stock[3])
	v.stock[3]=0
	v.stock[0]=300
	for i in 3:
		s._buy()
	assert(v.stock[3]==10 and v.stock[0]==140)
	_year(false)
	_year(true)
	print("PASS shared clock, land, emergency ration limit, SAN, captain, winter")
	quit()
