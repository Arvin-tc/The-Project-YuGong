extends SceneTree

const M = preload("res://mountain.gd")
const K = M.CellKind

func _initialize() -> void:
	call_deferred("_run")


func _settle(m: M) -> int:
	for step in 600:
		var count_before := m.collapsed_count
		var moved := m.advance()
		assert(m.initial_mass + m.added_mass == m.current_mass + m.cleared_mass)
		assert(m.assessment.cells + m.excavated_count == m.initial_assessment.cells)
		if moved.is_empty() and count_before == m.collapsed_count and m.straining == 0:
			assert(m.detached_count == 0)
			return step
	assert(false, "Did not settle")
	return -1


func _run() -> void:
	var m := M.new()
	m.demo_map = true
	m.reset()
	var entry := M.index(M.ENTRY)
	assert(m.excavate(entry, 24))
	var steps := _settle(m)
	print("Demo steps=", steps, " broken=", m.collapsed_count, " mass=", m.current_mass)
	assert(m.collapsed_count == 15)
	assert(m.material.count(K.RUBBLE) == 15)
	var debris := m.material.find(K.RUBBLE)
	var weight := m.mass[debris]
	assert(m.compacted[debris] and weight in [2.0, 6.0])
	assert(m.excavate(debris, 8))
	assert(m.health[debris] == 12)
	assert(m.excavate(debris, 12))
	_settle(m)
	assert(m.cleared_mass == weight + 2)
	m.reset()
	var edge := M.index(Vector2i(0, 29))
	assert(m.place(edge + M.WIDTH, K.BEDROCK))
	assert(m.place(edge, K.ROCK))
	assert(m.excavate(edge + M.WIDTH, 120))
	m.advance()
	assert(m.material[edge + M.WIDTH] == K.RUBBLE)
	assert(m.mass[edge + M.WIDTH] == 6)
	m.advance()
	assert(m.compacted[edge + M.WIDTH])
	# At the left boundary, roll right into a lower opening, never wrap rows.
	assert(m.place(edge, K.RUBBLE))
	m.advance()
	assert(m.material[edge + M.WIDTH + 1] == K.RUBBLE)
	assert(m.material[edge + M.WIDTH - 1] == K.AIR)
	# A wall closes the diagonal exit. The pile now supports a rock above.
	assert(m.place(edge + 1, K.BEDROCK))
	assert(m.place(edge, K.RUBBLE))
	assert(m.place(edge - M.WIDTH, K.ROCK))
	m.advance()
	assert(m.compacted[edge] and m.distance[edge - M.WIDTH] >= 0)
	assert(m.cell_load[edge] >= 10.0)
	var max_steps := 0

	var unstable := PackedInt32Array()
	for n in 100:
		m.demo_map = false
		m.terrain_seed = n + 1
		m.mountain_shape = n % 4
		m.reset()
		if m.assessment.unstable():
			unstable.append(n + 1)
		else:
			m.advance()
			assert(m.collapsed_count == 0)
		for x in range(16, 48):
			m.excavate(M.index(Vector2i(x, 30)), 120)
		max_steps = maxi(max_steps, _settle(m))
	assert(unstable.is_empty())
	print("PASS 100 seeds, initially unstable=", unstable, " max steps=", max_steps)
	quit()
