@tool
extends RefCounted

enum CellKind { AIR, SOFT, COMPACT, GRAVEL, ROCK, BEDROCK, SUPPORT, FRACTURED, WEAK, RUBBLE, STONE_POST, BEAM }
enum Shape { SINGLE, DOUBLE, PLATEAU, ASYMMETRIC }

const WIDTH := 64
const HEIGHT := 32
const COUNT := WIDTH * HEIGHT
const DEFAULT_CAPACITY := 1.95
const DEFAULT_SHOCK := 0.18
const WARNING_RATIO := 0.78
const ENTRY := Vector2i(53, 29)
const STEPS := [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]
const MATERIAL_NAMES := ["空气", "松软土壤", "紧实土壤", "碎石层", "坚硬岩层", "基岩", "木支柱", "断层破碎带", "软弱夹层", "坍塌碎石", "石支柱", "木横梁"]
const WORK: Array[int] = [0, 12, 20, 30, 60, 120, 24, 26, 18, 20, 55, 18]
const WEIGHT: Array[float] = [0.0, 2.0, 3.0, 4.0, 6.0, 8.0, 2.0, 4.0, 3.0, 4.0, 6.0, 1.0]
const CAPACITY: Array[float] = [1.0, 15.0, 30.0, 40.0, 100.0, 200.0, 210.0, 74.0, 70.0, 45.0, 320.0, 115.0]
const BOND: Array[float] = [1.0, 2.0, 8.0, 4.0, 60.0, 100.0, 75.0, 5.0, 3.0, 0.0, 85.0, 95.0]
const COLORS := [
	Color("#142630"), Color("#af795d"), Color("#91654f"), Color("#a68d69"),
	Color("#597d78"), Color("#475665"), Color("#e7b66b"), Color("#da7350"), Color("#b099cf"), Color("#c58054"), Color("#abc5d3"), Color("#c99858")
]

class Assessment:
	var counts := PackedInt32Array()
	var work_by_kind := PackedInt32Array()
	var work := 0
	var cells := 0
	var detached := 0
	var overloaded := 0
	var near_limit := 0
	var peak_ratio := 0.0
	var critical_cell := -1

	func _init() -> void:
		counts.resize(MATERIAL_NAMES.size())
		work_by_kind.resize(MATERIAL_NAMES.size())

	func unstable() -> bool:
		return detached + overloaded > 0


var initial_assessment: Assessment
var assessment: Assessment
var terrain_seed := 1
var mountain_shape := Shape.SINGLE
var shape_seed := 0
var geology_seed := 0
var peak_height := 0
var roughness := 5
var soil_depth := 3
var gravel_level := 18
var gravel_thickness := 2
var dip_angle := 0
var fold_amplitude := 0
var fault_count := 0
var fault_throw := 0
var weak_thickness := 0
var demo_map := false

# Opening survey only. Excavation does not rewrite the geological baseline.
var surface_work := PackedInt32Array()
var hard_outcrops := 0
var longest_easy_run := 0
var cliff_count := 0
const EASY_WORK := 30
const LITHIFIED_DEPTH := 13
var material := PackedInt32Array()
const FAILURE_RATIO := 2.0
const DAMAGE_LIMIT := 100.0
const HARDNESS := [0, 1, 1, 2, 4, 5, 2, 3, 2, 1, 4, 2]

# Multi-cell and surface operations use tool IDs, never material indices.
const FRAME := 100
const REINFORCE := 101
const COSTS := {
	CellKind.SUPPORT: Vector3i(2, 0, 3), CellKind.STONE_POST: Vector3i(0, 4, 6),
	CellKind.BEAM: Vector3i(3, 0, 4), FRAME: Vector3i(7, 0, 10), REINFORCE: Vector3i(1, 2, 5)
}
var construction_cost := Vector3i.ZERO # wood, stone, labor
# Walkable timber arches carry the roof without blocking the tunnel.
var arches := {}
var reinforced := PackedByteArray()
var damage := PackedFloat32Array()
var at_risk := -1
var straining := 0
var health := PackedInt32Array()
var shock := PackedFloat32Array()

# Maximum two-sided unsupported roof width, in tiles.
const MAX_SPAN := [0, 1, 2, 1, 6, 10, 2, 2, 2, 0, 2, 4]
var roof_span := PackedInt32Array()
var span_ratio := PackedFloat32Array()
var main_receiver := PackedInt32Array()
var distance := PackedInt32Array()
var cell_load := PackedFloat32Array()
var cell_ratio := PackedFloat32Array()
var bond_ratio := PackedFloat32Array()
var cut_off := PackedInt32Array()
var neighbors: Array[PackedInt32Array] = []
var connected_count := 0
var detached_count := 0
var overloaded_count := 0
var collapsed_count := 0
var excavated_count := 0
var mass := PackedFloat32Array()
var compacted := PackedByteArray()
var initial_mass := 0.0
var added_mass := 0.0
var cleared_mass := 0.0
var current_mass := 0.0
var destinations := PackedInt32Array()
var tick := 0
var capacity_scale := DEFAULT_CAPACITY
var shock_strength := DEFAULT_SHOCK
var last_edit := -1
var last_radius := 0

# Sandbox keeps its legacy coordinates. A level may provide a wider grid.
var _columns := WIDTH
var _cells := COUNT
var _layout := PackedByteArray()
var _buttress := PackedByteArray()

func _init(layout := PackedByteArray()) -> void:
	if not layout.is_empty():
		assert(layout.size()%HEIGHT==0)
		_layout = layout
		_cells = layout.size()
		_columns = floori(float(_cells)/HEIGHT)
		# Intact rock behind natural galleries carries part of the vertical load.
		# New tunnels never gain this contact, and cutting the rib removes it.
		_buttress.resize(_cells)
		for i in range(_columns,_cells-_columns):
			if layout[i] and not layout[i+_columns] and i%_columns>=27 and i%_columns<_columns-2:
				for delta in [-2,-1,0,1,2]:
					for rise in mini(4,floori(float(i)/_columns)):
						_buttress[i+delta-rise*_columns] = 1
	for i in _cells:
		var links := PackedInt32Array()
		for direction in STEPS:
			var neighbor := _grid_index(_grid_point(i) + direction)
			if neighbor >= 0:
				links.append(neighbor)
		neighbors.append(links)
	mass.resize(_cells)
	compacted.resize(_cells)
	material.resize(_cells)
	reinforced.resize(_cells)
	damage.resize(_cells)
	health.resize(_cells)
	shock.resize(_cells)
	roof_span.resize(_cells)
	span_ratio.resize(_cells)
	main_receiver.resize(_cells)
	distance.resize(_cells)
	cell_load.resize(_cells)
	cell_ratio.resize(_cells)
	bond_ratio.resize(_cells)
	cut_off.resize(_cells)
	reset()


static func index(p: Vector2i) -> int:
	if p.x < 0 or p.y < 0 or p.x >= WIDTH or p.y >= HEIGHT:
		return -1
	return p.y * WIDTH + p.x


static func point(i: int) -> Vector2i:
	return Vector2i(i % WIDTH, floori(float(i) / WIDTH))


static func is_anchor(i: int) -> bool:
	return i >= COUNT - WIDTH and i < COUNT


func _grid_index(p: Vector2i) -> int:
	if p.x < 0 or p.y < 0 or p.x >= _columns or p.y >= HEIGHT:
		return -1
	return p.y * _columns + p.x


func _grid_point(i: int) -> Vector2i:
	return Vector2i(i % _columns, floori(float(i) / _columns))


func _grid_is_anchor(i: int) -> bool:
	return i >= _cells - _columns and i < _cells


func reset() -> void:
	surface_work.resize(_columns)
	surface_work.fill(0)
	hard_outcrops = 0
	longest_easy_run = 0
	cliff_count = 0
	mass.fill(0)
	compacted.fill(0)
	added_mass = 0
	cleared_mass = 0
	destinations.clear()
	material.fill(CellKind.AIR)
	reinforced.fill(0)
	arches.clear()
	construction_cost = Vector3i.ZERO
	damage.fill(0)
	health.fill(0)
	shock.fill(0.0)
	tick = 0
	collapsed_count = 0
	excavated_count = 0
	last_edit = -1
	last_radius = 0
	for x in _columns:
		_set_cell(_grid_index(Vector2i(x, HEIGHT - 1)), CellKind.BEDROCK)
	if not _layout.is_empty():
		for i in _cells:
			_set_cell(i,_layout[i])
	elif not demo_map:
		_generate_terrain()
	else:
		_generate_demo()
	recalculate()
	initial_mass = current_mass
	initial_assessment = assessment


func _generate_demo() -> void:
	# Fixed geology and an open adit make edits easy to reproduce.
	var profile := [
		Vector2i(3, 29), Vector2i(8, 24), Vector2i(12, 21), Vector2i(16, 16),
		Vector2i(19, 15), Vector2i(23, 9), Vector2i(27, 6), Vector2i(31, 10),
		Vector2i(35, 11), Vector2i(39, 16), Vector2i(43, 21), Vector2i(47, 30)
	]
	for segment in range(profile.size() - 1):
		var left: Vector2i = profile[segment]
		var right: Vector2i = profile[segment + 1]
		for x in range(left.x, right.x):
			var surface := roundi(lerpf(left.y, right.y, float(x - left.x) / (right.x - left.x)))
			for y in range(surface, HEIGHT - 1):
				var depth := y - surface
				var kind := CellKind.ROCK
				if depth == 0:
					kind = CellKind.SOFT
				elif depth <= 2:
					kind = CellKind.COMPACT
				elif depth == 3 and (x < 14 or x > 36):
					kind = CellKind.GRAVEL
				if y >= 27:
					kind = CellKind.BEDROCK
				_set_cell(_grid_index(Vector2i(x, y)), kind)
	for x in range(4, 23):
		_set_cell(_grid_index(Vector2i(x, 29)), CellKind.AIR)
		_set_cell(_grid_index(Vector2i(x, 28)), CellKind.AIR)
	for x in [8, 12, 16, 19, 21]:
		_set_cell(_grid_index(Vector2i(x, 29)), CellKind.SUPPORT)
		_set_cell(_grid_index(Vector2i(x, 28)), CellKind.SUPPORT)
	# The right-hand test platform has just one path to the foundation.
	for x in range(50, 57):
		_set_cell(_grid_index(Vector2i(x, 25)), CellKind.ROCK)
	for x in range(51, 56):
		_set_cell(_grid_index(Vector2i(x, 24)), CellKind.ROCK)
	for y in range(26, 31):
		_set_cell(_grid_index(Vector2i(53, y)), CellKind.SUPPORT)


func resolved_seed(channel: String, override_seed: int) -> int:
	if override_seed > 0:
		return override_seed
	return ("%s/%d" % [channel, terrain_seed]).hash() % 999999 + 1


func _ridge(rng: RandomNumberGenerator, peak: int) -> Array[Vector2]:
	# Each point stores a grid column and a fraction of the summit height.
	var ridge: Array[Vector2] = [Vector2(2, 0)]
	match mountain_shape:
		Shape.DOUBLE:
			var left := rng.randi_range(15, 23)
			var right := rng.randi_range(40, 48)
			var secondary := rng.randf_range(0.76, 0.94)
			var left_taller := peak < _columns / 2
			ridge.append(Vector2(left, 1.0 if left_taller else secondary))
			ridge.append(Vector2(rng.randi_range(29, 34), rng.randf_range(0.32, 0.48)))
			ridge.append(Vector2(right, secondary if left_taller else 1.0))
		Shape.PLATEAU:
			var radius := rng.randi_range(7, 11)
			ridge.append(Vector2(peak - radius, 1))
			ridge.append(Vector2(peak + radius, 1))
		Shape.ASYMMETRIC:
			var offset := rng.randi_range(9, 14)
			ridge.append(Vector2(2 + offset if peak < _columns / 2 else _columns - 3 - offset, 1))
		Shape.SINGLE:
			ridge.append(Vector2(peak, 1))
	ridge.append(Vector2(_columns - 3, 0))
	return ridge


func _faults(layer_seed: int) -> Array[Vector2]:
	# Each fault crosses row 18 at x, with horizontal drift y per row.
	var rng := RandomNumberGenerator.new()
	rng.seed = layer_seed
	var faults: Array[Vector2] = []
	for i in fault_count:
		var center := (_columns - 1) * 0.5 + (i - (fault_count - 1) * 0.5) * 12
		var drift := rng.randf_range(0.25, 0.5)
		if rng.randf() < 0.5:
			drift = -drift
		faults.append(Vector2(center + rng.randf_range(-3, 3), drift))
	return faults


func _rock_kind(x: int, y: int, gravel_top: int, faults: Array[Vector2], seam: int) -> int:
	# Measure depth in the displaced rock block. Alternate the slip direction.
	var depth := y - gravel_top
	for i in faults.size():
		var fault := faults[i]
		var distance_x := x - roundi(fault.x + (y - 18) * fault.y)
		if distance_x == 0:
			return CellKind.FRACTURED
		if distance_x > 0:
			depth -= fault_throw if i % 2 == 0 else -fault_throw
	if depth >= 0 and depth < gravel_thickness:
		return CellKind.GRAVEL
	var weak_top := gravel_thickness + 2
	if depth >= weak_top and depth < weak_top + seam:
		return CellKind.WEAK
	return CellKind.ROCK


# Compress a section of a flank into a scarp. Keep every ridge control
# point (including saddle and plateau endpoints) at its original height.
func _scarp(t: float, left: Vector2, right: Vector2, height: float, seed_value: int) -> float:
	var rise := absf(left.y - right.y) * height
	if roughness == 0 or rise < 8.0:
		return t
	var center := 0.30 + 0.40 * float((seed_value + int(left.x) * 37) % 101) / 100.0
	var half_width := 0.72 / (right.x - left.x)
	var step := smoothstep(center - half_width, center + half_width, t)
	return lerpf(t, step, minf(0.32, 0.8 * roughness / rise))


# Sedimentary lenses taper towards the ends. The geology seed controls
# position independently of the silhouette and fault random stream.
func _seam_depth(x: int, layer_seed: int) -> int:
	var band := floori(float(x + layer_seed % 17) / 17.0)
	var phase := (x + layer_seed % 17) % 17
	var lens := ("%d/lens/%d" % [layer_seed, band]).hash()
	phase -= lens % 3
	var length := 10 + (lens >> 3) % 5
	return clampi(mini(phase, length - phase), 0, weak_thickness)


func _generate_terrain() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = resolved_seed("shape", shape_seed)
	var peak := rng.randi_range(22, 41)
	var height := float(peak_height) if peak_height > 0 else rng.randf_range(18.0, 26.0)
	var ridge := _ridge(rng, peak)
	var segment := 0
	var noise := FastNoiseLite.new()
	noise.seed = rng.seed
	noise.frequency = 0.09
	var geology := FastNoiseLite.new()
	geology.seed = resolved_seed("geology", geology_seed)
	geology.frequency = 0.09
	var faults := _faults(geology.seed)
	var slope := tan(deg_to_rad(float(dip_angle)))
	var phase := TAU * (geology.seed % 997) / 997.0
	var profile := PackedInt32Array()
	profile.resize(_columns)
	for x in range(2, _columns - 2):
		if x > ridge[segment + 1].x:
			segment += 1
		var left := ridge[segment]
		var right := ridge[segment + 1]
		var t := inverse_lerp(left.x, right.x, x)
		var relief := height * lerpf(left.y, right.y, _scarp(t, left, right, height, noise.seed))
		# Fade the noise at the peaks and saddle. Keep the plateau level.
		var amplitude := float(roughness)
		if mountain_shape != Shape.SINGLE:
			amplitude *= minf(1.0, height * absf(right.y - left.y) * 0.03)
		relief += amplitude * noise.get_noise_1d(x) * sin(PI * t)
		profile[x] = clampi(roundi(relief), 0, ceili(height))

	var run := 0
	# Read neighboring columns only after the entire silhouette exists.
	for x in range(2, _columns - 2):
		var h := profile[x]
		if h == 0:
			run = 0
			continue
		var surface := HEIGHT - 1 - h
		if absi(h - profile[x - 1]) >= 3:
			cliff_count += 1
		var grade := absf(profile[x + 2] - profile[x - 2]) / 4.0
		var drop := h - mini(profile[x - 1], profile[x + 1])
		var valley := mini(profile[x - 2], profile[x + 2]) - h >= 1
		var toe := maxi(profile[x - 1], profile[x + 1]) - h >= 3
		var crown := h >= height * 0.91
		var exposure := geology.get_noise_2d(x, 73.0)
		var soil := soil_depth
		if valley or h <= height * 0.22:
			soil += 2
		elif grade >= 0.75:
			soil -= 2
		if drop >= 2 or grade >= 1.5 or (crown and exposure > -0.28):
			soil = 0
		elif not valley and h > height * 0.22 and grade >= 0.5 and exposure > 0.18:
			soil = 0
		soil = clampi(soil, 0, 6)
		var seam := _seam_depth(x, geology.seed)
		var dip := (x - (_columns - 1) * 0.5) * slope
		var fold := fold_amplitude * sin(TAU * x / 32.0 + phase)
		var gravel_top := gravel_level + roundi(dip + fold + 4.0 * geology.get_noise_1d(x))
		for y in range(surface, HEIGHT - 1):
			var depth := y - surface
			var kind := CellKind.ROCK
			if depth == 0 and toe:
				kind = CellKind.GRAVEL
			elif depth == 0 and soil > 0:
				kind = CellKind.SOFT
			elif depth < soil:
				kind = CellKind.COMPACT
			elif y >= 28:
				kind = CellKind.BEDROCK
			else:
				kind = _rock_kind(x, y, gravel_top, faults, seam)
				# Deep sediment grades into cemented rock under the massif.
				if kind == CellKind.GRAVEL and depth >= LITHIFIED_DEPTH:
					kind = CellKind.ROCK
			if depth == 0:
				surface_work[x] = WORK[kind]
				if WORK[kind] <= EASY_WORK:
					run += 1
					longest_easy_run = maxi(longest_easy_run, run)
				else:
					hard_outcrops += 1
					run = 0
			_set_cell(_grid_index(Vector2i(x, y)), kind)


func _set_cell(i: int, kind: int) -> void:
	mass[i] = WEIGHT[kind]
	compacted[i] = 0
	material[i] = kind
	reinforced[i] = 0
	damage[i] = 0.0
	health[i] = WORK[kind]
	shock[i] = 0.0


func excavate(i: int, effort: int) -> bool:
	if i < 0 or i >= _cells or _grid_is_anchor(i) or material[i] == CellKind.AIR or effort <= 0:
		return false
	last_edit = i
	last_radius = 0
	health[i] = maxi(health[i] - effort, 0)
	if health[i] > 0 and not _layout.is_empty():
		# Partial cuts leave support and mass unchanged in the expedition.
		return true
	if health[i] == 0:
		cleared_mass += mass[i]
		last_radius = influence_radius(i)
		_set_cell(i, CellKind.AIR)
		excavated_count += 1
		_disturb(i, last_radius)
	recalculate()
	return true


static func is_post(kind: int) -> bool:
	return kind == CellKind.SUPPORT or kind == CellKind.STONE_POST


func _foundation(i: int) -> bool:
	if _grid_is_anchor(i):
		return true
	return distance[i] >= 0 and utilization(i) <= 1.0 and material[i] not in [
		CellKind.AIR, CellKind.RUBBLE, CellKind.SOFT, CellKind.BEAM
	]


func footprint(i: int, tool: int) -> PackedInt32Array:
	if tool == CellKind.BEAM or tool == FRAME:
		if i % _columns == 0 or i % _columns == _columns - 1 or i >= _cells - _columns:
			return PackedInt32Array()
		if tool == FRAME:
			return PackedInt32Array([i - 1, i, i + 1, i + _columns - 1, i + _columns + 1])
		return PackedInt32Array([i - 1, i, i + 1])
	return PackedInt32Array([i])


func construction_error(i: int, tool: int) -> String:
	if i < 0 or i >= _cells or _grid_is_anchor(i):
		return "不能在地基或地图外施工"
	if tool == REINFORCE:
		if material[i] not in [CellKind.ROCK, CellKind.BEDROCK, CellKind.WEAK, CellKind.FRACTURED]:
			return "请选择硬岩、基岩、软弱夹层或破碎带"
		if distance[i] < 0 or reinforced[i]:
			return "岩块已失联或已加固"
		return ""
	if tool != FRAME and (tool <= CellKind.AIR or tool >= MATERIAL_NAMES.size()):
		return "无效材料"
	var cells := footprint(i, tool)
	if cells.is_empty():
		return "横梁中心两侧各需一格"
	for j in cells:
		if material[j] != CellKind.AIR:
			return "施工范围内有障碍"
	if is_post(tool) and not _foundation(i + _columns):
		return "柱底需要稳定岩土或支柱，不能立在浮石或松土上"
	if tool == FRAME:
		if not _foundation(i + 2 * _columns - 1) or not _foundation(i + 2 * _columns + 1):
			return "支撑架两脚下方都需要稳定基础"
	if tool == CellKind.BEAM:
		if not _foundation(i + _columns) and not (_foundation(i + _columns - 1) and _foundation(i + _columns + 1)):
			return "横梁下方需有中柱，或两端都有支承"
	return ""


func place(i: int, kind: int) -> bool:
	if not construction_error(i, kind).is_empty():
		return false
	last_edit = i
	last_radius = 0
	if kind == REINFORCE:
		reinforced[i] = 1
		damage[i] = maxf(0.0, damage[i] - 40.0)
	else:
		for j in footprint(i, kind):
			var part := kind
			if kind == FRAME:
				part = CellKind.BEAM if j <= i + 1 else CellKind.SUPPORT
			_set_cell(j, part)
			added_mass += mass[j]
	construction_cost += COSTS.get(kind, Vector3i.ZERO)
	recalculate()
	return true


# Keep the sandbox timeline and all live arrays untouched during hover.
func preview_into(copy: RefCounted, i: int, tool: int) -> void:
	for key in ["material", "mass", "health", "shock", "compacted", "damage", "reinforced", "distance", "cell_ratio", "bond_ratio", "span_ratio"]:
		copy.set(key, get(key).duplicate())
	copy.capacity_scale = capacity_scale
	copy.initial_mass = initial_mass
	copy.cleared_mass = cleared_mass
	copy.added_mass = added_mass
	copy.construction_cost = construction_cost
	copy.place(i, tool)


func _disturb(center: int, radius: int) -> void:
	var p := _grid_point(center)
	for y in range(maxi(0, p.y - radius), mini(HEIGHT, p.y + radius + 1)):
		for x in range(maxi(0, p.x - radius), mini(_columns, p.x + radius + 1)):
			var steps_away := absi(x - p.x) + absi(y - p.y)
			var neighbor := _grid_index(Vector2i(x, y))
			if steps_away > 0 and steps_away <= radius and material[neighbor] != CellKind.AIR:
				if not _grid_is_anchor(neighbor):
					var falloff := float(radius + 1 - steps_away) / radius
					shock[neighbor] = maxf(shock[neighbor], shock_strength * falloff)


func influence_radius(i: int) -> int:
	if i < 0 or i >= _cells or _grid_is_anchor(i) or material[i] == CellKind.AIR:
		return 0
	# A heavily loaded shared path still matters when alternate paths exist.
	var carried := maxf(0.0, cell_load[i] - mass[i])
	var importance := float(cut_off[i]) + carried / 12.0
	return clampi(1 + floori(sqrt(importance)), 1, 8)


func integrity(i: int) -> float:
	# Chips from excavation track work only. Cracks persist after shock fades.
	var bonus := 1.25 if reinforced[i] else 1.0
	return bonus * (1.0 - 0.40 * damage[i] / DAMAGE_LIMIT) * (1.0 - shock[i])


func damage_step(i: int) -> float:
	if _grid_is_anchor(i) or material[i] == CellKind.AIR or material[i] == CellKind.RUBBLE:
		return 0.0
	var ratio := utilization(i)
	if distance[i] < 0 or ratio >= FAILURE_RATIO:
		return DAMAGE_LIMIT
	if ratio <= 1.0:
		return 0.0
	var overload := ratio - 1.0
	return snappedf(4.0 + 36.0 * overload * overload, 0.01)


func steps_to_failure(i: int) -> int:
	var rate := damage_step(i)
	return ceili((DAMAGE_LIMIT - damage[i]) / rate) if rate > 0 else 0


func bearing(i: int) -> float:
	var strength := CAPACITY[material[i]]
	# Buried gravel resists compression when both sides confine it. Opening
	# a face releases that bonus immediately. Cohesion is unchanged.
	if material[i] == CellKind.GRAVEL and i % _columns > 0 and i % _columns < _columns - 1:
		if material[i - 1] != CellKind.AIR and material[i + 1] != CellKind.AIR and material[i + _columns] != CellKind.AIR:
			strength *= 1.35
	if compacted[i]:
		# Confined debris carries compression without failing a second time.
		strength = maxf(strength, HEIGHT * WEIGHT[CellKind.BEDROCK] / capacity_scale)
	return strength * capacity_scale * integrity(i)


func _vertical_contact(a: int, b: int) -> bool:
	return material[a] == CellKind.RUBBLE or material[b] == CellKind.RUBBLE


func utilization(i: int) -> float:
	return maxf(span_ratio[i], maxf(cell_ratio[i], bond_ratio[i]))


func _free_span(i: int) -> bool:
	return distance[i] >= 0 and material[i] != CellKind.RUBBLE and material[i + _columns] == CellKind.AIR and not arches.has(i + _columns)


func _measure_roofs() -> void:
	roof_span.fill(0)
	span_ratio.fill(0)
	for y in HEIGHT - 1:
		var end := (y + 1) * _columns
		var i := end - _columns
		while i < end:
			if not _free_span(i):
				i += 1
				continue
			var start := i
			while i < end and _free_span(i):
				i += 1
			var left := start % _columns != 0 and distance[start - 1] >= 0 and (distance[start - 1 + _columns] >= 0 or arches.has(start - 1 + _columns))
			var right := i < end and distance[i] >= 0 and (distance[i + _columns] >= 0 or arches.has(i + _columns))
			# Stress peaks at midspan or at the free end of a cantilever.
			for j in range(start, i):
				var reach := mini(j - start + 1 if left else _columns, i - j if right else _columns)
				roof_span[j] = i - start
				var effective := mini(2 * reach, i - start) if left and right else 2 * mini(reach, i - start)
				span_ratio[j] = float(effective) / (MAX_SPAN[material[j]] + 2 * reinforced[j])


func recalculate() -> void:
	distance.fill(-1)
	cell_load.fill(0.0)
	cell_ratio.fill(0.0)
	bond_ratio.fill(0.0)
	var order := PackedInt32Array()
	for i in range(_cells - _columns, _cells):
		distance[i] = 0
		order.append(i)
	var head := 0
	while head < order.size():
		var current := order[head]
		head += 1
		for neighbor in neighbors[current]:
			if is_post(material[neighbor]) and neighbor != current - _columns:
				continue
			if material[neighbor] == CellKind.BEAM and neighbor != current - _columns:
				if material[current] != CellKind.BEAM or absi(current - neighbor) != 1:
					continue
			if _vertical_contact(current, neighbor) and neighbor != current - _columns:
				continue
			if material[neighbor] != CellKind.AIR and distance[neighbor] < 0:
				distance[neighbor] = distance[current] + 1
				order.append(neighbor)

	_measure_roofs()
	_distribute_load(order)

	connected_count = order.size() - _columns
	# Replace the snapshot so later edits never mutate the opening assessment.
	at_risk = -1
	straining = 0
	var soonest := 2147483647
	current_mass = 0.0
	assessment = Assessment.new()
	for i in range(_cells - _columns):
		var kind := material[i]
		if kind == CellKind.AIR:
			continue
		current_mass += mass[i]
		assessment.cells += 1
		assessment.counts[kind] += 1
		assessment.work_by_kind[kind] += health[i]
		assessment.work += health[i]
		var steps := steps_to_failure(i)
		if steps > 0:
			straining += 1
			if steps < soonest:
				soonest = steps
				at_risk = i
		if distance[i] < 0:
			if assessment.detached == 0:
				assessment.critical_cell = i
			assessment.detached += 1
			continue
		var ratio := utilization(i)
		if ratio > assessment.peak_ratio:
			assessment.peak_ratio = ratio
			if assessment.detached == 0:
				assessment.critical_cell = i
		if ratio > 1.0:
			assessment.overloaded += 1
		elif ratio >= WARNING_RATIO:
			assessment.near_limit += 1
	detached_count = assessment.detached
	overloaded_count = assessment.overloaded
	_measure_cut_off()


# Balance excess pressure across neighboring columns before passing it down.
# Only incoming load can move. Self-weight stays on the tile.
func _balance_row(order: PackedInt32Array, lo: int, hi: int, caps: PackedFloat32Array) -> void:
	for pass_id in 2:
		for cursor in range(lo, hi + 1):
			var i := order[cursor]
			var excess := cell_load[i] + mass[i] - 0.90 * caps[i]
			if excess <= 0.0:
				continue
			for side: int in [-1, 1]:
				var j := i + (side if pass_id == 0 else -side)
				if j < 0 or absi(j % _columns - i % _columns) != 1 or distance[j] != distance[i] or _vertical_contact(i, j):
					continue
				if is_post(material[i]) or is_post(material[j]):
					continue
				var spare := 0.90 * caps[j] - cell_load[j] - mass[j]
				var limit := minf(BOND[material[i]] * integrity(i), BOND[material[j]] * integrity(j)) * capacity_scale
				var shift := minf(minf(excess, spare), minf(cell_load[i], limit * 0.5))
				if shift > 0.0:
					cell_load[i] -= shift
					cell_load[j] += shift
					excess -= shift


func _distribute_load(order: PackedInt32Array) -> void:
	main_receiver.fill(-1)
	var capacities := PackedFloat32Array()
	capacities.resize(_cells)
	for i in order:
		capacities[i] = bearing(i)
	var receivers := PackedInt32Array()
	var strengths := PackedFloat32Array()
	var weights := PackedFloat32Array()
	# Strictly decreasing distance keeps transfers acyclic, including side ties
	# around cavities. A diagonal requires an intact corner and cannot bridge air.
	var lo := order.size()
	for cursor in range(order.size() - 1, -1, -1):
		if cursor < lo:
			lo = cursor
			while lo > 0 and distance[order[lo - 1]] == distance[order[cursor]]:
				lo -= 1
			if lo >= _columns:
				_balance_row(order, lo, cursor, capacities)
		var i := order[cursor]
		cell_load[i] += mass[i]
		if not _layout.is_empty() and _buttress[i] and material[i]==_layout[i]:
			var rear := cell_load[i]*0.92*minf(1.0,integrity(i))
			cell_load[_cells-_columns+i%_columns] += rear
			cell_load[i] -= rear
		cell_ratio[i] = cell_load[i] / capacities[i]
		if _grid_is_anchor(i):
			continue
		receivers.clear()
		strengths.clear()
		weights.clear()
		var total := 0.0
		for offset: int in [_columns, _columns - 1, _columns + 1, -1, 1, -_columns]:
			var j := i + offset
			if j < 0 or absi(j % _columns - i % _columns) > 1 or distance[j] < 0 or distance[j] >= distance[i]:
				continue
			if is_post(material[i]) and offset != _columns:
				continue
			if material[i] == CellKind.BEAM and offset != _columns and (absi(offset) != 1 or material[j] != CellKind.BEAM):
				continue
			if _vertical_contact(i, j) and offset != _columns:
				continue
			var strength := minf(capacities[i], capacities[j])
			var factor := 1.0
			if offset > 1 and offset != _columns:
				var side := j - _columns
				if distance[side] < 0 or material[side] == CellKind.RUBBLE:
					continue
				factor = 0.48
			elif offset <= 1:
				strength = minf(BOND[material[i]] * integrity(i), BOND[material[j]] * integrity(j)) * capacity_scale
				factor = 0.35 if offset == -_columns else 0.60
			var weight := strength * factor
			receivers.append(j)
			strengths.append(strength)
			weights.append(weight)
			total += weight
		var largest := 0.0
		for k in receivers.size():
			var sent := cell_load[i] * weights[k] / total
			cell_load[receivers[k]] += sent
			bond_ratio[i] = maxf(bond_ratio[i], sent / strengths[k])
			if sent > largest:
				largest = sent
				main_receiver[i] = receivers[k]


func _measure_cut_off() -> void:
	# Iterative articulation-point traversal. The foundation row joins all anchors.
	# A child's subtree is cut off if its lowest reachable visit is the parent or later.
	cut_off.fill(0)
	var visit := PackedInt32Array()
	var low := PackedInt32Array()
	var subtree := PackedInt32Array()
	var next_edge := PackedInt32Array()
	visit.resize(_cells)
	low.resize(_cells)
	subtree.resize(_cells)
	next_edge.resize(_cells)
	var stack := PackedInt32Array([_cells - _columns])
	var serial := 1
	visit[stack[0]] = serial
	low[stack[0]] = serial
	subtree[stack[0]] = 1
	while not stack.is_empty():
		var i := stack[stack.size() - 1]
		var edge := next_edge[i]
		if edge < neighbors[i].size():
			var neighbor := neighbors[i][edge]
			next_edge[i] += 1
			if _vertical_contact(i, neighbor) and absi(i - neighbor) != _columns:
				continue
			if material[neighbor] == CellKind.AIR:
				continue
			if stack.size() > 1 and neighbor == stack[stack.size() - 2]:
				continue
			if visit[neighbor] != 0:
				low[i] = mini(low[i], visit[neighbor])
				continue
			serial += 1
			visit[neighbor] = serial
			low[neighbor] = serial
			subtree[neighbor] = 1
			stack.append(neighbor)
			continue
		stack.resize(stack.size() - 1)
		if stack.is_empty():
			break
		var parent := stack[stack.size() - 1]
		low[parent] = mini(low[parent], low[i])
		subtree[parent] += subtree[i]
		if low[i] >= visit[parent]:
			cut_off[parent] += subtree[i]


func _landing(i: int) -> int:
	var below := i + _columns
	if material[below] == CellKind.AIR:
		return below
	# A diagonal move needs an open side, so rubble cannot cross a wall.
	var first := 1 if (i + tick) % 2 == 0 else -1
	for side: int in [first, -first]:
		if i % _columns + side < 0 or i % _columns + side >= _columns:
			continue
		if material[i + side] == CellKind.AIR and material[below + side] == CellKind.AIR:
			return below + side
	return i


# The expedition advances only the exposed parcel at the working face.
# Stop after the first impact; other seams are evaluated on subsequent cuts.
func fall_at_face(face: int) -> bool:
	if face < _columns or face >= _cells or material[face] != CellKind.AIR or arches.has(face):
		return false
	var roof := face - _columns
	if material[roof] in [CellKind.AIR, CellKind.RUBBLE] or reinforced[roof]:
		return false
	var parcel := mass[roof]
	_set_cell(roof,CellKind.AIR)
	_set_cell(face,CellKind.RUBBLE)
	mass[face] = parcel
	compacted[face] = 1
	collapsed_count += 1
	recalculate()
	assert(current_mass + cleared_mass == initial_mass + added_mass)
	return true


func advance() -> PackedInt32Array:
	var origins := PackedInt32Array()
	destinations = PackedInt32Array()
	# Read failure thresholds from the previous assessment. Bottom-up movement
	# reserves each destination immediately and moves each parcel at most once.
	for i in range(_cells - _columns - 1, -1, -1):
		if material[i] == CellKind.AIR:
			continue
		if material[i] != CellKind.RUBBLE:
			damage[i] += damage_step(i)
			if damage[i] < DAMAGE_LIMIT:
				continue
			var original_mass := mass[i]
			_set_cell(i, CellKind.RUBBLE)
			mass[i] = original_mass
			collapsed_count += 1
		var target := _landing(i)
		if target == i:
			compacted[i] = 1
			continue
		_set_cell(target, CellKind.RUBBLE)
		mass[target] = mass[i]
		health[target] = health[i]
		_set_cell(i, CellKind.AIR)
		origins.append(i)
		destinations.append(target)
	for i in _cells:
		shock[i] *= 0.62
		if shock[i] < 0.006:
			shock[i] = 0.0
	tick += 1
	recalculate()
	assert(current_mass + cleared_mass == initial_mass + added_mass)
	return origins
