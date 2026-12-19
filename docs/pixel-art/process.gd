extends SceneTree
# 把 art_raw 里的原图变成 art/ 里的像素贴图。缺的原图会跳过。
# 用法: godot --headless --path . -s res://docs/pixel-art/process.gd [-- houses fields ...]
# w/h 是每格在 1360x800 画布上的尺寸；1 个美术像素 = PX 个画布单位。

const PX := 1.5
const SHEETS := {
	"houses":{"cols":3,"rows":1,"w":114,"h":162,"colors":64},
	"fields":{"cols":2,"rows":2,"w":114,"h":81,"colors":64},
	"lumber":{"cols":3,"rows":1,"w":114,"h":162,"colors":64},
	"quarry":{"cols":3,"rows":1,"w":114,"h":162,"colors":64},
	"market":{"cols":3,"rows":1,"w":114,"h":162,"colors":64},
	"school":{"cols":3,"rows":1,"w":114,"h":162,"colors":64},
	"villagers":{"cols":6,"rows":2,"w":27,"h":36,"colors":48},
	"crew":{"cols":5,"rows":1,"w":36,"h":36,"colors":48},
	"icons":{"cols":6,"rows":2,"w":36,"h":36,"colors":48,"middle":true,"each":true},
	# fit 是逐格的宽高上限，让石头不会和松树一样大。
	"decor":{"cols":5,"rows":3,"w":72,"h":84,"colors":96,"each":true,"fit":[
		[60,84],[66,72],[66,72],[66,72],[66,72],
		[60,84],[60,72],[48,36],[39,33],[36,30],
		[45,48],[27,57],[33,42],[48,36],[42,36]]},
}
# 背景：画布尺寸、限色数。
const SCENES := {
	"bg_spring":[1360,612,96], "bg_summer":[1360,612,96], "bg_autumn":[1360,612,96], "bg_winter":[1360,612,96],
	"mountain":[1170,486,64], "plates":[768,768,96],
}

const StandIn = preload("res://docs/pixel-art/standin.gd")
const Extras = preload("res://docs/pixel-art/extras.gd")
# These are cut first, then turned into more frames by extras.gd.
const CUT := ["villagers","crew","fields","houses","lumber","quarry","market","school"]
var spare := StandIn.new()
var raw := ProjectSettings.globalize_path("res://").path_join("../art_raw").simplify_path()

func _init() -> void:
	spare.raw = raw
	DirAccess.make_dir_recursive_absolute(raw.path_join("cut"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://art"))
	var only := OS.get_cmdline_user_args()
	for name in SHEETS:
		if only.is_empty() or name in only:
			sheet(name,SHEETS[name])
	for name in SCENES:
		if only.is_empty() or name in only:
			scene(name,SCENES[name])
	var extras := Extras.new()
	extras.cut = raw.path_join("cut")
	extras.make_all()
	quit()

# True when the real source is missing and a stand-in took its place.
func stand_in(name: String, size: Vector2i, colors: int) -> bool:
	if name not in StandIn.NAMES or FileAccess.file_exists(raw.path_join(name+".png")):
		return false
	var img := spare.make(name,size)
	if img == null:
		return false
	print("stand-in ",name)
	finish(img,name,colors)
	return true

func source(name: String) -> Image:
	var path := raw.path_join(name+".png")
	if not FileAccess.file_exists(path):
		print("skip ",name)
		return null
	# The extension can lie: the generator sometimes saves JPEG data as .png.
	var bytes := FileAccess.get_file_as_bytes(path)
	var img := Image.new()
	if bytes[0] == 0xFF:
		img.load_jpg_from_buffer(bytes)
	elif bytes[0] == 0x52:
		img.load_webp_from_buffer(bytes)
	else:
		img.load_png_from_buffer(bytes)
	img.convert(Image.FORMAT_RGBA8)
	return img

# Magenta means red and blue both well above green, and close to each other.
func is_key(r: int, g: int, b: int) -> bool:
	return r > 150 and b > 150 and mini(r,b)-g > 105 and absi(r-b) < 80

func sheet(name: String, s: Dictionary) -> void:
	if stand_in(name,Vector2i(roundi(s.w/PX)*s.cols,roundi(s.h/PX)*s.rows),s.colors):
		return
	var img := source(name)
	if img == null:
		return
	var sw := roundi(s.w/PX)
	var sh := roundi(s.h/PX)
	var W := img.get_width()
	var H := img.get_height()
	var d := img.get_data()
	var mask := PackedByteArray()
	mask.resize(W*H)
	for i in W*H:
		mask[i] = 0 if is_key(d[i*4],d[i*4+1],d[i*4+2]) else 1
	# Coarse blobs, each given to the grid cell that holds its middle.
	var q := 4
	var cw := ceili(W/float(q))
	var ch := ceili(H/float(q))
	var coarse := PackedInt32Array()
	coarse.resize(cw*ch)
	for y in H:
		for x in W:
			if mask[y*W+x]:
				coarse[floori(y/4.0)*cw+floori(x/4.0)] += 1
	var label := PackedInt32Array()
	label.resize(cw*ch)
	var boxes := {}
	var owner := {}
	var next := 0
	for start in cw*ch:
		if coarse[start] < 8 or label[start]:
			continue
		next += 1
		label[start] = next
		var stack := [start]
		var box := Rect2i(start%cw,floori(start/float(cw)),1,1)
		var n := 0
		while stack:
			var c: int = stack.pop_back()
			var p := Vector2i(c%cw,floori(c/float(cw)))
			box = box.merge(Rect2i(p,Vector2i.ONE))
			n += 1
			for dy in range(-1,2):
				for dx in range(-1,2):
					var t := p+Vector2i(dx,dy)
					if t.x<0 or t.y<0 or t.x>=cw or t.y>=ch:
						continue
					var j := t.y*cw+t.x
					if coarse[j] >= 8 and not label[j]:
						label[j] = next
						stack.append(j)
		if n < 6:
			continue
		var mid := Vector2(box.get_center())*q
		var cell := clampi(floori(mid.y*s.rows/H),0,s.rows-1)*int(s.cols)+clampi(floori(mid.x*s.cols/W),0,s.cols-1)
		owner[next] = cell
		boxes[cell] = boxes[cell].merge(box) if boxes.has(cell) else box
	print("%s %dx%d  cells %d/%d" % [name,W,H,boxes.size(),s.cols*s.rows])
	var zoom := 0.0
	for c in boxes:
		zoom = maxf(zoom,maxf(boxes[c].size.x*q/float(sw),boxes[c].size.y*q/float(sh)))
	var out := Image.create(sw*s.cols,sh*s.rows,false,Image.FORMAT_RGBA8)
	for c in boxes:
		var b := Rect2(Vector2(boxes[c].position)*q,Vector2(boxes[c].size)*q)
		var z := zoom
		if s.get("each",false):
			var fit: Array = s.fit[c] if s.has("fit") else [s.w,s.h]
			z = maxf(b.size.x*PX/fit[0],b.size.y*PX/fit[1])
		var tw := mini(sw,ceili(b.size.x/z))
		var th := mini(sh,ceili(b.size.y/z))
		var ox: int = (c%s.cols)*sw+floori((sw-tw)/2.0)
		var oy: int = floori(c/float(s.cols))*sh+(floori((sh-th)/2.0) if s.get("middle",false) else sh-th)
		for y in th:
			for x in tw:
				var sum := Vector3.ZERO
				var weight := 0.0
				var total := 0
				var solid := 0
				for sy in range(floori(b.position.y+y*z),mini(H,ceili(b.position.y+(y+1)*z))):
					for sx in range(floori(b.position.x+x*z),mini(W,ceili(b.position.x+(x+1)*z))):
						total += 1
						var i := sy*W+sx
						if not mask[i] or owner.get(label[floori(sy/4.0)*cw+floori(sx/4.0)],-1) != c:
							continue
						# Edge pixels keep a pink cast, so they count for less.
						var r := d[i*4]
						var g := d[i*4+1]
						var bl := d[i*4+2]
						var w := 0.05 if mini(r,bl)-g > 25 and absi(r-bl) < 60 else 1.0
						sum += Vector3(r,g,bl)*w
						weight += w
						solid += 1
				if total and solid/float(total) > 0.5:
					out.set_pixel(ox+x,oy+y,Color(sum.x/weight/255.0,sum.y/weight/255.0,sum.z/weight/255.0))
	finish(out,name,s.colors)

func scene(name: String, s: Array) -> void:
	if stand_in(name,Vector2i(roundi(s[0]/PX),roundi(s[1]/PX)),s[2]):
		return
	var img := source(name)
	if img == null:
		return
	print("%s %s" % [name,img.get_size()])
	var want: float = float(s[0])/s[1]
	var size := img.get_size()
	var crop := Rect2i(Vector2i.ZERO,size)
	if float(size.x)/size.y > want:
		crop.size.x = roundi(size.y*want)
		crop.position.x = floori((size.x-crop.size.x)/2.0)
	else:
		crop.size.y = roundi(size.x/want)
		crop.position.y = floori((size.y-crop.size.y)/2.0)
	img = img.get_region(crop)
	img.resize(roundi(s[0]/PX),roundi(s[1]/PX),Image.INTERPOLATE_LANCZOS)
	finish(img,name,s[2])

# Median-cut palette: averaging leaves hundreds of near-identical tones that
# read as blur, and a small palette brings the flat pixel look back.
func finish(img: Image, name: String, colors: int) -> void:
	img.convert(Image.FORMAT_RGBA8)
	img.adjust_bcs(1.02,1.1,1.1)
	var d := img.get_data()
	var pts := []
	var step := maxi(1,floori(d.size()/4.0/24000.0))
	for i in range(0,floori(d.size()/4.0),step):
		if d[i*4+3] > 127:
			pts.append(Vector3i(d[i*4],d[i*4+1],d[i*4+2]))
	var sets := [pts]
	while sets.size() < colors:
		var best := -1
		var score := 0.0
		var axis := 0
		for k in sets.size():
			if sets[k].size() < 2:
				continue
			var lo := Vector3i(255,255,255)
			var hi := Vector3i.ZERO
			for p in sets[k]:
				lo = lo.min(p)
				hi = hi.max(p)
			var span := hi-lo
			var a := span.max_axis_index()
			var value := span[a]*sqrt(sets[k].size())
			if value > score:
				score = value
				best = k
				axis = a
		if best < 0:
			break
		var group: Array = sets[best]
		group.sort_custom(func(m,n): return m[axis] < n[axis])
		var half := floori(group.size()/2.0)
		sets[best] = group.slice(0,half)
		sets.append(group.slice(half))
	var palette := []
	for group in sets:
		var sum := Vector3.ZERO
		for p in group:
			sum += Vector3(p)
		palette.append(sum/maxi(1,group.size()))
	var memo := {}
	for i in floori(d.size()/4.0):
		if d[i*4+3] <= 127:
			d[i*4] = 0; d[i*4+1] = 0; d[i*4+2] = 0; d[i*4+3] = 0
			continue
		var key := (d[i*4]>>2)<<12 | (d[i*4+1]>>2)<<6 | d[i*4+2]>>2
		if not memo.has(key):
			var v := Vector3(d[i*4],d[i*4+1],d[i*4+2])
			var near := 0
			for k in palette.size():
				if v.distance_squared_to(palette[k]) < v.distance_squared_to(palette[near]):
					near = k
			memo[key] = palette[near]
		var c: Vector3 = memo[key]
		d[i*4] = roundi(c.x); d[i*4+1] = roundi(c.y); d[i*4+2] = roundi(c.z); d[i*4+3] = 255
	img = Image.create_from_data(img.get_width(),img.get_height(),false,Image.FORMAT_RGBA8,d)
	var path := raw.path_join("cut/%s.png" % name) if name in CUT else "res://art/%s.png" % name
	img.save_png(path)
	print("  -> %s %s" % [path.get_file(),img.get_size()])
