extends Control

const V = preload("res://village_model.gd")
const CENTER := Vector2(680,130)
const COATS := ["c45e36","416992","e0a338","49846c","965365","7396a4"]
var v := V.new()
var hover := V.NONE
var placing := -1
var chosen := -1

func screen(p: Vector2) -> Vector2:
	return CENTER + Vector2((p.x-p.y)*58,(p.x+p.y)*28)

func tile(at: Vector2) -> Vector2i:
	var d := at-CENTER
	return Vector2i(roundi(d.y/56+d.x/116),roundi(d.y/56-d.x/116))

func box(o: Vector2,x: float,y: float,w: float,h: float,c: String) -> void:
	draw_rect(Rect2((o+Vector2(x,y)).round(),Vector2(w,h)),Color(c))

func quad(o: Vector2, points: Array, c: String) -> void:
	var pts := PackedVector2Array()
	for p in points:
		pts.append(o+Vector2(p[0],p[1]))
	draw_colored_polygon(pts,Color(c))

func diamond(o: Vector2,w: float,h: float,c: String) -> void:
	quad(o,[[0,-h],[w,0],[0,h],[-w,0]],c)

func pine(o: Vector2,scale_factor: float,autumn: bool) -> void:
	draw_set_transform(o,0,Vector2.ONE*scale_factor)
	var a := Vector2.ZERO
	diamond(Vector2(5,0),21,7,"47644980")
	box(a,-3,-26,6,27,"644936")
	for i in 3:
		var w := 18-i*4
		var y := -9-i*12
		quad(a,[[-w,y],[0,y-29],[w,y],[0,y+5]],"a55c32" if autumn else "255849")
		quad(a,[[-w,y],[0,y-29],[3,y-5],[-6,y+1]],"edac42" if autumn else "4e8860")
		box(a,-6,y-10,6,3,"f8cc65" if autumn else "81ad65")
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)

# Scenery is some 4,000 shapes that change only with the season or new land.
# The village keeps it on a child canvas, so Godot can reuse the drawing.
var scenery_only := false

func _draw() -> void:
	if scenery_only:
		landscape()

func landscape() -> void:
	draw_rect(Rect2(0,0,1360,800),Color("b7d2bb"))
	for layer in 3:
		for x in range(0,1360,5):
			var y := 111+layer*41+int(32*sin(x*0.013+layer*3)+19*sin(x*0.027+layer)+5*sin(x*0.21))
			box(Vector2.ZERO,x,y,5,250,["91b4a0","719c87","547d66"][layer])
	box(Vector2.ZERO,0,226,1360,540,["759552","608943","b89154","c6dadd"][v.season()])
	for x in range(0,1360,23):
		var y := 240+sin(x*1.4)*12
		pine(Vector2(x,y),1.1+sin(x)*0.28,v.season()==2 or x%5==0)
	for j in 660:
		var o := Vector2((j*371)%1360,241+(j*1297)%480)
		box(o,0,0,5+j%5,3,"89a659" if j%3 else "658747")
	for x in range(0,1360,4):
		var y := 690-absf(x-680)*0.12+21*sin(x*0.016)
		box(Vector2.ZERO,x,y,4,68,"c9b26e")
		box(Vector2.ZERO,x,y+6,4,56,"438c89")
		box(Vector2.ZERO,x,y+11,4,43,"68b4aa")
		if x%32<12:
			box(Vector2.ZERO,x,y+20+x%17,4,3,"a7dad0")
	for side in [0,1]:
		for j in 32:
			var x := (j*71)%375
			var y := 264+(j*39)%357
			if x < absf(387-y)*1.65+69:
				pine(Vector2(x if side==0 else 1360-x,y),0.8+j%5*0.14,j%4==0)
	var mid := screen(Vector2(4.5,4.5))
	diamond(mid+Vector2(0,12),586,285,"795b3a")
	diamond(mid+Vector2(0,6),586,285,"ba975b")
	diamond(mid,586,285,"d7b572")
	for x in 10:
		for y in 10:
			var p := screen(Vector2(x,y))
			diamond(p,54,26,"987f45")
			if not v.land.has(Vector2i(x,y)):
				diamond(p-Vector2(0,2),54,26,["677457","546948","886647","8ba1aa"][v.season()])
				for j in 3:
					var rock := p+Vector2((x*13+y*7+j*17)%46-23,(x+j*7)%16-8)
					diamond(rock,6,3,"495a50")
					diamond(rock-Vector2(0,2),5,3,"a1a28a" if v.season()!=3 else "e2edf2")
				continue
			diamond(p-Vector2(0,2),54,26,["aabe65","98b05a","d9b555","e2eff2"][v.season()])
			for j in 4:
				var a := p+Vector2((x*17+y*5+j*19)%48-24,(y*7+j*11)%22-11)
				box(a,0,0,5,3,"7e994a")
				box(a,2,-2,2,3,"cfcc69")
			if (x+y*9)%7==0:
				box(p,15,-5,4,4,"fff2ad")
				box(p,22,0,4,4,"ffe4b1")

func house(o: Vector2,k: int) -> void:
	var roof: String = {0:"475664",4:"b85733",5:"276966",2:"855435"}[k]
	diamond(o+Vector2(5,3),49,22,"66512a73")
	quad(o,[[-30,-32],[5,-19],[5,16],[-30,2]],"e7bf79")
	quad(o,[[5,-19],[31,-32],[31,3],[5,16]],"a67443")
	for x in [-30,2,28]:
		box(o,x,-31,4,35 if x!=2 else 46,"68412b")
	box(o,-19,-13,12,19,"543429")
	box(o,-16,-10,6,10,"89512c")
	box(o,12,-15,10,10,"523929")
	box(o,14,-13,6,6,"ffdb70")
	quad(o,[[-44,-28],[-8,-52],[44,-29],[6,-12]],"55372c")
	quad(o,[[-44,-33],[-12,-58],[32,-43],[6,-17]],roof)
	quad(o,[[32,-43],[44,-33],[6,-17]],"383e41")
	for j in 6:
		draw_line(o+Vector2(-12+j*8,-57+j*2.7),o+Vector2(-42+j*9,-33+j*3),Color(roof).lightened(0.21),3)
	draw_line(o+Vector2(-15,-59),o+Vector2(34,-43),Color("e6b970"),4)
	for x in [-45,40]:
		box(o,x,-38,5,7,"694230")
		box(o,x,-41,5,4,"f3ca70")
	if k==0:
		for j in 3:
			var t := fmod(v.time*0.4 + j/3.0 + o.x/90.0,1.0)
			box(o,13+sin(t*4)*6,-48-29*t,5+t*4,5+t*3,"fcf2d27a")
	if k==4:
		for j in 5:
			box(o,-36+j*9,-15+j*3,9,10,"ffe2a0" if j%2 else "ca5033")
	if k==5:
		box(o,-37,-23,7,12,"f29444")
		box(o,32,-23,7,12,"f29444")
	if k==2:
		for j in 3:
			box(o,10,3+j*4,26,5,"734228")
			box(o,10,3+j*4,6,4,"e8b362")

func building(o: Vector2,k: int,level: int) -> void:
	match k:
		1:
			diamond(o,51,24,"8b6432")
			diamond(o,45,20,"dbe8ec" if v.season()==3 else "bb913e")
			for x in (0 if v.season()==3 else 6):
				for y in 5:
					var q := o + Vector2((x-y)*8-4,(x+y)*4-17)
					box(q,-1,-10,3,11,"717338")
					box(q,-3,-12,7,6,"edb833")
					box(q,-2,-13,4,3,"fff18b")
		3:
			diamond(o,47,22,"88715a")
			for j in 8:
				var a := o+Vector2((j*19)%54-28,(j*7)%20-8)
				quad(a,[[-12,2],[-8,-14],[4,-19],[13,-3],[4,5]],"606868")
				quad(a,[[-12,2],[-8,-14],[4,-19],[3,-6]],"b4b4a2")
			box(o,-27,-54,5,50,"77492d")
			box(o,-32,-54,48,6,"925c36")
			box(o,9,-48,2,19,"533327")
			box(o,4,-30,12,8,"d2a663")
		_:
			house(o,k)
	for j in level-1:
		diamond(o+Vector2(26+j*10,8),5,4,"fff09c")

func walker(p: Dictionary, portrait := false) -> void:
	var o := screen((p.location-Vector2.ONE)*0.5)
	if portrait:
		o = Vector2.ZERO
	var step := int(v.time*8+p.id)%2 if p.walking else 0
	o.x += (p.id%3-1)*5
	diamond(o,9,4,"453c3677")
	box(o,-5,-5,4,6-step*3,"41332c")
	box(o,1,-5,4,3+step*3,"41332c")
	o.y -= step
	box(o,-6,-15,12,11,"483331")
	box(o,-5,-15,10,9,COATS[p.id%6])
	box(o,-6,-10,12,2,"e8c28c")
	box(o,-5,-23,10,9,"f1be84")
	box(o,-6,-25,12,5,"362f2b")
	box(o,-2,-28,5,4,"362f2b")
	box(o,2,-19,2,2,"3a2822")
	if not portrait and not p.walking and p.job >= 0 and not p.outbound and p.wait > 0:
		var swing := sin(v.time*6+p.id)
		var end := o+Vector2(11+4*swing,-15+8*swing)
		draw_line(o+Vector2(3,-10),end,Color("#72432b"),3)
		box(end,-2,-2,6,4,"ddd6ac")
	if p.id in v.crew:
		box(o,-6,-23,12,2,"ffca43")

func draw_map() -> void:
	var items: Array = []
	for i in v.sites.size():
		var b := v.sites[i]
		items.append([screen(b.p).y, i])
	for p in v.people:
		if not v.busy(p.id):
			items.append([screen((p.location-Vector2.ONE)*0.5).y,-1-p.id])
	items.sort_custom(func(a,b): return a[0] < b[0])
	for item in items:
		var i: int = item[1]
		if i < 0:
			walker(v.people[-1-i])
		else:
			var b := v.sites[i]
			var o := screen(b.p)
			if i == chosen:
				diamond(o,58,28,"ffe791")
			building(o,b.kind,b.level)
	if Rect2i(0,0,10,10).has_point(hover):
		var p := screen(hover)
		diamond(p,56,27,"ef6546aa" if placing>=0 and (v.find_site(hover)>=0 or not v.land.has(hover)) else "fff3ac88")
		if placing>=0 and v.land.has(hover) and v.find_site(hover)<0:
			building(p,placing,1)
