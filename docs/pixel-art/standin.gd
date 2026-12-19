extends RefCounted
# 这几组素材由脚本画出：插图和山景取自项目原有水墨图，夏冬景由春景换色，其余逐像素绘制。
# 若 art_raw 里放了同名原图，process.gd 会改用原图。

const INK := "res://generated_images/exec-5c6f6e1d-a961-4405-bc38-17d6d4bdadc7.png"
const NAMES := ["plates","mountain","bg_summer","bg_winter","icons","decor"]
var raw := ""

func make(name: String, size: Vector2i) -> Image:
	match name:
		"plates": return _ink(Rect2(0,0,1,1),size,["0b1a1c","1d3f3f","3f6d67","8f8468","d9c79b","f3e6c2"])
		"mountain": return _ink(Rect2(0.004,0.02,0.492,0.275),size,["0a1a1e","12292f","1c3d42","2b5257","3f6a6c","5f8784"])
		"bg_summer","bg_winter": return _season(name,size)
		"icons": return _icons(size)
		"decor": return _decor(size)
	return null

# The project's own ink plates, reduced to pixels and given a colour ramp.
func _ink(part: Rect2, size: Vector2i, ramp: Array) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(INK))
	var full := Vector2(img.get_size())
	var area := Rect2(part.position*full,part.size*full)
	var want := float(size.x)/size.y
	if area.size.x/area.size.y > want:
		var w := area.size.y*want
		area.position.x += (area.size.x-w)*0.5
		area.size.x = w
	else:
		var h := area.size.x/want
		area.position.y += (area.size.y-h)*0.5
		area.size.y = h
	img = img.get_region(Rect2i(area))
	img.convert(Image.FORMAT_RGBA8)
	img.resize(size.x,size.y,Image.INTERPOLATE_LANCZOS)
	for y in size.y:
		for x in size.x:
			var l := clampf((img.get_pixel(x,y).get_luminance()-0.12)/0.76,0,0.9999)*(ramp.size()-1)
			# Ordered dither between neighbouring steps keeps the hand-set pixel look.
			var bayer := [0.125,0.625,0.875,0.375][x%2+2*(y%2)] as float
			var f := l-floorf(l)
			f = clampf((f-0.5)*1.6+0.5,0,1)
			var c := Color(ramp[floori(l)]).lerp(Color(ramp[floori(l)+1]),snappedf(f+(bayer-0.5)*0.22,0.25))
			img.set_pixel(x,y,c)
	return img

func _season(name: String, size: Vector2i) -> Image:
	var bytes := FileAccess.get_file_as_bytes(raw.path_join("bg_spring.png"))
	if bytes.is_empty():
		return null
	var img := Image.new()
	if bytes[0] == 0xFF: img.load_jpg_from_buffer(bytes)
	else: img.load_png_from_buffer(bytes)
	img.convert(Image.FORMAT_RGBA8)
	img.resize(size.x,size.y,Image.INTERPOLATE_LANCZOS)
	for y in size.y:
		for x in size.x:
			var c := img.get_pixel(x,y)
			var pink := (c.h > 0.86 or c.h < 0.03) and c.r > 0.55 and c.s > 0.07
			var green := c.h > 0.16 and c.h < 0.46 and c.s > 0.25
			if name == "bg_summer":
				if pink:
					c = Color.from_hsv(0.29-0.04*c.v,0.72,c.v*0.72)
				elif green:
					c = Color.from_hsv(c.h+0.035,minf(1,c.s*1.04),c.v*0.84)
				elif c.h > 0.42 and c.h < 0.6:
					c = Color.from_hsv(c.h+0.035,minf(1,c.s*1.25),c.v)
			elif pink:
				c = Color.from_hsv(0.58,0.06,minf(1,c.v*1.02))
			elif green:
				# Bright grass and sunlit tips turn to snow, shaded needles stay dark.
				var snow := smoothstep(0.42,0.66,c.v)
				c = Color.from_hsv(0.5,0.38,c.v*0.82).lerp(Color.from_hsv(0.57,0.09,0.8+0.2*c.v),snow)
			else:
				c = c.lerp(Color.from_hsv(0.58,0.14,lerpf(c.v,0.86,0.3)),0.55)
			img.set_pixel(x,y,c)
	return img

# ---- icons ----

const HAND := {
	6:["..............","..........ggg.",".......ggGGGg.",".....ggGGGLGg.","....gGGLGGLGg.","...gGGGLGLGGg.","...gGLGGLGGg..","..gGGGLLGGGg..","..gGLGLGGGg...","..gGGLGGGg....","...gLGGgg.....","..sLggg.......",".ss...........",".s............"],
	7:["..............","....oo..oo....","...oOOooOOo...","...oOOooOOo...",".oo.oo..oo.oo.","oOOo......oOOo","oOOo.oooo.oOOo",".oo.oOOOOo.oo.","...oOOOOOOo...","..oOOOOOOOOo..","..oOOOOOOOOo..","..oOOOOOOOOo..","...oOOooOOo...","....oo..oo...."],
	8:["......bb......",".....bWBb.....",".....bWBb..b..","..b..bWBb.bBb.",".bWb.bWBb.bWb.",".bWBbbWBbbWBb.",".bWBbbWBBbWBb.",".bWBBbWBBbWBb.",".bWBBbWBBbWBb.",".bWBBbWBBbBBb.","..bBBbWBBbBb..","..bBBBBBBBBb..","...bbbbbbbb...",".............."],
	9:["..pp......pp..","..pVp....pVp..","..ppp....ppp..","pppppppppppppp","pVVVVVVVVVVVVp","pppppppppppppp",".pPPVPPPPVPPp.",".pPVPVPPVPVPp.",".pPPVPPPPVPPp.",".pPPPPPPPPPPp.","..pppppppppp..","..pPp.pp.pPp..","..pPp....pPp..","..ppp....ppp.."],
}
const INKS := {"g":"1d4a24","G":"5fb04a","L":"c6ec8a","s":"6b4a2b","o":"5c3312","O":"f2a24b",
	"b":"1c4468","B":"62b4ee","W":"dff6ff","p":"3c2356","P":"a678d6","V":"e8c8ff"}

# Resource icons come straight from the concept art's top bar and buttons.
func _icons(size: Vector2i) -> Image:
	var cell := size.y/2
	var out := Image.create(size.x,size.y,false,Image.FORMAT_RGBA8)
	var r1 := Image.load_from_file(raw.path_join("ref1.png"))
	var r3 := Image.load_from_file(raw.path_join("ref3.png"))
	for spec in [[r1,Rect2i(336,14,44,42),0],[r1,Rect2i(530,12,46,44),1],[r1,Rect2i(718,13,50,44),2],
			[r1,Rect2i(914,11,46,48),3],[r1,Rect2i(1102,11,44,46),4],[r1,Rect2i(1326,12,50,44),5],
			[r3,Rect2i(82,858,46,34),10],[r3,Rect2i(980,860,40,30),11]]:
		var img: Image = spec[0].get_region(spec[1])
		img.convert(Image.FORMAT_RGBA8)
		_clear(img)
		var used := img.get_used_rect()
		if used.size.x == 0:
			continue
		img = img.get_region(used)
		var f := float(cell)/maxi(used.size.x,used.size.y)
		img.resize(maxi(1,roundi(used.size.x*f)),maxi(1,roundi(used.size.y*f)),Image.INTERPOLATE_BILINEAR)
		var i: int = spec[2]
		out.blit_rect(img,Rect2i(Vector2i.ZERO,img.get_size()),Vector2i(i%6*cell,floori(i/6.0)*cell)+(Vector2i(cell,cell)-img.get_size())/2)
	for i in HAND:
		var rows: Array = HAND[i]
		var pad := floori((cell-14)/2.0)
		for y in 14:
			for x in 14:
				if rows[y][x] != ".":
					out.set_pixel(i%6*cell+x+pad,floori(i/6.0)*cell+y+pad,Color(INKS[rows[y][x]]))
	return out

# Flood from the rim: whatever resembles the flat bar behind the icon goes.
func _clear(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var key := img.get_pixel(0,0)
	var stack: Array[Vector2i] = []
	for x in w:
		stack.append_array([Vector2i(x,0),Vector2i(x,h-1)])
	for y in h:
		stack.append_array([Vector2i(0,y),Vector2i(w-1,y)])
	var seen := {}
	while stack:
		var p: Vector2i = stack.pop_back()
		if seen.has(p) or p.x<0 or p.y<0 or p.x>=w or p.y>=h:
			continue
		seen[p] = true
		var c := img.get_pixelv(p)
		if maxf(absf(c.r-key.r),maxf(absf(c.g-key.g),absf(c.b-key.b))) > 0.1:
			continue
		img.set_pixelv(p,Color(0,0,0,0))
		for d in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			stack.append(p+d)

# ---- scenery ----

var rng := RandomNumberGenerator.new()
var canvas: Image
var origin := Vector2i.ZERO
var area := Vector2i.ZERO

func _dot(x: int, y: int, c: Color) -> void:
	if x>=0 and y>=0 and x<area.x and y<area.y:
		canvas.set_pixel(origin.x+x,origin.y+y,c)

func _decor(size: Vector2i) -> Image:
	canvas = Image.create(size.x,size.y,false,Image.FORMAT_RGBA8)
	area = Vector2i(size.x/5,size.y/3)
	var leaf := ["17401f","2c6a2f","4f9a3c","8cc552"]
	var blossom := ["7d3350","c76a8e","f0a3bd","ffdbe6"]
	var maple := ["6e2413","b8431c","e8752a","ffb04a"]
	var gold := ["6b4413","b8801f","e9b232","ffe07a"]
	var snow := ["5f7c8c","9db8c6","d7e6ee","ffffff"]
	var rock := ["343f42","5d6b6c","8a9895","b9c4bb"]
	for i in 15:
		rng.seed = 500+i
		origin = Vector2i(i%5*area.x,floori(i/5.0)*area.y)
		var mid := floori(area.x/2.0)
		match i:
			0: _pine(mid,["0f2f26","1c5140","2f7a50","5da85c"],false)
			5: _pine(mid,["14302f","235049","3f7468","6f9d8c"],true)
			1: _tree(mid,leaf,4)
			2: _tree(mid,blossom,4)
			3: _tree(mid,maple,4)
			4: _tree(mid,gold,4)
			6: _bare(mid)
			7: _rocks(mid,rock,false)
			13: _rocks(mid,rock,true)
			8:
				_blobs([[mid-5,area.y-6,6],[mid+4,area.y-6,6],[mid,area.y-10,6]],leaf)
				for k in 9:
					var p := Vector2i(mid+rng.randi_range(-8,8),area.y-rng.randi_range(4,14))
					_dot(p.x,p.y,Color("ffb3c9")); _dot(p.x+1,p.y,Color("fff0f4"))
			9:
				# Round stump: bark sides, roots, and a cut face with rings.
				for y in 8:
					var half := 6 if y<2 else 5
					for x in range(-half,half+1):
						_dot(mid+x,area.y-2-y,Color("4a2d1a" if x>2 or x==-half else ("8a5c37" if x<-2 else "6d4528")))
				for y in range(-3,4):
					for x in range(-6,7):
						var d := Vector2(x/6.0,y/3.0).length()
						if d <= 1.0:
							_dot(mid+x,area.y-11+y,Color("7a4f2d" if d>0.82 else ("d9ae74" if roundi(d*6)%2 else "b98650")))
				_grass(mid)
			14: _blobs([[mid-6,area.y-6,5],[mid+5,area.y-6,5],[mid,area.y-11,5]],["5c3f1f","a37b42","d5ae6a","f0d79a"])
			_: _grass(mid)
	return canvas

func _grass(mid: int) -> void:
	for k in 10:
		var x := mid+rng.randi_range(-9,9)
		for y in rng.randi_range(3,7):
			_dot(x,area.y-1-y,Color("4f8a37" if k%2 else "86b84a"))

# Overlapping balls lit from the upper left, with a ragged leafy rim.
func _blobs(balls: Array, tone: Array) -> void:
	for y in area.y:
		for x in area.x:
			var best := -1.0
			var light := 0.0
			for b in balls:
				var d := Vector2(x-b[0],y-b[1])/float(b[2])
				var depth := 1.0-d.length()+rng.randf_range(-0.1,0.06)
				if depth > best:
					best = depth
					light = -d.x*0.45-d.y*0.75
			if best <= 0:
				continue
			light += rng.randf_range(-0.3,0.3)
			var t := 0 if best < 0.09 or light < -0.5 else (1 if light < -0.02 else (2 if light < 0.5 else 3))
			_dot(x,y,Color(tone[t]))

func _tree(mid: int, tone: Array, lumps: int) -> void:
	var foot := area.y-1
	for y in 20:
		var half := 1 if y>3 else 2
		for x in range(-half,half+1):
			_dot(mid+x,foot-y,Color("3b2416" if x==half else ("7a5130" if x==-half else "5a3a22")))
	for k in 9:
		_dot(mid-2-k/2,foot-12-k,Color("4a2f1c"))
		_dot(mid+2+k/2,foot-11-k,Color("4a2f1c"))
	var balls := []
	var top := foot-28
	if lumps > 2:
		balls = [[mid-9,top+7,9],[mid+9,top+6,9],[mid-4,top-3,10],[mid+6,top-3,9],[mid,top+6,10]]
	else:
		balls = [[mid-9,top+4,5],[mid+8,top+3,5],[mid,top-3,6]]
	_blobs(balls,tone)

# Forked winter branches with snow lying along their upper side.
func _bare(mid: int) -> void:
	var tips := [[Vector2(mid,area.y-1),Vector2(0,-1),13.0,2]]
	while tips:
		var b: Array = tips.pop_back()
		var p: Vector2 = b[0]
		var dir: Vector2 = b[1]
		for k in roundi(b[2]):
			p += dir
			for w in b[3]:
				_dot(roundi(p.x)+w,roundi(p.y),Color("5a3d2a") if w==0 else Color("33211a"))
			if absf(dir.x) > 0.35 and k%4 != 3:
				_dot(roundi(p.x),roundi(p.y)-1,Color("f4fbff"))
		if b[2] > 4.0:
			for side in [-1,1]:
				tips.append([p,dir.rotated(side*rng.randf_range(0.35,0.75)).normalized(),b[2]*rng.randf_range(0.66,0.8),1])

func _pine(mid: int, tone: Array, snowy: bool) -> void:
	var foot := area.y-1
	for y in 7:
		for x in range(-1,2):
			_dot(mid+x,foot-y,Color("3b2416" if x==1 else "6a4529"))
	for tier in 5:
		var base := foot-5-tier*8
		var half := 18-tier*3
		var tall := 19-tier*2
		for y in tall:
			var reach := half*(1.0-y/float(tall))
			# Ragged needles, with the lowest rows tucked in so the tier droops.
			reach += rng.randf_range(-1.8,0.8)-[4.0,1.5,0.0][mini(y,2)]
			for x in range(-roundi(reach),roundi(reach)+1):
				var rim := absi(x) >= roundi(reach)-1
				var t := 0 if (y < 2 and tier > 0 and rng.randf() < 0.7) or (rim and x > 0) else (2 if x < -reach*0.2 else 1)
				if t == 2 and rng.randf() < 0.28: t = 3
				elif t == 1 and rng.randf() < 0.2: t = 2
				var c := Color(tone[t])
				if snowy and y > 1 and (rim or rng.randf() < 0.35+0.3*y/tall):
					c = Color("ffffff") if x <= 1 else Color("bcd3e0")
				_dot(mid+x,base-y,c)

func _rocks(mid: int, tone: Array, snowy: bool) -> void:
	for b in [[3,13,9],[-7,9,8],[9,6,6]]:
		var cx: int = mid+b[0]
		var w: int = b[2]
		for y in b[1]:
			var f: float = y/float(b[1])
			var half := roundi(w*(1.0-f*f*0.75))
			for x in range(-half,half+1):
				var t := 1
				if x < -half*0.25 or y > b[1]-4: t = 2
				if (x < 0 and y > b[1]-3) or (x == -half+1 and y > 2): t = 3
				if x > half*0.55 or y == 0 or x == half: t = 0
				if (x*3+y*5)%17 == 0: t = maxi(0,t-1)
				var c := Color(tone[t])
				if snowy and y > b[1]*0.55:
					c = Color("ffffff") if x < half*0.4 else Color("c3d8e4")
				elif not snowy and t == 2 and (x+y*2)%7 == 0:
					c = Color("6f9350")
				_dot(cx+x,area.y-2-y,c)
