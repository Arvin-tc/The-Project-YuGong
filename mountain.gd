@tool
extends RefCounted

enum CellKind { AIR, SOFT, COMPACT, GRAVEL, ROCK, BEDROCK, SUPPORT }

const WIDTH := 64
const HEIGHT := 32
const COUNT := WIDTH * HEIGHT
const DEFAULT_CAPACITY := 1.95
const DEFAULT_SHOCK := 0.18
const ENTRY := Vector2i(53, 29)
const STEPS := [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]
const MATERIAL_NAMES := ["空气", "松软土壤", "紧实土壤", "碎石层", "坚硬岩层", "基岩", "支撑柱"]
const WORK: Array[int] = [0, 12, 20, 30, 60, 120, 24]
const WEIGHT: Array[float] = [0.0, 2.0, 3.0, 4.0, 6.0, 8.0, 2.0]
const CAPACITY: Array[float] = [1.0, 15.0, 30.0, 40.0, 100.0, 200.0, 210.0]
const BOND: Array[float] = [1.0, 2.0, 8.0, 4.0, 60.0, 100.0, 75.0]
const COLORS := [
	Color("#142630"), Color("#af795d"), Color("#91654f"), Color("#a68d69"),
	Color("#597d78"), Color("#475665"), Color("#e7b66b")
]

var terrain_seed := 1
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
		recalculate()
		return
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
	recalculate()


func _generate_terrain() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed
	var peak := rng.randi_range(22, 41)
	var height := rng.randf_range(18.0, 26.0)
	var noise := FastNoiseLite.new()
	noise.seed = terrain_seed
	noise.frequency = 0.09
	for x in range(2, WIDTH - 2):
		var flank := float(x - 2) / (peak - 2) if x <= peak else float(WIDTH - 3 - x) / (WIDTH - 3 - peak)
		var relief := height * flank + 5.0 * noise.get_noise_1d(x) * sin(PI * flank)
		var surface := HEIGHT - 1 - roundi(relief)
		var gravel_top := 18 + roundi(4.0 * noise.get_noise_1d(x + 110))
		for y in range(surface, HEIGHT - 1):
			var depth := y - surface
			var kind := CellKind.ROCK
			if depth == 0:
				kind = CellKind.SOFT
			elif depth <= 2:
				kind = CellKind.COMPACT
			elif y >= 28:
				kind = CellKind.BEDROCK
			elif y >= gravel_top and y < gravel_top + 2:
				kind = CellKind.GRAVEL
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
	if i < 0 or i >= COUNT or kind <= CellKind.AIR or kind > CellKind.SUPPORT:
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
	detached_count = 0
	overloaded_count = 0
	for i in range(COUNT - WIDTH):
		if material[i] == CellKind.AIR:
			continue
		if distance[i] < 0:
			detached_count += 1
		elif utilization(i) > 1.0:
			overloaded_count += 1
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
