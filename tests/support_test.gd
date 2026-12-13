extends SceneTree

const M = preload("res://mountain.gd")
const K = M.CellKind


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var m := M.new()
	m.demo_map = true
	m.reset()
	var i := M.index(Vector2i(59, 29))
	var foot := i + M.WIDTH
	assert(not m.place(i, K.STONE_POST))
	assert(not m.place(i, K.BEAM))
	assert(not m.place(foot, M.FRAME))
	assert(not m.place(i - 59, M.FRAME))
	assert(m.place(foot, K.SUPPORT))
	var wood := m.bearing(foot)
	assert(m.place(i, K.BEAM))
	assert(m.cell_load[foot] == 5.0)
	assert(m.excavate(foot, 24))
	assert(m.distance[i] < 0)
	assert(m.place(foot, K.STONE_POST))
	assert(m.bearing(foot) > wood and m.distance[i] >= 0)
	m.advance()
	assert(m.material[i] == K.BEAM)
	m.reset()
	assert(m.place(foot - 1, K.SUPPORT))
	assert(not m.place(i, M.FRAME))
	assert(m.material[i] == K.AIR and m.material[foot + 1] == K.AIR)
	m.reset()
	assert(m.place(i, M.FRAME))
	assert(m.construction_cost == Vector3i(7, 0, 10))
	assert(m.material[foot] == K.AIR and m.material[i] == K.BEAM)
	assert(m.place(i - M.WIDTH, K.ROCK))
	assert(m.cell_load[foot - 1] > 2 and m.cell_load[foot + 1] > 2)
	assert(m.excavate(foot - 1, 24) and m.excavate(foot + 1, 24))
	m.advance()
	assert(m.collapsed_count == 4)
	m.reset()
	assert(m.construction_cost == Vector3i.ZERO)
	var scene = load("res://sandbox.tscn").instantiate()
	root.add_child(scene)
	scene._damage_demo()
	m = scene.model
	var center: int = scene.board.selected
	for t in 10:
		scene._step_once()
	var cost := m.construction_cost
	var current := m.current_mass
	scene.place_type.select(scene.place_type.get_item_index(M.REINFORCE))
	scene.board.hovered = center
	scene.board.hover_changed.emit()
	print(scene.legend.text)
	assert(scene.board.preview_valid and scene.preview.straining == 0)
	assert(scene.preview.damage[center] == 10.0)
	assert(m.damage[center] == 50.0 and m.straining == 1 and m.tick == 10)
	assert(m.construction_cost == cost and m.current_mass == current)
	scene._on_cell_clicked(center, false)
	assert(m.reinforced[center] and m.damage[center] == 10.0)
	assert(not m.place(center, M.REINFORCE))
	for t in 30:
		m.advance()
	assert(m.damage[center] == 10.0 and m.collapsed_count == 0)
	assert(m.excavate(center, 60) and not m.reinforced[center])
	print("PASS foundations, posts, beam, frame, demolition, preview, reinforcement")
	quit()
