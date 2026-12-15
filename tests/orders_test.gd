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
	var m: F = scene.game
	assert(m.outline.is_empty() and m.journals.is_empty())
	scene._survey()
	scene._skip()
	for frame in 4:
		scene._process(0.1)
	assert(m.state == S.READY and not scene.skipping and m.outline.size()==24)
	var blank := m.records.duplicate()
	var sketch := m.outline.duplicate()
	m.order(Vector2i(61,26))
	assert(m.state == S.READY)
	m.send_direction(Vector2i.RIGHT)
	assert(m.state == S.SENDING)
	var target := m.goal
	m.order(Vector2i(4,26))
	assert(m.goal==target)
	scene._sync()
	assert(scene.plan_btn.disabled)
	for n in F.CONTACT_DELAY:
		m.tick()
	assert(m.team.pos==F.E.HOME)
	_until(m,S.RETURN)
	assert(m.records==blank and m.outline==sketch and m.journals.is_empty())
	for frame in 200:
		if m.state==S.READY:
			break
		assert(m.records==blank)
		scene._process(0.25)
	assert(scene.book.visible and m.journals.size()==1 and not m.victory)
	assert(m.team.trips==1 and m.records!=blank and m.team.pos==F.E.HOME)
	assert("队长决定返村" in m.journals[0])
	scene._close()
	m.send_direction(Vector2i.RIGHT)
	for i in 17:
		m.tick()
	var start := m.team.pos
	assert(start!=F.E.HOME)
	scene._switch()
	scene._process(1.0)
	assert(scene.direct.visible and m.team.pos==start)
	scene._switch()
	_until(m,S.READY)
	scene._log()
	scene._turn(-1)
	assert(scene.page.text==m.journals[0])
	scene._close()
	for trip in 14:
		if m.victory:
			break
		m.send_direction(Vector2i.RIGHT)
		_until(m,S.READY)
	assert(m.victory and m.team.trips>1)
	print("PASS automatic return, fog, journal, practice, east crossing in ",m.team.trips," expeditions")
	quit()
