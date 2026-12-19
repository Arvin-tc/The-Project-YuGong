extends SceneTree
# 给各个画面截图，方便和示意图对照。输出到 ../art_raw/shots/。
# 用法: godot --path . -s res://docs/pixel-art/shots.gd [-- spring autumn crew ...]
var want := OS.get_cmdline_user_args()
var dir := ProjectSettings.globalize_path("res://").path_join("../art_raw/shots").simplify_path()

func _initialize() -> void:
	call_deferred("_run")

func snap(name: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(name+".png"))
	print("shot ",name)

func on(name: String) -> bool:
	return want.is_empty() or name in want

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var s = load("res://village.tscn").instantiate()
	root.add_child(s)
	await process_frame
	var v = s.v
	s.mountain.paused = true
	for i in 400:
		v.tick(0.05)
	var names := ["spring","summer","autumn","winter"]
	for k in 4:
		if on(names[k]):
			v.time = 160.0*k+20.0
			await snap(names[k])
	if on("grown"):
		v.time = 160.0*2+31.0
		for x in 10:
			for y in range(2,8):
				v.land[Vector2i(x,y)] = true
		for i in v.sites.size():
			v.sites[i].level = 1+(i+1)%3
		v.sites[2].level = 3
		for spec in [[0,1,5],[4,6,6],[5,3,2],[2,8,4],[3,5,6],[1,0,4]]:
			v._add(spec[0],Vector2i(spec[1],spec[2]))
		await snap("grown")
		v.time = 160.0*3+20.0
		await snap("grown_winter")
		v.time = 20.0
		await snap("grown_spring")
	if on("night"):
		v.time = 160.0+38.0
		await snap("night")
	v.time = 20.0
	for m in ["build","list","crew"]:
		if on(m):
			s._open(m)
			await snap(m)
	if on("detail"):
		s._detail(0)
		await snap("detail")
	s._close()
	if on("practice") or on("sandbox"):
		s._go()
		s.mountain.paused = true
		s.mountain._switch()
		for i in 120:
			s.mountain.direct.world.direct(Vector2i.RIGHT)
			s.mountain.direct.world.step()
		s.mountain.direct.paused = true
		s.mountain.direct.queue_redraw()
		await snap("practice")
		s.mountain.direct._sandbox()
		await snap("sandbox")
		s.mountain.get_child(-1).leave_sandbox.emit()
		await process_frame
		s.mountain._switch()
		s._return()
	if ["start","mid","order","away","crack","journal","finale"].any(on):
		await mountain(s)
	quit()

# Plays real trips with the normal plan until the third journal, then on to victory.
func mountain(s) -> void:
	const F = preload("res://field_orders.gd")
	var v = s.v
	v.time = 20.0
	s._go()
	var c = s.mountain
	c.paused = true
	var g = c.game
	c._sync()
	if on("start"):
		await snap("start")
	var done := {}
	for t in 60000:
		for k in 5:
			v.tick(0.05)
		if g.state == F.State.READY:
			if g.victory:
				break
			if g.journals.size() == 3 and not done.has("mid"):
				done["mid"] = true
				c._focus(20)
				c._sync()
				if on("mid"):
					await snap("mid")
				if on("order"):
					c._lane(26)
					await snap("order")
					c._cancel()
			if v.min_san() >= 80:
				g.order(g.pass_target(26))
		elif g.eta == 0 and v.away:
			if g.state == F.State.CRACK:
				if on("crack") and not done.has("crack"):
					done["crack"] = true
					c._focus(g.M.point(g.face).x)
					c._sync()
					await snap("crack")
				if v.stock[1] >= g.brace_cost():
					g.respond(F.Response.BRACE)
			elif g.state == F.State.BLOCKED: g.respond(F.Response.CLEAR)
			elif g.state == F.State.SIGNAL:
				if on("away") and g.journals.size() >= 1 and not done.has("away"):
					done["away"] = true
					c._focus(g.reported.x)
					c._sync()
					await snap("away")
				if not g.provisioned and v.stock[1] >= 4 and v.stock[3] >= 2 and g.team.interior[g.M.index(g.team.pos)]: g.request_camp()
				elif g.provisioned: g.order(g.pass_target(26))
		g.tick()
	print("victory=",g.victory," trips=",g.journals.size())
	if on("journal"):
		c._log()
		await snap("journal")
	if on("finale"):
		c._log()
		c._close()
		await snap("finale")
