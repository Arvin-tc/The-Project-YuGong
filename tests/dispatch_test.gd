extends SceneTree
const F = preload("res://field_orders.gd")
const S = F.State
const M = F.M
const E = F.E

func _initialize():
	call_deferred("_run")

func _run():
	var scene = load("res://village.tscn").instantiate()
	root.add_child(scene)
	scene._go()
	var c = scene.mountain
	c.set_process(false)
	var f: F = c.game
	var v = scene.v
	assert(f.state==S.READY and f.outline.size()==24)
	var food: int = v.stock[3]
	c.orders[0].pressed.emit()
	assert(c.draft.visible and not v.away and f.goal==E.NONE)
	await process_frame
	c._cancel()
	assert(not v.away and v.stock[3]==food)
	var start := f.team.mountain.material.duplicate()
	c.orders[0].pressed.emit()
	c.passage.pressed.emit()
	c.seal.pressed.emit()
	c._process(0.24)
	await process_frame
	assert(not v.away and v.stock[3]==food)
	c._process(0.30)
	assert(v.away and v.stock[3]==food-5 and not c.draft.visible)
	var ledge := -1
	for t in 600:
		c._process(0.25)
		if f.team.ledge>=0 and ledge<0:
			ledge = f.team.ledge
			assert(f.team.mountain.material[ledge]==start[ledge] and start[ledge]!=0)
			assert(not f.team.nav.is_point_solid(M.point(ledge)))
			assert(c.camp.disabled)
		if f.state==S.READY:
			break
	await process_frame
	assert(f.trip_plates[0].has(5) and f.trip_plates[0].has(4))
	c.next_picture.pressed.emit()
	await process_frame
	assert(c.picture==1)
	assert(ledge>=0 and not v.away and c.book.visible)
	assert(f.completed==1 and f.farthest>=14)
	assert(f.team.ledge==-1 and f.team.nav.is_point_solid(M.point(ledge)))
	assert(f.records[ledge]==start[ledge] and not f.victory)
	assert(v.specimens.has("车前草") and v.specimens.has("雉羽"))
	var n: int = v.specimens["车前草"]
	c._close()
	c.orders[0].pressed.emit()
	c._stamp()
	c._process(0.6)
	for t in 600:
		c._process(0.25)
		if f.state==S.READY:
			break
	assert(f.journals.size()==2 and v.specimens["车前草"]==n)
	assert(f.records[ledge]==0)
	c._close()
	assert(not f.refocus(Vector2i(101,26)))
	assert(f.refocus(M.point(ledge)) and f.base==M.point(ledge))
	c._focus(111)
	assert(c.left_col==64)
	var pointer := InputEventMouseMotion.new()
	pointer.position = Vector2(40,143)+Vector2(60.5,26.5)*19*0.8
	c._gui_input(pointer)
	assert(M.point(c.hover)==Vector2i(124,26))
	await process_frame
	c._reset()
	assert(c.left_col==0)
	var e := E.new()
	for x in range(E.HOME.x,E.GOAL.position.x+1):
		e.nav.set_point_solid(Vector2i(x,26),false)
	e.ledge = M.index(Vector2i(30,26))
	e._look()
	assert(not e.connected)
	e.ledge = -1
	e._look()
	assert(e.connected)
	print("PASS draft, seal, rope ledge, permanent road, discoveries and victory")
	quit()
