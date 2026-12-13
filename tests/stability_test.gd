extends SceneTree

const M = preload("res://mountain.gd")
const K = M.CellKind


func _initialize() -> void:
	var m := M.new()
	m.demo_map = true
	m.reset()
	assert(not m.assessment.unstable())
	# Seven unsupported cells between posts, then split into two spans of three.
	var base := 30 * M.WIDTH + 54
	for x in [0, 8]:
		assert(m.place(base + x, K.SUPPORT))
	for x in 9:
		assert(m.place(base - M.WIDTH + x, K.ROCK))
	var center := base - M.WIDTH + 4
	assert(m.roof_span[center] == 7 and m.span_ratio[center] > 1.0)
	assert(m.place(base + 4, K.SUPPORT))
	assert(m.roof_span[center - 1] == 3 and m.span_ratio[center - 1] < 1.0)
	assert(m.cell_load[base + 4] > m.mass[base + 4])
	assert(m.excavate(base + 4, 24))
	m.advance()
	assert(m.damage[center] > 0 and m.material[center] == K.ROCK)
	var saved := m.damage[center]
	assert(m.place(base + 4, K.SUPPORT))
	for t in 20:
		m.advance()
	assert(m.damage[center] == saved and m.shock[center] == 0)
	var strength := m.bearing(center)
	assert(m.excavate(center, 8))
	assert(m.health[center] == 52 and m.bearing(center) == strength)
	assert(m.excavate(base + 4, 24))
	for t in 30:
		m.advance()
		if m.material[center] == K.AIR:
			break
	assert(m.material[base + 4] == K.RUBBLE)
	m.demo_map = false
	var count := 0
	for n in 100:
		m.terrain_seed = n + 1
		m.mountain_shape = n % 4
		m.reset()
		assert(not m.assessment.unstable())
		m.excavate(29 * M.WIDTH + 32, 120)
		var received := 0.0
		for i in range(M.COUNT - M.WIDTH, M.COUNT):
			received += m.cell_load[i] - m.mass[i]
		assert(absf(received - m.current_mass) < 0.01)
		for i in M.COUNT - M.WIDTH:
			if m.distance[i] >= 0:
				var target := m.main_receiver[i]
				assert(target >= 0 and m.distance[target] < m.distance[i])
		m.advance()
		count += m.collapsed_count
	assert(count == 0)
	print("PASS roof, support, load conservation, 100 single-cell cuts")
	quit()
