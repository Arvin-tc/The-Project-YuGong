extends SceneTree
const F = preload("res://field_orders.gd")
const G = F.Supplies
const S = F.State
const M = F.M

func _initialize():
	call_deferred("_run")

func _run():
	var scene = load("res://village.tscn").instantiate()
	root.add_child(scene)
	scene._go()
	var c = scene.mountain
	c.set_process(false)
	var f: F = c.game
	var v = f.village
	var p := Vector2i(7,26)
	var i := M.index(p)
	f.send_direction(Vector2i.RIGHT)
	for t in 600:
		assert(f.resources.known.is_empty())
		c._process(0.25)
		if f.state==S.READY:break
	assert(c.book.visible and f.resources.known[i].item=="车前草")
	c._close()
	c._filter(G.TRACK)
	assert(not c._show_site(i) and c._show_site(i+1))
	c._filter(-1)
	var click := InputEventMouseButton.new()
	click.position=Vector2(40,143)+(Vector2(p)*19+Vector2(9,9))*0.8
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	var food: int = v.stock[3]
	var herb: int = v.specimens["车前草"]
	var opened := f.team.opened
	f.team.nav.set_point_solid(p,true)
	f.gather(i)
	assert(not v.away and v.stock[3]==food)
	f.team.nav.set_point_solid(p,false)
	c._gui_input(click)
	assert(c.draft.visible and c.choice=="采 集 令" and not c.passage.visible)
	await process_frame
	c._cancel()
	assert(v.stock[3]==food and not v.away)
	f.base=Vector2i(50,26)
	assert(not f.in_range(p))
	c._gui_input(click)
	c._stamp()
	c._process(0.6)
	assert(v.away and v.stock[3]==food-5 and f.gathering==i)
	for t in 300:
		assert(v.specimens["车前草"]==herb)
		c._process(0.25)
		if f.state==S.READY:break
	assert(not v.away and f.team.opened==opened and v.specimens["车前草"]==herb+3)
	assert("定点采集" in f.journals[-1] and f.resources.remaining(i,v.day())==0)
	f.gather(i)
	assert(not v.away and f.resources.remaining(i,16)==3)
	c._close()
	await process_frame
	f.resources.record(Vector2i(6,26),"山铁",G.MINERAL,"露矿")
	f.resources.publish()
	for id in v.crew:v.people[id].san=95
	var ore: int = v.ore
	f.gather(i-1)
	for t in 300:
		f.tick()
		if f.state==S.READY:break
	assert(v.ore==ore+3 and f.resources.remaining(i-1,32)==6)
	f.gather(i+1)
	assert(v.away)
	v.people[v.crew[0]].san=12.0
	for t in 30:
		f.tick()
		if f.state==S.READY:break
	assert(not v.away and f.resources.remaining(i+1,v.day())==2)
	print("PASS markers, filters, fog, recall, stamp, yearly herbs, finite ore and old roads")
	quit()
