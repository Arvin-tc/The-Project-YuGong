extends RefCounted
# Shared pixel-art look: palette, frames, buttons and sprite lookup.
# Frames use two canvas units per art pixel, sprites and scenes one and a half.

const PX := 2
const ART := 1.5
const INK := Color("#0c1c1e")
const DEEP := Color("#10282a")
const TEAL := Color("#1f4441")
const TEAL_HI := Color("#2f5f58")
const BRONZE := Color("#b98a3e")
const BRONZE_LO := Color("#6d4f2b")
const GOLD := Color("#ffcf63")
const GOLD_LO := Color("#d9962f")
const WOOD := Color("#2a201b")
const WOOD_HI := Color("#3a352a")
const RED := Color("#a52a20")
const RED_HI := Color("#c8442f")
const PARCH := Color("#f0dcae")

static var _cache := {}

static func tex(name: String) -> Texture2D:
	if not _cache.has(name):
		var path := "res://art/%s.png" % name
		_cache[name] = crisp(load(path)) if ResourceLoader.exists(path) else null
	return _cache[name]

# Hard pixels for the art only. Setting the filter on a whole node would also
# roughen its text.
static func crisp(t: Texture2D) -> Texture2D:
	var c := CanvasTexture.new()
	c.diffuse_texture = t
	c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return c

# ---- nine-patch frames, painted once into tiny images ----

# Corners step in by two art pixels, like the buttons in the concept art.
static func _plate(fill: Color, rim: Color, shine: Color, shade: Color) -> Texture2D:
	var n := 12
	var img := Image.create(n,n,false,Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var a := mini(x,n-1-x)
			var b := mini(y,n-1-y)
			if a+b < 2:
				continue
			var c := fill
			if a == 0 or b == 0 or a+b == 2:
				c = rim
			elif y == 1 or (y == 2 and a == 1):
				c = shine
			elif y == n-2:
				c = shade
			img.set_pixel(x,y,c)
	img.resize(n*PX,n*PX,Image.INTERPOLATE_NEAREST)
	return crisp(ImageTexture.create_from_image(img))

static func plate(fill: Color, rim: Color) -> StyleBoxTexture:
	var key := "plate %s %s" % [fill.to_html(),rim.to_html()]
	if not _cache.has(key):
		var box := StyleBoxTexture.new()
		box.texture = _plate(fill,rim,fill.lightened(0.16),fill.darkened(0.28))
		box.set_texture_margin_all(4*PX)
		box.set_content_margin_all(4)
		_cache[key] = box
	return _cache[key]

static func skin(b: Button, fill: Color, rim: Color) -> void:
	b.add_theme_stylebox_override("normal",plate(fill,rim))
	b.add_theme_stylebox_override("hover",plate(fill.lightened(0.13),GOLD))
	b.add_theme_stylebox_override("pressed",plate(fill.darkened(0.2),GOLD))
	b.add_theme_stylebox_override("disabled",plate(fill.lerp(Color("#3a3936"),0.6),rim.darkened(0.35)))
	b.add_theme_color_override("font_disabled_color",Color("#8f8a7c"))

# A squared-off cloud scroll in each corner, after the bronze fret in the concept art.
const FRET := [
	"##########",
	"#.........",
	"#.######..",
	"#.#....#..",
	"#.#.##.#..",
	"#.#.#..#..",
	"#.#.####..",
	"#.#.......",
	"#.######..",
	"#.........",
]

static func _corner() -> Texture2D:
	if not _cache.has("fret"):
		var img := Image.create(10,10,false,Image.FORMAT_RGBA8)
		for y in 10:
			for x in 10:
				if FRET[y][x] == "#":
					img.set_pixel(x,y,Color.WHITE)
		_cache["fret"] = crisp(ImageTexture.create_from_image(img))
	return _cache["fret"]

static func corners(on: CanvasItem, r: Rect2, color := BRONZE, scale := PX) -> void:
	var t := _corner()
	var s := 10.0*scale
	for k in 4:
		var right := k%2 == 1
		var low := k >= 2
		var at := Vector2(r.end.x-s if right else r.position.x,r.end.y-s if low else r.position.y)
		# Negative sizes mirror the texture in place.
		on.draw_texture_rect(t,Rect2(at,Vector2(-s if right else s,-s if low else s)),false,color)

static func bar(on: CanvasItem, r: Rect2, fill := DEEP) -> void:
	on.draw_rect(r,fill)
	on.draw_rect(Rect2(r.position,Vector2(r.size.x,2)),BRONZE_LO)
	on.draw_rect(Rect2(r.position.x,r.end.y-2,r.size.x,2),BRONZE_LO)
	on.draw_rect(Rect2(r.position.x,r.position.y+2,r.size.x,2),fill.lightened(0.09))
	corners(on,r.grow(-6))

static func panel(on: CanvasItem, r: Rect2, fill := DEEP, rim := BRONZE) -> void:
	on.draw_rect(Rect2(r.position+Vector2(6,8),r.size),Color(0,0,0,0.4))
	on.draw_style_box(plate(fill,rim),r)
	on.draw_rect(r.grow(-8),Color(rim,0.45),false,2)
	corners(on,r.grow(-12),rim)

# ---- sprites ----

const ICONS := ["coin","wood","stone","grain","people","iron","herb","track","ore","relic","tent","letter"]

static func icon(on: CanvasItem, name: String, center: Vector2, size := 32.0, tint := Color.WHITE) -> void:
	var t := tex("icons")
	var i := ICONS.find(name)
	if t == null or i < 0:
		return
	var cell := t.get_height()/2.0
	on.draw_texture_rect_region(t,Rect2((center-Vector2.ONE*size*0.5).round(),Vector2.ONE*size),
		Rect2(Vector2(i%6,floori(i/6.0))*cell,Vector2.ONE*cell),tint)

# One rock tile per material: bevelled, with a few chips in its own tones.
# Kind 0 is an opened cell, a dark hollow with a trodden floor.
static func rock(kind: int, tone: Color) -> Texture2D:
	var key := "rock %d" % kind
	if _cache.has(key):
		return _cache[key]
	var n := 10
	var img := Image.create(n,n,false,Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 97+kind
	var base := Color("#1d4a47") if kind==0 else tone.lerp(Color("#2d3b3c"),0.18)
	for y in n:
		for x in n:
			var c := base
			if rng.randf() < 0.2: c = base.lightened(0.12)
			elif rng.randf() < 0.2: c = base.darkened(0.16)
			if kind == 0:
				c = base.lerp(Color("#0f2a2b"),0.5-0.04*y) if y < n-2 else Color("#6f8f6a").lerp(c,0.35)
			elif x == 0 or y == 0: c = base.lightened(0.24)
			elif x == n-1 or y == n-1: c = base.darkened(0.42)
			img.set_pixel(x,y,c)
	_cache[key] = crisp(ImageTexture.create_from_image(img))
	return _cache[key]

# The same bevel in greys, for views that colour each cell by its load.
static func block() -> Texture2D:
	if not _cache.has("block"):
		var img := Image.create(8,8,false,Image.FORMAT_RGBA8)
		for y in 8:
			for x in 8:
				var v := 0.86 if (x*5+y*3)%7 else 0.78
				if x == 0 or y == 0: v = 1.0
				elif x == 7 or y == 7: v = 0.55
				img.set_pixel(x,y,Color(v,v,v))
		_cache["block"] = crisp(ImageTexture.create_from_image(img))
	return _cache["block"]

# One cell of a sheet, standing on "foot" (bottom centre), in canvas units.
static func sprite(on: CanvasItem, sheet: String, cols: int, rows: int, i: int, foot: Vector2, flip := false, tint := Color.WHITE) -> void:
	var t := tex(sheet)
	if t == null:
		return
	var cell := t.get_size()/Vector2(cols,rows)
	var size := cell*ART
	var at := foot-Vector2(size.x*0.5,size.y)
	on.draw_texture_rect_region(t,Rect2(at,Vector2(-size.x if flip else size.x,size.y)),
		Rect2(Vector2(i%cols,floori(i/float(cols)))*cell,cell),tint)

# Bold Song type for headings, as on the concept art's title.
static func title_font(body: Font) -> Font:
	if DisplayServer.get_name() == "headless":
		return body
	var serif := SystemFont.new()
	serif.font_names = ["Songti SC","STZhongsong","Noto Serif CJK SC","SimSun"]
	serif.fallbacks = [body]
	# Most systems ship only one weight of Song type, so thicken it here.
	var bold := FontVariation.new()
	bold.base_font = serif
	bold.variation_embolden = 0.45
	return bold

# Buttons need a plain texture, already enlarged, so text filtering stays smooth.
static func icon_tex(name: String, size: int) -> Texture2D:
	var sheet := tex("icons") as CanvasTexture
	var i := ICONS.find(name)
	if sheet == null or i < 0:
		return null
	var img := sheet.diffuse_texture.get_image()
	var cell := floori(img.get_height()/2.0)
	img = img.get_region(Rect2i(i%6*cell,floori(i/6.0)*cell,cell,cell))
	img.resize(size,size,Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)
