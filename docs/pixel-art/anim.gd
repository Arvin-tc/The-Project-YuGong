extends SceneTree
# 把动画逐帧截下来拼成长条，方便检查。输出 ../art_raw/shots/anim.png。
# 每行依次：村民走路、村民干活、远征挖掘、顶板裂缝、塌方、营火、返村、练习场。
const F = preload("res://field_orders.gd")
const S = F.State
var strip := Image.create(1440,8*150,false,Image.FORMAT_RGBA8)

func _initialize() -> void:
	call_deferred("_run")

func grab(row: int, col: int, center: Vector2) -> void:
	for i in 2:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	var f := img.get_width()/1360.0
	var size := Vector2i(Vector2(90,72)*f)
	var at := Vector2i(center*f)-size/2
	var part := img.get_region(Rect2i(at,size).intersection(Rect2i(Vector2i.ZERO,img.get_size())))
	part.resize(part.get_width()*2,part.get_height()*2,Image.INTERPOLATE_NEAREST)
	strip.blit_rect(part,Rect2i(Vector2i.ZERO,part.get_size()),Vector2i(col*180,row*150))

func _run() -> void:
	var s = load("res://village.tscn").instantiate()
	root.add_child(s)
	await process_frame
	var v = s.v
	var c = s.mountain
	c.paused = true
	var who := -1
	for i in 2000:
		v.tick(0.05)
		for p in v.people:
			if p.walking and p.route.size() > 5: who = p.id
		if who >= 0: break
	for k in 8:
		await grab(0,k,s.screen((v.people[who].location-Vector2.ONE)*0.5)-Vector2(0,15))
		for i in 3: v.tick(0.05)
	who = -1
	for i in 4000:
		v.tick(0.05)
		for p in v.people:
			if p.job >= 0 and v.sites[p.job].kind == 3 and not p.walking and not p.outbound and p.wait > 3.0: who = p.id
		if who >= 0: break
	for k in 8:
		await grab(1,k,s.screen((v.people[who].location-Vector2.ONE)*0.5)-Vector2(0,15))
		for i in 2: v.tick(0.05)
	s._go()
	var g = c.game
	var seen := {}
	for t in 60000:
		for k in 5: v.tick(0.05)
		var row: int = {S.WORK:2,S.CRACK:3,S.BLOCKED:4,S.REST:5,S.RETURN:6}.get(g.state,-1)
		if row >= 0 and not seen.has(row) and g.reported.x > 4:
			seen[row] = true
			var spot: Vector2i = g.M.point(g.face) if g.danger() else g.reported
			c._focus(spot.x)
			c._sync()
			if row in [4,5]:
				c.fx.clock += 0.45
				await process_frame
				await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://").path_join("../art_raw/shots/"+("collapse" if row==4 else "rest")+".png").simplify_path())
				c.fx.clock -= 0.45
			for k in 8:
				await grab(row,k,Vector2(40,143)+(c._at(spot)-c.MAP+Vector2(9,-12))*0.8)
				c.fx.clock += 0.2 if row==4 else (0.12 if row==2 else 0.09)
		if seen.size() == 5: break
		if g.state == S.READY:
			if v.min_san() >= 80: g.order(g.pass_target(26))
		elif g.eta == 0 and v.away:
			if g.state == S.CRACK: g.respond(F.Response.DROP if not seen.has(4) else F.Response.BRACE)
			elif g.state == S.BLOCKED: g.respond(F.Response.CLEAR)
			elif g.state == S.SIGNAL and not g.provisioned: g.request_camp()
		g.tick()
	print("rows seen: ",seen.keys())
	c._switch()
	var d = c.direct
	d.paused = true
	for i in 400:
		d.world.direct(Vector2i.RIGHT)
		d.world.step()
		if d.world.phase == "凿岩施工" and d.world.opened > 3: break
	d.queue_redraw()
	for k in 8:
		await grab(7,k,d._at(d.world.pos)+Vector2(14,4))
		d.fx.clock += 0.09
	strip.save_png(ProjectSettings.globalize_path("res://").path_join("../art_raw/shots/anim.png").simplify_path())
	quit()
