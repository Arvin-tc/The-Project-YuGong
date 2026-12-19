extends Control
# Moving figures, rock chips, dust and rockfall, drawn over a map that is
# itself redrawn only when something on it changes. The owner supplies paint().

const UI = preload("res://pixel_ui.gd")
const RATE := 15.0
const SWING := 0.72
const FALL := 0.55
const SETTLE := 1.5
var paint := Callable()
var frozen := Callable()
var clock := 0.0
var _last := -1

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if not (frozen.is_valid() and frozen.call()):
		clock += minf(delta,0.1)
	var now := floori(clock*RATE)
	if now != _last:
		_last = now
		queue_redraw()

func _draw() -> void:
	if paint.is_valid():
		paint.call(self)

static func dot(on: CanvasItem, at: Vector2, size: float, color: Color) -> void:
	on.draw_rect(Rect2((at-Vector2.ONE*size*0.5).round(),Vector2.ONE*size),color)

# 0 = left foot, 1 = together, 2 = right foot, 1 = together ...
static func stride(t: float) -> int:
	return [0,1,2,1][posmod(floori(t*7.0),4)]

# Slow wind-up behind the shoulder, quick strike, short rest. Radians, 0 = ahead.
static func swing_angle(phase: float) -> float:
	if phase < 0.55:
		return lerpf(0.3,-2.2,smoothstep(0.0,0.55,phase))
	if phase < 0.68:
		return lerpf(-2.2,0.45,(phase-0.55)/0.13)
	return lerpf(0.45,0.3,(phase-0.68)/0.32)

static func struck(phase: float) -> bool:
	return phase >= 0.62

# A hand tool in whole art pixels. kind: 1 hoe, 2 axe, 3 pickaxe.
static func tool(on: CanvasItem, hand: Vector2, phase: float, kind: int, flip := false) -> void:
	var a := swing_angle(phase)
	var ahead := Vector2(cos(a),sin(a))
	if flip:
		ahead.x = -ahead.x
	var side := Vector2(-ahead.y,ahead.x)*(-1.0 if flip else 1.0)
	var u := UI.ART
	for k in range(-2,9):
		dot(on,hand+ahead*k*u,u+0.5,Color("5d3a20") if k%3 else Color("8a5a32"))
	var tip := hand+ahead*8*u
	var reach: Array = {1:[0,1,2,3],2:[0,1,2],3:[-4,-3,-2,-1,0,1,2,3,4]}[kind]
	for k in reach:
		var back: float = absf(k)*0.35 if kind==3 else 0.0
		dot(on,tip+side*k*u-ahead*back*u,u+0.5,Color("dfe7e6") if k%2==0 else Color("8d9a9d"))
		if kind == 2:
			dot(on,tip+side*k*u-ahead*u,u+0.5,Color("aab6b8"))

# Chips thrown back from the rock after each blow.
static func chips(on: CanvasItem, at: Vector2, phase: float, seed_id: int, color: Color, flip := false) -> void:
	if not struck(phase):
		return
	var t := (phase-0.62)/0.38
	for k in 5:
		var h := absi(hash(Vector2i(seed_id,k)))
		var v := Vector2(-6.0-h%17,-10.0-(h>>5)%14)
		if flip:
			v.x = -v.x
		var p := at+v*t+Vector2(0,26)*t*t
		dot(on,p,3.0 if k<2 else 2.0,Color((color.lightened(0.35) if k%2 else color),1.0-t*0.7))
	if t < 0.3:
		dot(on,at,5,Color("fff3c4"))

static func dust(on: CanvasItem, at: Vector2, t: float, spread: float, count := 14) -> void:
	for k in count:
		var h := absi(hash(Vector2i(91,k)))
		var dir := Vector2.from_angle(PI+PI*(h%100)/100.0)
		var p := at+Vector2(dir.x*spread,dir.y*spread*0.5)*sqrt(t)+Vector2(0,-6*t)
		var size := (4.0+h%5)*(0.6+t)
		dot(on,p,size,Color(Color("cdbf9f") if k%3 else Color("8f8470"),0.75*(1.0-t)))

# Rocks drop onto "at" from above, bounce once and lie still. t in seconds.
static func rockfall(on: CanvasItem, at: Vector2, t: float, color: Color) -> void:
	for k in 9:
		var h := absi(hash(Vector2i(7,k)))
		var late := (k%4)*0.07
		var fall := clampf((t-late)/(FALL-0.2),0.0,1.0)
		if t < late:
			continue
		var land := at+Vector2((h%33)-16,(k%3)*3-1)
		var y := lerpf(-78.0-(h>>4)%24,0.0,fall*fall)
		if fall >= 1.0:
			var b := clampf((t-late-(FALL-0.2))/0.25,0.0,1.0)
			y = -9.0*sin(b*PI)*(1.0-k/12.0)
		var size := 6.0+(h>>7)%6
		var fade := 1.0-smoothstep(SETTLE-0.4,SETTLE,t)
		var p := (land+Vector2(0,y)).round()
		on.draw_rect(Rect2(p-Vector2.ONE*size*0.5,Vector2.ONE*size),Color(color.darkened(0.45),fade))
		on.draw_rect(Rect2(p-Vector2.ONE*size*0.5,Vector2.ONE*(size-2)),Color(color.lightened(0.1 if k%2 else 0.28),fade))
	if t > FALL-0.2:
		dust(on,at+Vector2(0,6),clampf((t-FALL+0.2)/(SETTLE-FALL+0.2),0.0,1.0),44.0,20)

# Grit trickling from a cracked roof.
static func trickle(on: CanvasItem, at: Vector2, clock_now: float) -> void:
	for k in 6:
		var t := fposmod(clock_now*(0.9+k*0.13)+k*0.37,1.0)
		dot(on,at+Vector2((k*7)%19-9,-12+30*t*t),3.0 if k%3==0 else 2.0,Color(Color("e0c9a0"),1.0-t))

static func fire(on: CanvasItem, at: Vector2, clock_now: float) -> void:
	on.draw_circle(at+Vector2(0,-4),20+sin(clock_now*9)*1.5,Color(1.0,0.6,0.2,0.16))
	for x in [-6,-2,2,6]:
		dot(on,at+Vector2(x,1),4,Color("5a371f"))
	for k in 7:
		var t := fposmod(clock_now*1.7+k*0.29,1.0)
		var sway := sin(clock_now*7+k*2.1)*2.0
		dot(on,at+Vector2((k%3-1)*3*(1-t)+sway*t,-2-15*t),5.0-3.5*t,Color("fff0a0").lerp(Color("e2451f"),t))
