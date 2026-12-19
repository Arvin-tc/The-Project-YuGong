extends SceneTree
const F = preload("res://field_orders.gd")
const S = F.State
const C = preload("res://command.gd")
var c: C

func _initialize() -> void:
	call_deferred("_run")

func advance_to(state: int) -> void:
	for i in 600:
		if c.game.state == state:
			return
		c._process(0.25)
	assert(false, "Missing state %s · %s" % [state,c.game.bulletin])

func click_tile(p: Vector2i) -> void:
	var event := InputEventMouseButton.new()
	event.position = Vector2(40,143)+(Vector2(p)*19+Vector2(9,9))*0.8
	event.pressed = true
	event.button_index = MOUSE_BUTTON_LEFT
	c._gui_input(event)
	assert(c.draft.visible)
	c.seal.pressed.emit()
	c._process(0.55)

func _run() -> void:
	var scene = load("res://village.tscn").instantiate()
	root.add_child(scene)
	scene._go()
	c = scene.mountain
	c.set_process(false)
	advance_to(S.READY)
	c.orders[0].pressed.emit()
	assert(c.draft.visible)
	c.seal.pressed.emit()
	c._process(0.55)
	advance_to(S.WORK)
	await process_frame
	assert(c.camp.visible and not c.camp.disabled)
	c.pause_btn.pressed.emit()
	click_tile(Vector2i(12,26))
	var eta := c.game.eta
	c._process(0.25)
	assert(eta>0 and c.game.eta==eta and c.camp.disabled)
	c.pause_btn.pressed.emit()
	advance_to(S.SIGNAL)
	await process_frame
	assert(c.game.team.pos==Vector2i(12,26) and c.release.visible)
	c.camp.pressed.emit()
	assert(c.draft.visible)
	c.seal.pressed.emit()
	c._process(0.55)
	advance_to(S.REST)
	await process_frame
	advance_to(S.SIGNAL)
	assert(c.game.provisioned and c.camp.disabled)
	print("Camp ",c.game.base," SAN ",scene.v.min_san()," at ",c.game.clock)
	click_tile(Vector2i(18,26))
	advance_to(S.WORK)
	await process_frame
	assert(c.game.goal==Vector2i(18,26))
	advance_to(S.READY)
	assert(c.book.visible and not scene.v.away and c.game.road_steps>0)
	print(c.page.text)
	print("PASS village-to-mountain buttons, pause, map retarget, camp, onward order and journal")
	quit()
