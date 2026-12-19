extends Control

const V = preload("res://village_model.gd")
const UI = preload("res://pixel_ui.gd")
const FX = preload("res://crew_fx.gd")
const CENTER := Vector2(680,130)
const SHEETS := ["houses","fields","lumber","quarry","market","school"]
# Ground tones per season: base, light blade, dark blade, flower.
const GRASS := [
	["8fbd3f","b4d655","6f9f35","ffd9e6"],
	["5f9c38","86bd4a","47802f","fff2a0"],
	["8d8f3c","b3a94b","6c7432","e8893a"],
	["dfeaf0","ffffff","b9ccd8","c9dbe6"]]
const WILD := [
	["6f9f3a","8db64b","54812f","e9a9c0"],
	["48812f","699f3e","356827","d8cf6a"],
	["737638","94893f","59602c","c9652f"],
	["d0dee6","eef5f9","b4c6d2","bccfda"]]
const ROADS := [["d9b877","b08a4f"],["d2ae6c","a67f47"],["c79a5d","94693a"],["d3d6d4","a9b0b2"]]
var v := V.new()
var hover := V.NONE
var placing := -1
var chosen := -1

func screen(p: Vector2) -> Vector2:
	return CENTER + Vector2((p.x-p.y)*58,(p.x+p.y)*28)

func tile(at: Vector2) -> Vector2i:
	var d := at-CENTER
	return Vector2i(roundi(d.y/56+d.x/116),roundi(d.y/56-d.x/116))

func box(o: Vector2,x: float,y: float,w: float,h: float,c: Color) -> void:
	draw_rect(Rect2((o+Vector2(x,y)).round(),Vector2(w,h)),c)

# ---- ground textures, painted once per season and kept ----

static var _ground := {}

# Pixel diamond. 0 = owned land, 1 = wild land, 2 = path blob, 3 = outline, 4 = plain.
static func _diamond(kind: int, season: int, variant: int) -> Texture2D:
	var key := kind*100+season*10+variant
	if _ground.has(key):
		return _ground[key]
	var w := 30 if kind==2 else 78
	var h := 15 if kind==2 else 38
	var img := Image.create(w,h,false,Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = key*7919+11
	var tones: Array = ROADS[season] if kind==2 else (WILD if kind==1 else GRASS)[season]
	for y in h:
		var reach := (minf(y+0.5,h-y-0.5)/(h*0.5))*w*0.5
		if kind==2:
			# Rounder than a diamond, with a ragged rim.
			var t := (y+0.5)/h*2.0-1.0
			reach = sqrt(1.0-t*t)*w*0.5-rng.randf_range(0,1.6)
		for x in range(roundi(w*0.5-reach),roundi(w*0.5+reach)):
			var edge := minf(x-(w*0.5-reach),(w*0.5+reach)-x)
			var c := Color(tones[0])
			match kind:
				3:
					if edge > 4.0 and edge < reach*2:
						continue
					c = Color.WHITE
				4:
					c = Color.WHITE
				2:
					if rng.randf() < 0.07: c = c.lightened(0.18)
					elif rng.randf() < 0.06: c = Color(tones[1])
				_:
					# Broad soft patches with ragged rims, then a few single blades.
					var patch := sin(x*0.21+variant*1.9)+sin(y*0.43+x*0.07+variant*2.7)+rng.randf_range(-0.35,0.35)
					if patch > 1.0: c = c.lerp(Color(tones[1]),0.45)
					elif patch < -1.0: c = c.lerp(Color(tones[2]),0.4)
					var n := rng.randf()
					if n < 0.012: c = Color(tones[1])
					elif n < 0.026: c = Color(tones[2])
					if edge < 2.0:
						c = c.lerp(Color("f3e3a0") if season!=3 else Color("ffffff"),0.34 if kind==0 else 0.1)
			img.set_pixel(clampi(x,0,w-1),y,c)
	if kind < 2:
		# Tufts and flowers.
		for j in (6 if kind==0 else 12):
			var x := rng.randi_range(14,w-15)
			var span := (minf(x,w-x)/(w*0.5))*h*0.5-3
			var y := roundi(h*0.5+rng.randf_range(-span,span))
			var c := Color(tones[3 if j%4==0 else (1 if j%2 else 2)])
			for p in [Vector2i(x,y),Vector2i(x+(1 if j%2 else -1),y-1),Vector2i(x+(2 if j%2 else -1),y)]:
				if img.get_pixelv(p).a > 0:
					img.set_pixelv(p,c)
	_ground[key] = UI.crisp(ImageTexture.create_from_image(img))
	return _ground[key]

func ground(o: Vector2, kind: int, variant := 0, tint := Color.WHITE) -> void:
	var t := _diamond(kind,v.season(),variant)
	var size := t.get_size()*UI.ART
	draw_texture_rect(t,Rect2((o-size*0.5).round(),size),false,tint)

# The landscape changes only with the season, new land or a new building.
# The village keeps it on a child canvas, so Godot can reuse the drawing.
var scenery_only := false

func _draw() -> void:
	if scenery_only:
		landscape()

func scenery_state() -> Array:
	return [v.season(),v.land.size(),v.sites.size()]

func landscape() -> void:
	var season := v.season()
	var bg := UI.tex("bg_"+["spring","summer","autumn","winter"][season])
	draw_rect(Rect2(0,0,1360,800),Color(GRASS[season][0]))
	if bg:
		draw_texture_rect(bg,Rect2(0,78,1360,612),false)
	var soil: Color = [Color("8a5a33"),Color("7f5230"),Color("774a2c"),Color("8d9aa3")][season]
	for k in 10:
		# The raised rim of the village terrace, along the two front edges.
		for p in [Vector2(k,9),Vector2(9,k)]:
			for j in 4:
				ground(screen(p)+Vector2(0,14-j*3.5),4,0,soil.darkened(0.35 if j==0 else 0.07*(3-j)))
	for x in 10:
		for y in 10:
			var p := Vector2i(x,y)
			ground(screen(p),0 if v.land.has(p) else 1,(x*5+y*3)%4)
	_roads()
	for s in 19:
		for x in range(maxi(0,s-9),mini(9,s)+1):
			_wild(Vector2i(x,s-x))

# Footpaths follow the lanes the villagers really walk.
func _roads() -> void:
	var lanes := {}
	var hub: Vector2i = v.sites[0].door
	for b in v.sites:
		if b.kind == 4:
			hub = b.door
			break
	var ends: Array[Vector2i] = [Vector2i(20,10)]
	for b in v.sites:
		ends.append(b.door)
	for end in ends:
		for p in v.road.get_id_path(hub,end):
			lanes[p] = true
	var spots := {}
	for p: Vector2i in lanes:
		spots[screen((Vector2(p)-Vector2.ONE)*0.5)] = p
		for d in [Vector2i.RIGHT,Vector2i.DOWN]:
			if lanes.has(p+d):
				spots[screen((Vector2(p)+Vector2(d)*0.5-Vector2.ONE)*0.5)] = p
	for at in spots:
		ground(at+Vector2(0,2),2,0,Color(0.62,0.55,0.5))
	for at in spots:
		ground(at,2,(spots[at].x+spots[at].y*3)%4)

# Rocks, stumps and trees on unclaimed plots. Trees stay off plots that have
# village land behind them, so they never cover a building.
func _wild(p: Vector2i) -> void:
	if v.land.has(p):
		return
	var dice := (p.x*37+p.y*71+p.x*p.y*13)%12
	var winter := v.season()==3
	var o := screen(p)
	var open := true
	for d in [Vector2i(-1,0),Vector2i(0,-1),Vector2i(-1,-1),Vector2i(-2,-1),Vector2i(-1,-2),Vector2i(-2,-2)]:
		open = open and not v.land.has(p+d)
	var flip := (p.x+p.y*3)%2==0
	if dice < 4 and open:
		var kind: int = [[0,2,1,2],[0,1,1,0],[3,4,0,3],[5,6,5,6]][v.season()][dice]
		prop(kind,o+Vector2(dice*6-9,12),flip)
	elif dice < 6:
		prop(13 if winter else 7,o+Vector2(dice*16-76,10),flip)
	elif dice == 7 and not winter:
		prop(9,o+Vector2(8,10))
	elif dice < 10 and not winter:
		prop(8,o+Vector2(dice*9-80,10))

func prop(i: int, foot: Vector2, flip := false) -> void:
	UI.sprite(self,"decor",5,3,i,foot,flip)

func building(o: Vector2,k: int,level: int) -> void:
	if k == 1:
		UI.sprite(self,"fields",4,3,v.season()+4*(level-1),o+Vector2(0,34 if level==3 else 31))
	else:
		UI.sprite(self,SHEETS[k]+("_snow" if v.season()==3 else ""),3,1,level-1,o+Vector2(0,33))

func walker(p: Dictionary, portrait := false) -> void:
	var o := Vector2.ZERO if portrait else screen((p.location-Vector2.ONE)*0.5)
	o.x += (p.id%3-1)*5
	box(o,-9,-3,18,5,Color(0,0,0,0.25))
	var row := 0
	var flip := false
	var lift := 0.0
	var tool := 0
	var phase := 0.0
	if p.walking:
		var foot := FX.stride(v.time+p.id*0.31)
		row = [1,0,2][foot]
		lift = UI.ART if foot==1 else 0.0
		if not p.route.is_empty():
			var d: Vector2i = p.route[0]-p.cell
			flip = d.x-d.y < 0
			if d.x+d.y < 0:
				row += 3
	elif not portrait and p.job >= 0 and not p.outbound and p.wait > 0:
		tool = [0,1,2,3,0,0][v.sites[p.job].kind]
		phase = fposmod(v.time/FX.SWING+p.id*0.37,1.0)
		if tool:
			row = 7 if FX.struck(phase) else 6
		else:
			# Trading and reading: a small nod now and then.
			lift = UI.ART if phase > 0.75 else 0.0
	UI.sprite(self,"villagers",6,8,p.id%6+6*row,o+Vector2(0,1-lift),flip)
	if tool:
		var hand := o+Vector2(8 if row==7 else 4,-15)
		FX.tool(self,hand,phase,tool)
		var bits: Color = [Color("d8b04a"),Color("c98f52"),Color("9fb0b8")][tool-1]
		FX.chips(self,hand+Vector2(13,5),phase,p.id+floori(v.time/FX.SWING),bits)
	if p.id in v.crew and not portrait:
		box(o,-3,-43-lift,6,3,Color("ffca43"))
		box(o,-1.5,-40-lift,3,3,Color("ffca43"))

func draw_map() -> void:
	var items: Array = []
	for i in v.sites.size():
		var b := v.sites[i]
		items.append([screen(b.p).y, i])
	for p in v.people:
		if not v.busy(p.id):
			items.append([screen((p.location-Vector2.ONE)*0.5).y,-1-p.id])
	items.sort_custom(func(a,b): return a[0] < b[0])
	if chosen >= 0:
		ground(screen(v.sites[chosen].p),3,0,Color("ffe791"))
	for item in items:
		var i: int = item[1]
		if i < 0:
			walker(v.people[-1-i])
		else:
			var b := v.sites[i]
			building(screen(b.p),b.kind,b.level)
	_daylight()
	if Rect2i(0,0,10,10).has_point(hover):
		var p := screen(hover)
		var blocked := placing>=0 and (v.find_site(hover)>=0 or not v.land.has(hover))
		ground(p,3,0,Color("ff6a4d") if blocked else Color("fff3ac"))
		if placing>=0 and not blocked:
			building(p,placing,1)

# A light wash for dawn, dusk and night, with lamplight at the houses.
func _daylight() -> void:
	var hour := fmod(v.time,V.DAY)*24/V.DAY
	var night := maxf(smoothstep(18.5,21.0,hour),1.0-smoothstep(3.5,6.0,hour))
	var dusk := smoothstep(16.0,18.5,hour)*(1.0-smoothstep(18.5,21.0,hour))
	if night+dusk <= 0.01:
		return
	var view := Rect2(0,78,1360,612)
	draw_rect(view,Color(1.0,0.45,0.16,0.13*dusk))
	draw_rect(view,Color(0.05,0.09,0.27,0.34*night))
	for b in v.sites:
		if b.kind in [0,4,5]:
			var o := screen(b.p)+Vector2(0,-8)
			for j in 3:
				draw_circle(o,(34-j*9),Color(1.0,0.7,0.25,0.13*maxf(night,dusk)))
