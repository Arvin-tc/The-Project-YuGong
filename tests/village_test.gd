extends SceneTree

const F=preload("res://field_orders.gd")
const V=preload("res://village_model.gd")
var s

func _initialize():
	call_deferred("_run")

func click(x:int,y:int):
	await process_frame
	await process_frame
	var e=InputEventMouseButton.new()
	e.position=Vector2(x,y)
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=true
	s._gui_input(e)

func _run():
	s=load("res://village.tscn").instantiate()
	root.add_child(s)
	var v=s.v
	for x in 10:
		for y in 10:
			assert(s.tile(s.screen(Vector2(x,y)))==Vector2i(x,y))
	await click(340,750)
	assert(s.mode=="build")
	await click(620,350)
	assert(s.placing==1)
	var old=v.stock.duplicate()
	assert(v.build(1,Vector2i(2,4))!="")
	assert(v.stock==old)
	await click(680,410)
	assert(s.mode=="detail" and s.chosen==9)
	await click(202,600)
	assert(v.sites[9].level==2)
	await click(622,600)
	assert(s.mode=="staff")
	await click(231,182)
	assert(v.people[0].job==9)
	await click(1160,103)
	await click(514,760)
	assert(s.mode=="list")
	await click(212,155)
	assert(s.chosen==0)
	s._upgrade()
	s._recruit()
	assert(v.people.size()==13)
	s._close()
	await click(639,755)
	assert(s.mode=="crew")
	await click(644,199)
	assert(s.slot==2)
	await click(202,554)
	assert(s.draft[2]==5)
	await click(1108,678)
	assert(v.crew==[0,1,5,3,4])
	assert(not v.set_crew([1,1,2,3,4]))
	await click(814,753)
	assert(s.mountain.visible)
	var f=s.mountain.game
	f.survey()
	for i in 12:f.tick()
	var food=v.stock[3]
	f.send_direction(Vector2i.RIGHT)
	assert(v.away and food-v.stock[3]==5 and f.dig_power==v.power(v.crew))
	assert(not v.assign(0,2) and not v.set_crew([0,1,2,3,4]))
	s._return()
	assert(not s.mountain.visible)
	var before=v.stock.duplicate()
	var at=v.people[0].location
	for t in 500:v.tick(0.05)
	assert(v.stock[0]>before[0] and v.people[0].location==at)
	for i in 300:f.tick()
	assert(f.state==F.State.WAIT)
	f.send_direction(Vector2i.RIGHT)
	assert(f.state==F.State.SENDING)
	var stone=v.stock[2]
	for i in 300:f.tick()
	f.recall()
	for i in 150:f.tick()
	assert(not v.away and v.people[0].job==9 and f.team.opened>0)
	assert(v.stock[2]==stone+f.team.opened)
	assert(f.journals[0].contains("阿山"))
	v.settle(999)
	assert(v.stock[2]==stone+f.team.opened)
	v.stock[3]=0
	f.send_direction(Vector2i.RIGHT)
	assert(not v.away and f.state==F.State.READY)
	s._go()
	s.mountain._switch()
	s.mountain.direct._sandbox()
	var lab=s.mountain.get_child(-1)
	lab.get_node("Header/Explore").pressed.emit()
	await process_frame
	assert(s.mountain.direct.visible and s.mountain.game==f)
	s.mountain._switch()
	s._return()
	assert(v.sites.size()==10 and v.stock[2]==stone+f.team.opened)
	print("PASS village UI, building, upgrade, workforce, recruitment, crew, food, round trip, settlement")
	quit()
