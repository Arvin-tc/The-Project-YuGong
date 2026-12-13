extends SceneTree
const F = preload("res://field_orders.gd")
const S = F.State

func _initialize():
	call_deferred("_run")


func _until(m: F, state: int) -> void:
	for n in 1200:
		if m.state == state:
			return
		m.tick()
	assert(false, "Mission timed out")


func _run():
	var scene = load("res://command.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var m: F = scene.game
	assert(m.outline.is_empty() and m.journals.is_empty())
	scene._survey()
	scene._skip()
	for frame in 4:
		scene._process(0.01)
	assert(m.state == S.READY and not scene.skipping)
	assert(m.outline.size() == 24)
	var blank := m.records.duplicate()
	var sketch := m.outline.duplicate()
	m.order(Vector2i(61,26))
	assert(m.state == S.READY)
	for x in [10, 18]:
		m.order(Vector2i(x,26))
		assert(m.state == S.SENDING)
		var origin := m.team.pos
		for n in F.CONTACT_DELAY:
			m.tick()
		assert(m.team.pos == origin)
		_until(m,S.WAIT)
		assert(m.reached and m.team.pos == Vector2i(x,26))
		assert(m.records == blank and m.outline == sketch and m.journals.is_empty() and not m.victory)
	assert(m.remaining() == 0)
	m.order(Vector2i(15,26))
	assert(m.state == S.WAIT)
	scene._recall()
	_until(m,S.RETURN)
	while m.team.pos != F.E.HOME:
		assert(m.records == blank)
		scene._process(0.23)
	assert(scene.book.visible and m.journals.size()==1 and not m.victory)
	assert(m.team.trips == 1 and m.records != blank)
	assert("效率翻倍" in m.journals[0] and m.base.x == 18)
	scene._close()
	m.send_direction(Vector2i.RIGHT)
	for i in 17:
		m.tick()
	var start := m.team.pos
	assert(start != F.E.HOME)
	scene._switch()
	scene._process(1.0)
	assert(scene.direct.visible and m.team.pos == start)
	scene._switch()
	assert(scene.tools.visible and not scene.direct.visible)
	m.recall()
	_until(m,S.READY)
	assert(m.journals.size()==2 and m.team.pos == F.E.HOME)
	scene._log()
	scene._turn(-1)
	assert(scene.page.text==m.journals[0])
	scene._close()
	m.send_direction(Vector2i.RIGHT)
	_until(m,S.WAIT)
	assert(m.clue != F.E.NONE and m.remaining() == 8)
	var old := m.records.duplicate()
	var found := m.team.found.size()
	m.follow_echo()
	_until(m,S.WAIT)
	assert(m.team.found.size() > found and m.records == old)
	m.recall()
	_until(m,S.READY)
	assert("耽搁" in m.journals[-1])
	var straight := F.new()
	straight.survey()
	_until(straight,S.READY)
	for trip in 6:
		for leg in 2:
			straight.send_direction(Vector2i.RIGHT)
			_until(straight,S.WAIT)
			assert(straight.spent <= F.BUDGET)
		straight.recall()
		_until(straight,S.READY)
		if straight.victory:
			break
	assert(straight.victory and straight.team.trips > 1)
	print("PASS echo detour, direct east crossing in ",straight.team.trips," expeditions")
	var blocked := F.new()
	blocked.survey()
	_until(blocked, S.READY)
	blocked.order(Vector2i(2,12))
	_until(blocked,S.WAIT)
	assert(not blocked.reached and blocked.detour <= 8 and blocked.team.opened < 9)
	blocked.recall()
	_until(blocked,S.READY)
	assert(blocked.team.pos == F.E.HOME and blocked.journals.size() == 1)
	print("PASS survey, delayed multi-orders, private field data, events, return, history, switch")
	quit()
