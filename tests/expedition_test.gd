extends SceneTree
const E = preload("res://expedition.gd")
const M = E.M

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for n in range(1, 101):
		var m := E.new(n)
		assert(not m.connected and m.found.is_empty())
		assert(m.nav.get_id_path(E.HOME, E.GOAL.position).is_empty())
		for i in M.COUNT:
			if m.cave[i]:
				assert(not m.known[i])
	var scene = load("res://exploration.tscn").instantiate()
	root.add_child(scene)
	var team: E = scene.world
	team.dispatch(Vector2i(32,26))
	assert(team.path.is_empty() and team.face == E.NONE)
	scene._direct(Vector2i.RIGHT)
	for t in 100:
		team.step()
	assert(team.pos == E.HOME + Vector2i(5,0) and not team.heading)
	scene._stride()
	assert(team.burst == 0)
	scene._direct(Vector2i.RIGHT)
	for t in 200:
		team.step()
		if team.found.size():
			break
	assert(team.found.size() == 1 and team.heading == Vector2i.ZERO)
	var front := team.pos
	var opened := team.opened
	scene._recall()
	for t in 90:
		team.step()
	assert(team.pos == E.HOME and team.trips == 1)
	assert(team.known[M.index(front)] and not team.visible[M.index(front)])
	team.dispatch(front)
	for t in 90:
		team.step()
	assert(team.pos == front and team.opened == opened)
	for t in 400:
		if team.heading == Vector2i.ZERO:
			team.direct(Vector2i.RIGHT)
		team.step()
		if team.connected:
			break
	assert(team.connected and team.found.size() >= 2)
	print("PASS 100 starts, fog, chamber, recall, redispatch and crossing ",team.elapsed)
	quit()
