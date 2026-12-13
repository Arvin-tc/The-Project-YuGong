@tool
extends RefCounted

enum CellKind { AIR, SOFT, COMPACT, GRAVEL, ROCK, BEDROCK, SUPPORT, FRACTURED, WEAK }
enum Shape { SINGLE, DOUBLE, PLATEAU, ASYMMETRIC }

const WIDTH := 64
const HEIGHT := 32
const COUNT := WIDTH * HEIGHT
const DEFAULT_CAPACITY := 1.95
const DEFAULT_SHOCK := 0.18
const WARNING_RATIO := 0.78
const ENTRY := Vector2i(53, 29)
const STEPS := [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]
const MATERIAL_NAMES := ["空气", "松软土壤", "紧实土壤", "碎石层", "坚硬岩层", "基岩", "支撑柱", "断层破碎带", "软弱夹层"]
const WORK: Array[int] = [0, 12, 20, 30, 60, 120, 24, 26, 18]
const WEIGHT: Array[float] = [0.0, 2.0, 3.0, 4.0, 6.0, 8.0, 2.0, 4.0, 3.0]
const CAPACITY: Array[float] = [1.0, 15.0, 30.0, 40.0, 100.0, 200.0, 210.0, 74.0, 70.0]
const BOND: Array[float] = [1.0, 2.0, 8.0, 4.0, 60.0, 100.0, 75.0, 5.0, 3.0]
const COLORS := [
	Color("#142630"), Color("#af795d"), Color("#91654f"), Color("#a68d69"),
	Color("#597d78"), Color("#475665"), Color("#e7b66b"), Color("#da7350"), Color("#b099cf")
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
var material := PackedInt32Array()
var health := PackedInt32Array()
var shock := PackedFloat32Array()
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
var tick := 0
var capacity_scale := DEFAULT_CAPACITY
var shock_strength := DEFAULT_SHOCK
var last_edit := -1
var last_radius := 0


func _init() -> void:
	for i in COUNT:
		var links := PackedInt32Array()
		for direction in STEPS:
			var neighbor := index(point(i) + direction)
			if neighbor >= 0:
				links.append(neighbor)
		neighbors.append(links)
	material.resize(COUNT)
	health.resize(COUNT)
	shock.resize(COUNT)
	distance.resize(COUNT)
	cell_load.resize(COUNT)
	cell_ratio.resize(COUNT)
	bond_ratio.resize(COUNT)
	cut_off.resize(COUNT)
	reset()


static func index(p: Vector2i) -> int:
	if p.x < 0 or p.y < 0 or p.x >= WIDTH or p.y >= HEIGHT:
		return -1
	return p.y * WIDTH + p.x


static func point(i: int) -> Vector2i:
	return Vector2i(i % WIDTH, floori(float(i) / WIDTH))


static func is_anchor(i: int) -> bool:
	return i >= COUNT - WIDTH and i < COUNT


func reset() -> void:
	material.fill(CellKind.AIR)
	health.fill(0)
	shock.fill(0.0)
	tick = 0
	collapsed_count = 0
	excavated_count = 0
	last_edit = -1
	last_radius = 0
	for x in WIDTH:
		_set_cell(index(Vector2i(x, HEIGHT - 1)), CellKind.BEDROCK)
	if not demo_map:
		_generate_terrain()
	else:
		_generate_demo()
	recalculate()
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
				_set_cell(index(Vector2i(x, y)), kind)
	for x in range(4, 23):
		_set_cell(index(Vector2i(x, 29)), CellKind.AIR)
		_set_cell(index(Vector2i(x, 28)), CellKind.AIR)
	for x in [12, 17, 21]:
		_set_cell(index(Vector2i(x, 29)), CellKind.SUPPORT)
		_set_cell(index(Vector2i(x, 28)), CellKind.SUPPORT)
	# The right-hand test platform has just one path to the foundation.
	for x in range(50, 57):
		_set_cell(index(Vector2i(x, 25)), CellKind.ROCK)
	for x in range(51, 56):
		_set_cell(index(Vector2i(x, 24)), CellKind.ROCK)
	for y in range(26, 31):
		_set_cell(index(Vector2i(53, y)), CellKind.SUPPORT)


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
			var left_taller := peak < WIDTH / 2
			ridge.append(Vector2(left, 1.0 if left_taller else secondary))
			ridge.append(Vector2(rng.randi_range(29, 34), rng.randf_range(0.32, 0.48)))
			ridge.append(Vector2(right, secondary if left_taller else 1.0))
		Shape.PLATEAU:
			var radius := rng.randi_range(7, 11)
			ridge.append(Vector2(peak - radius, 1))
			ridge.append(Vector2(peak + radius, 1))
		Shape.ASYMMETRIC:
			var offset := rng.randi_range(9, 14)
			ridge.append(Vector2(2 + offset if peak < WIDTH / 2 else WIDTH - 3 - offset, 1))
		Shape.SINGLE:
			ridge.append(Vector2(peak, 1))
	ridge.append(Vector2(WIDTH - 3, 0))
	return ridge


func _faults(layer_seed: int) -> Array[Vector2]:
	# Each fault crosses row 18 at x, with horizontal drift y per row.
	var rng := RandomNumberGenerator.new()
	rng.seed = layer_seed
	var faults: Array[Vector2] = []
	for i in fault_count:
		var center := (WIDTH - 1) * 0.5 + (i - (fault_count - 1) * 0.5) * 12
		var drift := rng.randf_range(0.25, 0.5)
		if rng.randf() < 0.5:
			drift = -drift
		faults.append(Vector2(center + rng.randf_range(-3, 3), drift))
	return faults


func _rock_kind(x: int, y: int, gravel_top: int, faults: Array[Vector2]) -> int:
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
	if depth >= weak_top and depth < weak_top + weak_thickness:
		return CellKind.WEAK
	return CellKind.ROCK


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
	for x in range(2, WIDTH - 2):
		if x > ridge[segment + 1].x:
			segment += 1
		var left := ridge[segment]
		var right := ridge[segment + 1]
		var t := inverse_lerp(left.x, right.x, x)
		var relief := height * lerpf(left.y, right.y, t)
		# Fade the noise at the peaks and saddle. Keep the plateau level.
		var amplitude := float(roughness)
		if mountain_shape != Shape.SINGLE:
			amplitude *= minf(1.0, height * absf(right.y - left.y) * 0.03)
		relief += amplitude * noise.get_noise_1d(x) * sin(PI * t)
		var surface := HEIGHT - 1 - clampi(roundi(relief), 0, ceili(height))
		var dip := (x - (WIDTH - 1) * 0.5) * slope
		var fold := fold_amplitude * sin(TAU * x / 32.0 + phase)
		var gravel_top := gravel_level + roundi(dip + fold + 4.0 * geology.get_noise_1d(x))
		for y in range(surface, HEIGHT - 1):
			var depth := y - surface
			var kind := CellKind.ROCK
			if depth == 0:
				kind = CellKind.SOFT
			elif depth < soil_depth:
				kind = CellKind.COMPACT
			elif y >= 28:
				kind = CellKind.BEDROCK
			else:
				kind = _rock_kind(x, y, gravel_top, faults)
			_set_cell(index(Vector2i(x, y)), kind)


func _set_cell(i: int, kind: int) -> void:
	material[i] = kind
	health[i] = WORK[kind]
	shock[i] = 0.0


func excavate(i: int, effort: int) -> bool:
	if i < 0 or i >= COUNT or is_anchor(i) or material[i] == CellKind.AIR or effort <= 0:
		return false
	last_edit = i
	last_radius = 0
	health[i] = maxi(health[i] - effort, 0)
	if health[i] == 0:
		last_radius = influence_radius(i)
		_set_cell(i, CellKind.AIR)
		excavated_count += 1
		_disturb(i, last_radius)
	recalculate()
	return true


func place(i: int, kind: int) -> bool:
	if i < 0 or i >= COUNT or kind <= CellKind.AIR or kind >= MATERIAL_NAMES.size():
		return false
	if material[i] != CellKind.AIR:
		return false
	last_edit = i
	last_radius = 0
	_set_cell(i, kind)
	recalculate()
	return true


func _disturb(center: int, radius: int) -> void:
	var p := point(center)
	for y in range(maxi(0, p.y - radius), mini(HEIGHT, p.y + radius + 1)):
		for x in range(maxi(0, p.x - radius), mini(WIDTH, p.x + radius + 1)):
			var steps_away := absi(x - p.x) + absi(y - p.y)
			var neighbor := index(Vector2i(x, y))
			if steps_away > 0 and steps_away <= radius and material[neighbor] != CellKind.AIR:
				if not is_anchor(neighbor):
					var falloff := float(radius + 1 - steps_away) / radius
					shock[neighbor] = maxf(shock[neighbor], shock_strength * falloff)


func influence_radius(i: int) -> int:
	if i < 0 or i >= COUNT or is_anchor(i) or material[i] == CellKind.AIR:
		return 0
	# A heavily loaded shared path still matters when alternate paths exist.
	var carried := maxf(0.0, cell_load[i] - WEIGHT[material[i]])
	var importance := float(cut_off[i]) + carried / 12.0
	return clampi(1 + floori(sqrt(importance)), 1, 8)


func integrity(i: int) -> float:
	var remaining := float(health[i]) / WORK[material[i]]
	return (0.45 + 0.55 * remaining) * (1.0 - shock[i])


func bearing(i: int) -> float:
	return CAPACITY[material[i]] * capacity_scale * integrity(i)


func utilization(i: int) -> float:
	return maxf(cell_ratio[i], bond_ratio[i])


func recalculate() -> void:
	distance.fill(-1)
	cell_load.fill(0.0)
	cell_ratio.fill(0.0)
	bond_ratio.fill(0.0)
	var order := PackedInt32Array()
	for i in range(COUNT - WIDTH, COUNT):
		distance[i] = 0
		order.append(i)
	var head := 0
	while head < order.size():
		var current := order[head]
		head += 1
		for neighbor in neighbors[current]:
			if material[neighbor] != CellKind.AIR and distance[neighbor] < 0:
				distance[neighbor] = distance[current] + 1
				order.append(neighbor)

	# Only route load to cells closer to a foundation, so each load is spread once.
	var receivers := PackedInt32Array()
	var strengths := PackedFloat32Array()
	var weights := PackedFloat32Array()
	for cursor in range(order.size() - 1, WIDTH - 1, -1):
		var current := order[cursor]
		cell_load[current] += WEIGHT[material[current]]
		cell_ratio[current] = cell_load[current] / bearing(current)
		receivers.clear()
		strengths.clear()
		weights.clear()
		var total_weight := 0.0
		for neighbor in neighbors[current]:
			if distance[neighbor] < 0 or distance[neighbor] >= distance[current]:
				continue
			var offset := neighbor - current
			var strength := minf(BOND[material[current]] * integrity(current),
				BOND[material[neighbor]] * integrity(neighbor)) * capacity_scale
			var direction_weight := 0.60
			if offset == WIDTH:
				# A downward contact bears compression. Side and upward contacts rely on cohesion.
				strength = minf(bearing(current), bearing(neighbor))
				direction_weight = 1.0
			elif offset == -WIDTH:
				direction_weight = 0.35
			var weight := strength * direction_weight
			receivers.append(neighbor)
			strengths.append(strength)
			weights.append(weight)
			total_weight += weight
		for j in receivers.size():
			var transmitted := cell_load[current] * weights[j] / total_weight
			cell_load[receivers[j]] += transmitted
			bond_ratio[current] = maxf(bond_ratio[current], transmitted / strengths[j])
	for i in range(COUNT - WIDTH, COUNT):
		cell_load[i] += WEIGHT[material[i]]
		cell_ratio[i] = cell_load[i] / bearing(i)

	connected_count = order.size() - WIDTH
	# Replace the snapshot so later edits never mutate the opening assessment.
	assessment = Assessment.new()
	for i in range(COUNT - WIDTH):
		var kind := material[i]
		if kind == CellKind.AIR:
			continue
		assessment.cells += 1
		assessment.counts[kind] += 1
		assessment.work_by_kind[kind] += health[i]
		assessment.work += health[i]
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


func _measure_cut_off() -> void:
	# Iterative articulation-point traversal. The foundation row joins all anchors.
	# A child's subtree is cut off if its lowest reachable visit is the parent or later.
	cut_off.fill(0)
	var visit := PackedInt32Array()
	var low := PackedInt32Array()
	var subtree := PackedInt32Array()
	var next_edge := PackedInt32Array()
	visit.resize(COUNT)
	low.resize(COUNT)
	subtree.resize(COUNT)
	next_edge.resize(COUNT)
	var stack := PackedInt32Array([COUNT - WIDTH])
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


func advance() -> PackedInt32Array:
	var falling := PackedInt32Array()
	# Use the state at the start of the tick to preserve visible collapse waves.
	for i in range(COUNT - WIDTH):
		if material[i] == CellKind.AIR:
			continue
		if distance[i] >= 0:
			if utilization(i) > 1.0:
				falling.append(i)
		elif material[i + WIDTH] == CellKind.AIR:
			falling.append(i)
	for i in COUNT:
		shock[i] *= 0.62
		if shock[i] < 0.006:
			shock[i] = 0.0
	for i in falling:
		_set_cell(i, CellKind.AIR)
	collapsed_count += falling.size()
	tick += 1
	recalculate()
	return falling
