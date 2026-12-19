extends RefCounted
const M = preload("res://pass_map.gd")
enum { PLANT, TRACK, MINERAL, RELIC }
const LABELS := ["草木","兽迹","矿石","遗物"]
const COLORS := [Color("#a4e780"),Color("#ffbd6d"),Color("#83ccff"),Color("#e2b4ff")]
const WORK := [10,14,24,12]
const BATCH := [3,2,3,1]
var known := {}
var field_notes := {}
var located := {}

func record(p: Vector2i,item: String,kind: int,description: String) -> void:
	var i := M.index(p)
	if i<0 or located.has(item) or known.has(i) or field_notes.has(i):
		return
	located[item] = true
	field_notes[i] = {"kind":kind,"item":item,"note":description,"year":-1,"reserve":9 if kind==MINERAL else BATCH[kind]}

func publish() -> void:
	known.merge(field_notes)
	field_notes.clear()

func renewal(i: int) -> String:
	return "每年春初恢复" if known[i].kind in [PLANT,TRACK] else "储量有限，不再生"

func remaining(i: int,day: int) -> int:
	var site: Dictionary = known[i]
	if site.kind in [PLANT,TRACK] and site.year==floori(day/16.0):
		return 0
	return site.reserve

func take(i: int,day: int) -> int:
	var site: Dictionary = known[i]
	var n := mini(remaining(i,day),BATCH[site.kind])
	if site.kind in [PLANT,TRACK]:
		site.year = floori(day/16.0)
	else:
		site.reserve -= n
	return n
