extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene = load("res://sandbox.tscn").instantiate()
	root.add_child(scene)
	scene.get_node("Toolbar/DamageDemo").pressed.emit()
	var m = scene.model
	var i: int = scene.board.selected
	print(scene.event_line.text)
	assert(not scene.running and m.damage[i] == 0)
	scene._toggle_run()
	scene._step_once()
	assert(not scene.running and m.tick == 1)
	for t in 9:
		scene._step_once()
	var saved: float = m.damage[i]
	assert(saved > 0 and m.collapsed_count == 0)
	print(scene.report.text)
	scene._on_cell_clicked(i + m.WIDTH, false)
	for t in 25:
		scene._step_once()
	assert(m.damage[i] == saved and m.straining == 0 and m.collapsed_count == 0)
	scene._damage_demo()
	for t in 30:
		scene._step_once()
		if m.collapsed_count > 0:
			break
	print("failure tick ", m.tick)
	assert(m.tick == 20 and m.collapsed_count == 1)
	scene._start_demo()
	for t in 12:
		if not scene.playing_demo:
			break
		scene._advance_simulation()
	assert(not scene.playing_demo and m.collapsed_count == 15)
	print("PASS single step, support, progressive failure, detached platform")
	quit()
