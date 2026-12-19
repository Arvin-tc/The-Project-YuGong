extends SceneTree
# One check per playtest bug. Exits 1 on failure, so it also works in CI.
const F = preload("res://field_orders.gd")
const V = preload("res://village_model.gd")
const S = F.State
const M = F.M
const K = M.CellKind
var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, what: String) -> void:
	print("  ok    " if ok else "  FAIL  ", what)
	if not ok:
		failed += 1

func _scene():
	var s = load("res://village.tscn").instantiate()
	root.add_child(s)
	s._go()
	s.mountain.set_process(false)
	return s

func _famine() -> void:
	# A long famine must not leave a debt that keeps the fields slow for years.
	var v := V.new()
	v.stock = [0,0,0,0]
	v.missed = 400
	if "hunger" in v:
		v.hunger = v.people.size()
	for p in v.people:
		p.san = 30.0
	var chances := 0
	for t in 12800:
		v.tick(0.05)
		if v.stock[3]>=5 and v.min_san()>=55:
			chances += 1
	check(chances>0,"famine: a crew can leave again within a year (%d chances)" % chances)
	v = V.new()
	v.stock[3] = 0
	v.time = V.DAY*12
	v.last_day = 12
	for p in v.people:
		p.san = 30.0
	for t in 1600:
		v.tick(0.05)
	check(v.stock[3]==0 and v.min_san()>30.0 and v.min_san()<60.0,"famine: hungry crews still rest, slowly (%.0f)" % v.min_san())

func _pins(c) -> void:
	# Icons must sit on the tile that a click selects.
	var p := Vector2i(7,26)
	var expected := Vector2(40,143)+(Vector2(p)*19+Vector2(9,9))*0.8
	var got: Vector2 = c._pin_transform(c._at(p)+Vector2(9,9))*Vector2.ZERO if c.has_method("_pin_transform") else Vector2.INF
	check(got.is_equal_approx(expected),"pin: icon at %s, tile at %s" % [got,expected])

func _outlook(s) -> void:
	var c = s.mountain
	var f: F = c.game
	if not f.has_method("outlook"):
		check(false,"SAN: the order shows how much work the crew can do")
		return
	for x in range(3,61):
		f.records[M.index(Vector2i(x,26))] = 0
		f.team.nav.set_point_solid(Vector2i(x,26),false)
	f.base = Vector2i(60,26)
	f.frontier = f.base
	for p in s.v.people:
		p.san = 56.0
	var tired: Dictionary = f.outlook()
	c._direction(Vector2i.RIGHT)
	check(c.draft.visible and "休整" in c.instruction,"SAN: a tired crew is flagged before sealing the order")
	c._cancel()
	for p in s.v.people:
		p.san = 95.0
	var fresh: Dictionary = f.outlook()
	c._direction(Vector2i.RIGHT)
	check(not "休整" in c.instruction and fresh.cells>tired.cells,"SAN: a rested crew is not (%d > %d tiles)" % [fresh.cells,tired.cells])
	c._cancel()

func _echo(c) -> void:
	# The echo button stayed enabled but did nothing once the front moved on.
	var f: F = c.game
	var near := Vector2i(10,26)
	for x in range(3,61):
		var i := M.index(Vector2i(x,26))
		f.records[i] = 0
		f.team.nav.set_point_solid(Vector2i(x,26),false)
	f.base = Vector2i(60,26)
	f.frontier = f.base
	f.clue = near
	c._echo()
	check(c.draft.visible and f.in_range(c.intended),"echo: a distant echo can still be investigated")
	c._cancel()

func _yields() -> void:
	var f := F.new()
	if not f.has_method("haul_of"):
		check(false,"rock: different ground gives different goods")
		return
	var rock: Vector2i = f.haul_of({K.ROCK:4})
	var fault: Vector2i = f.haul_of({K.FRACTURED:4})
	check(rock.x>fault.x and fault.y>rock.y,"rock: hard rock gives stone %s, faults give iron %s" % [rock,fault])

func _supports() -> void:
	var f := F.new()
	if not f.has_method("brace_cost"):
		check(false,"support: timber costs more deep inside")
		return
	f.face = M.index(Vector2i(20,26))
	var near: int = f.brace_cost()
	f.face = M.index(Vector2i(110,26))
	check(near==4 and f.brace_cost()>near,"support: timber costs more deep inside (%d > %d)" % [f.brace_cost(),near])

func _finale(s) -> void:
	var c = s.mountain
	if not "finale" in c:
		check(false,"ending: breaking through shows a closing scroll")
		return
	c.game.journals.append("测试")
	c.game.trip_plates.append(PackedInt32Array([0]))
	c._log()
	c._close()
	check(not c.finale.visible and c.tools.visible,"ending: no scroll before the breakthrough")
	c.game.victory = true
	c._log()
	c._close()
	await process_frame
	check(c.finale.visible and not c.tools.visible,"ending: breaking through shows a closing scroll")
	c._end_finale()
	check(not c.visible and c.tools.visible,"ending: the village carries on afterwards")
	s._go()
	c._log()
	c._close()
	check(not c.finale.visible,"ending: the scroll is shown once")

func _run() -> void:
	_famine()
	var s = _scene()
	_pins(s.mountain)
	_outlook(s)
	_echo(s.mountain)
	s.free()
	_yields()
	_supports()
	s = _scene()
	await _finale(s)
	s.free()
	print("PASS playtest regressions" if failed==0 else "%d regression checks failed" % failed)
	quit(1 if failed else 0)
