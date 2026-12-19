extends RefCounted
# 从切好的贴图推出更多画面：走路与挥镐帧、稻田三个等级、建筑的雪景版。
# 输入在 art_raw/cut/，输出到 art/。由 process.gd 在最后调用。

const SNOWY := ["houses","lumber","quarry","market","school"]
var cut := ""
var rng := RandomNumberGenerator.new()

func make_all() -> void:
	rng.seed = 2026
	if _has("villagers"): _save(villagers(_load("villagers")),"villagers")
	if _has("crew"): _save(crew(_load("crew")),"crew")
	if _has("fields"): _save(fields(_load("fields")),"fields")
	for name in SNOWY:
		if _has(name):
			var img := _load(name)
			_save(img,name)
			_save(snow(img,name),name+"_snow")

func _has(name: String) -> bool:
	return FileAccess.file_exists(cut.path_join(name+".png"))

func _load(name: String) -> Image:
	var img := Image.load_from_file(cut.path_join(name+".png"))
	img.convert(Image.FORMAT_RGBA8)
	return img

func _save(img: Image, name: String) -> void:
	img.save_png("res://art/%s.png" % name)
	print("  + art/%s.png %s" % [name,img.get_size()])

func _cell(img: Image, cols: int, rows: int, c: int, r: int) -> Image:
	var s := Vector2i(floori(img.get_width()/float(cols)),floori(img.get_height()/float(rows)))
	return img.get_region(Rect2i(Vector2i(c,r)*s,s))

func _solid(img: Image, x: int, y: int) -> bool:
	return x>=0 and y>=0 and x<img.get_width() and y<img.get_height() and img.get_pixel(x,y).a > 0.5

func _put(img: Image, x: int, y: int, c: Color) -> void:
	if x>=0 and y>=0 and x<img.get_width() and y<img.get_height():
		img.set_pixel(x,y,c)

# ---- people ----

# Rows from "top" down are mirrored about the body, so the other foot leads.
func _other_foot(src: Image, top: int, x0: int, x1: int) -> Image:
	var out := src.duplicate() as Image
	var lo := 99
	var hi := -1
	for y in range(top,src.get_height()):
		for x in range(x0,x1):
			if _solid(src,x,y):
				lo = mini(lo,x)
				hi = maxi(hi,x)
	for y in range(top,src.get_height()):
		for x in range(x0,x1):
			out.set_pixel(x,y,Color(0,0,0,0))
	for y in range(top,src.get_height()):
		for x in range(lo,hi+1):
			if _solid(src,x,y):
				_put(out,lo+hi-x,y,src.get_pixel(x,y))
	return out

# Leans the upper body, for winding up and striking.
func _lean(src: Image, hip: int, by: int, down: int) -> Image:
	var out := src.duplicate() as Image
	for y in hip:
		for x in src.get_width():
			out.set_pixel(x,y,Color(0,0,0,0))
	for y in range(hip-1,-1,-1):
		var shift := by if y < hip-5 else roundi(by*0.5)
		for x in src.get_width():
			if _solid(src,x,y):
				_put(out,x+shift,y+down,src.get_pixel(x,y))
	return out

func _back_view(src: Image, hat: bool) -> Image:
	var out := src.duplicate() as Image
	var hair := [Color("2c1a19"),Color("3d2723"),Color("4a302a")]
	var robe := src.get_pixel(floori(src.get_width()/2.0),13)
	for y in range(6 if hat else 2,12):
		for x in src.get_width():
			if not _solid(src,x,y):
				continue
			var c := src.get_pixel(x,y)
			if c.r > 0.62 and c.r > c.b*1.45 and (c.g > 0.36 or y < 9) and (y < 10 or c.g > 0.5):
				out.set_pixel(x,y,hair[(x*3+y)%3] if y < 10 else robe)
	return out

# Rows: 0 stand, 1 left foot, 2 right foot, 3-5 the same seen from behind,
# 6 wind-up, 7 strike.
func villagers(src: Image) -> Image:
	var out := Image.create(src.get_width(),floori(src.get_height()/2.0)*8,false,Image.FORMAT_RGBA8)
	for c in 6:
		var stand := _cell(src,6,2,c,0)
		var step := _cell(src,6,2,c,1)
		var other := _other_foot(step,10,0,step.get_width())
		var frames := [stand,step,other,_back_view(stand,c==2),_back_view(step,c==2),_back_view(other,c==2),
			_lean(stand,17,-1,0),_lean(stand,17,2,1)]
		for k in 8:
			out.blit_rect(frames[k],Rect2i(Vector2i.ZERO,stand.get_size()),Vector2i(c*stand.get_width(),k*stand.get_height()))
	return out

# Rows: 0 left foot, 1 feet together, 2 right foot, 3 wind-up, 4 strike.
func crew(src: Image) -> Image:
	var out := Image.create(src.get_width(),src.get_height()*5,false,Image.FORMAT_RGBA8)
	for c in 5:
		var step := _cell(src,5,1,c,0)
		var w := step.get_width()
		var h := step.get_height()
		var edge := 15 if c==0 else w
		# The leader's staff stays planted while the feet change.
		var other := _other_foot(step,h-6,0,edge)
		var close := step.duplicate() as Image
		var lo := 99
		var hi := -1
		for x in edge:
			if _solid(step,x,h-2) or _solid(step,x,h-1):
				lo = mini(lo,x)
				hi = maxi(hi,x)
		var mid := (lo+hi)/2.0
		for y in range(h-4,h):
			for x in edge:
				close.set_pixel(x,y,Color(0,0,0,0))
			for x in edge:
				if _solid(step,x,y):
					_put(close,roundi(mid+(x-mid)*0.45),y,step.get_pixel(x,y))
		# Hands free for the swing: take the shouldered tool away.
		var free := close.duplicate() as Image
		if c in [1,4]:
			for y in 15:
				for x in w:
					if (y < 8 and x < 7) or (y < 11 and x < 4) or (y > 7 and x > 16):
						free.set_pixel(x,y,Color(0,0,0,0))
		var frames := [step,close,other,_lean(free,h-7,-1,0),_lean(free,h-7,2,1)]
		for k in 5:
			out.blit_rect(frames[k],Rect2i(0,0,w,h),Vector2i(c*w,k*h))
	return out

# ---- rice fields: four seasons across, three levels down ----

func fields(src: Image) -> Image:
	var w := floori(src.get_width()/2.0)
	var h := floori(src.get_height()/2.0)
	var tall := h+12
	var out := Image.create(w*4,tall*3,false,Image.FORMAT_RGBA8)
	for season in 4:
		var base := _cell(src,2,2,season%2,floori(season/2.0))
		var used := base.get_used_rect()
		for level in 3:
			var img := Image.create(w,tall,false,Image.FORMAT_RGBA8)
			var lift := 2 if level==2 else 0
			img.blit_rect(base,Rect2i(0,0,w,h),Vector2i(0,tall-h-lift))
			var top := tall-h-lift+used.position.y
			var mid := Vector2(used.position.x+used.size.x/2.0-0.5,top+used.size.y*0.55)
			if level == 0:
				_fallow(img,mid,season)
			else:
				if level == 2:
					_embankment(img,season==3)
					_wheel(img,Vector2i(roundi(mid.x)-21,roundi(mid.y)-12),season==3)
					_stack(img,Vector2i(roundi(mid.x)+21,roundi(mid.y)-3),season==3)
				_scarecrow(img,Vector2i(roundi(mid.x),roundi(mid.y)+3),season==3)
			out.blit_rect(img,Rect2i(0,0,w,tall),Vector2i(season*w,level*tall))
	return out

# Level 1 works two of the four beds. The other two are bare furrows.
func _fallow(img: Image, mid: Vector2, season: int) -> void:
	for y in img.get_height():
		for x in img.get_width():
			if not _solid(img,x,y):
				continue
			var d := Vector2((x-mid.x)/29.0,(y-mid.y)/14.5)
			var u := d.x+d.y
			var v := d.y-d.x
			var p := img.get_pixel(x,y)
			# The standing crop rises past the back edge of its bed.
			var crop := d.y < 0.0 and ((p.h > 0.17 and p.h < 0.36 and p.s > 0.5) or (p.h > 0.1 and p.h < 0.15 and p.s > 0.75 and p.v > 0.75))
			if absf(d.x)+absf(d.y) > (1.3 if crop else 0.98) or u*v > 0.0:
				continue
			var furrow := posmod(roundi((x-mid.x)*0.5+(y-mid.y)),4)
			var c := Color(["7a4c2a","8f5d35","a06b3f","8a5831"][furrow])
			if season == 3:
				c = Color(["c9d9e4","e6f0f6","f7fbff","dbe8f0"][furrow])
			elif rng.randf() < 0.05:
				c = Color("6f9440")
			if absf(u) < 0.07 or absf(v) < 0.07:
				c = Color("6b4426") if season != 3 else Color("b9cbd8")
			img.set_pixel(x,y,c)

# Level 3: cut stone along the two front edges, two pixels deeper than the soil.
func _embankment(img: Image, snowy: bool) -> void:
	var h := img.get_height()
	for x in img.get_width():
		var low := -1
		for y in range(h-1,-1,-1):
			if _solid(img,x,y):
				low = y
				break
		if low < 0:
			continue
		for k in range(-3,3):
			var y := low+k
			var joint := (x+(3 if k>0 else 0))%7 == 0
			var c := Color("8f9a98")
			if k == -3: c = Color("ffffff") if snowy else Color("c6cdc4")
			elif joint or k == 0: c = Color("59666a")
			elif k == 2: c = Color("46525a")
			elif rng.randf() < 0.25: c = Color("a5afaa")
			_put(img,x,y,c)

func _scarecrow(img: Image, at: Vector2i, snowy: bool) -> void:
	for y in 13:
		_put(img,at.x,at.y-y,Color("5a3a1f"))
	for x in range(-5,6):
		_put(img,at.x+x,at.y-8,Color("6f4a28"))
	for y in range(-8,-3):
		for x in range(-2,3):
			_put(img,at.x+x,at.y+y,Color("a8352a") if (x+y)%3 else Color("7d221c"))
	for x in [-5,-4,4,5]:
		_put(img,at.x+x,at.y-7,Color("c2473a"))
	for y in range(-11,-8):
		for x in range(-1,2):
			_put(img,at.x+x,at.y+y,Color("e8c47c"))
	for x in range(-4,5):
		_put(img,at.x+x,at.y-12,Color("b9812f"))
	for x in range(-2,3):
		_put(img,at.x+x,at.y-13,Color("ffffff") if snowy else Color("e0ab4b"))
	_put(img,at.x,at.y-14,Color("ffffff") if snowy else Color("f0c468"))

func _wheel(img: Image, at: Vector2i, snowy: bool) -> void:
	for y in range(2,13):
		_put(img,at.x-4+floori(y/4.0),at.y+y,Color("4b2e1b"))
		_put(img,at.x+4-floori(y/4.0),at.y+y,Color("4b2e1b"))
	for y in range(-10,11):
		for x in range(-10,11):
			var r := Vector2(x,y).length()
			var a := fposmod(Vector2(x,y).angle(),PI/4)
			if r > 7.4 and r < 9.6:
				_put(img,at.x+x,at.y+y,Color("a8703c") if x+y < 0 else Color("6d4326"))
			elif r < 7.5 and (a < 0.6/maxf(r,1.0) or a > PI/4-0.6/maxf(r,1.0)):
				_put(img,at.x+x,at.y+y,Color("855430"))
			elif r >= 9.6 and r < 10.8 and a > 0.28 and a < 0.5:
				_put(img,at.x+x,at.y+y,Color("d39a58"))
			if r < 1.6:
				_put(img,at.x+x,at.y+y,Color("3c2415"))
	for x in range(-4,5):
		if snowy:
			_put(img,at.x+x,at.y-10+absi(x)/3,Color("ffffff"))
	for k in 5:
		_put(img,at.x+6+k%2,at.y+5+k,Color("e2f6ff") if snowy else (Color("7fd0e6") if k%2 else Color("d8f4ff")))

func _stack(img: Image, at: Vector2i, snowy: bool) -> void:
	for y in 11:
		var half := roundi(1.0+6.0*sin(minf(1.0,y/8.0)*PI*0.5))
		for x in range(-half,half+1):
			var c := Color("d9a441") if (x*2+y)%3 else Color("f2c866")
			if x > half-3: c = Color("a8752a")
			if x == half or x == -half or y == 10: c = Color("7d5520")
			if snowy and y < 5+(x+20)%3: c = Color("ffffff") if x < half-1 else Color("c9dbe8")
			_put(img,at.x+x,at.y-10+y,c)

# ---- snow on roofs, yards and walls ----

func snow(src: Image, name: String) -> Image:
	var out := src.duplicate() as Image
	var w := floori(src.get_width()/3.0)
	var h := src.get_height()
	for c in 3:
		var cell := _cell(src,3,1,c,0)
		var thatch := _largest(cell,func(p): return p.h > 0.06 and p.h < 0.14 and p.s > 0.5 and p.v > 0.55) if name=="houses" and c==0 else {}
		for y in h:
			for x in w:
				if not _solid(cell,x,y):
					continue
				var p := cell.get_pixel(x,y)
				var lum := p.get_luminance()
				var field := sin(x*0.33+c*2.0)+sin(y*0.61+x*0.17)+rng.randf_range(-0.5,0.5)
				var white := Color("c4d7e5").lerp(Color("ffffff"),clampf(lum*1.5+0.1,0,1))
				var below_same := _solid(cell,x,y+1) and _cool(cell.get_pixel(x,y+1))
				if p.h > 0.15 and p.h < 0.36 and p.s > 0.42 and p.v > 0.25:
					# Grass and shrubs.
					out.set_pixel(c*w+x,y,white if p.v > 0.42 or field > 0.2 else p.lerp(white,0.35))
				elif (p.h > 0.88 or p.h < 0.02) and p.v > 0.85 and p.s < 0.6 and name=="school":
					out.set_pixel(c*w+x,y,Color("f4f9fd"))
				elif _cool(p):
					# Slate and rock. The dark eave line stays, so the shape still reads.
					if below_same and field > -1.15:
						out.set_pixel(c*w+x,y,Color("a9c0d2").lerp(Color("ffffff"),clampf(lum*2.3,0,1)))
				elif thatch.has(Vector2i(x,y)):
					if field > -0.9:
						out.set_pixel(c*w+x,y,white)
				elif name in ["lumber","quarry"] and p.h > 0.06 and p.h < 0.14 and p.s > 0.4 and p.v > 0.68:
					# Yard sand, trodden through in places.
					if field > -0.35:
						out.set_pixel(c*w+x,y,white)
				elif name in ["market","school"] and p.s < 0.4 and p.v > 0.5 and _paving(cell,x,y):
					if field > -0.35:
						out.set_pixel(c*w+x,y,white)
		# Whatever faces the sky gets a thin cap.
		for x in w:
			for y in h:
				if _solid(cell,x,y) and not _solid(cell,x,y-1):
					out.set_pixel(c*w+x,y,Color("ffffff"))
					if _solid(cell,x,y+1) and (x*7+c)%3:
						out.set_pixel(c*w+x,y+1,Color("dbe8f1"))
	return out

func _cool(p: Color) -> bool:
	return p.a > 0.5 and maxf(p.g,p.b) >= p.r-0.02 and p.s < 0.62 and not (p.h > 0.15 and p.h < 0.36 and p.s > 0.42)

# Paving lies low on the plot; plastered walls stand higher.
func _paving(cell: Image, x: int, y: int) -> bool:
	var used := cell.get_used_rect()
	var mid := used.position.x+used.size.x/2.0
	return y > used.end.y-19-9*absf(x-mid)/(used.size.x*0.5)

func _largest(img: Image, test: Callable) -> Dictionary:
	var best := {}
	var seen := {}
	for y in img.get_height():
		for x in img.get_width():
			var p := Vector2i(x,y)
			if seen.has(p) or not _solid(img,x,y) or not test.call(img.get_pixel(x,y)):
				continue
			var blob := {}
			var stack := [p]
			while stack:
				var q: Vector2i = stack.pop_back()
				if seen.has(q) or not _solid(img,q.x,q.y) or not test.call(img.get_pixelv(q)):
					continue
				seen[q] = true
				blob[q] = true
				for d in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
					stack.append(q+d)
			if blob.size() > best.size():
				best = blob
	return best
