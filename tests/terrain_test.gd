extends SceneTree

const M = preload("res://mountain.gd")
const K = M.CellKind


# Follow cheap material only. This is a geological screen, not a road solver.
func _easy_crossing(m: M) -> bool:
	var seen := PackedByteArray()
	seen.resize(M.COUNT)
	var queue := PackedInt32Array()
	var left := 0
	var right := M.WIDTH - 1
	while left < right and not m.surface_work[left]:
		left += 1
	while right > left and not m.surface_work[right]:
		right -= 1
	for y in M.HEIGHT - 1:
		var start := y * M.WIDTH + left
		if m.health[start] in range(1, M.EASY_WORK + 1):
			queue.append(start)
			seen[start] = 1
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		if i % M.WIDTH == right:
			return true
		for j in m.neighbors[i]:
			if not seen[j] and m.health[j] > 0 and m.health[j] <= M.EASY_WORK:
				seen[j] = 1
				queue.append(j)
	return false


func _initialize() -> void:
	var m := M.new()
	for preset in 2:
		if preset:
			m.gravel_level = 13
			m.dip_angle = 12
			m.fold_amplitude = 3
			m.fault_count = 2
			m.fault_throw = 3
			m.weak_thickness = 2
		var crossings := 0
		var longest := 0
		var bare := 0
		var columns := 0
		var seams := 0
		for n in 400:
			m.terrain_seed = 1 + floori(n / 4.0)
			m.mountain_shape = n % 4
			m.reset()
			assert(not m.assessment.unstable(), str([preset, n]))
			assert(m.hard_outcrops > 0, str([preset, n]))
			if _easy_crossing(m):
				crossings += 1
			longest = maxi(longest, m.longest_easy_run)
			bare += m.hard_outcrops
			columns += M.WIDTH - m.surface_work.count(0)
			seams += m.material.count(K.WEAK)
			var streak := 0
			for x in M.WIDTH:
				var weak := false
				for y in M.HEIGHT - 1:
					var i := y * M.WIDTH + x
					if m.material[i] == K.WEAK:
						weak = true
					if m.material[i] != K.AIR:
						assert(m.material[i + M.WIDTH] != K.AIR)
				streak = streak + 1 if weak else 0
				assert(streak <= 13)
			if n < 16:
				var snapshot := m.material.duplicate()
				m.reset()
				assert(snapshot == m.material)
		print("preset=", preset, " hard=", bare, "/", columns, " longest=", longest,
			" easy crossings=", crossings, " seams=", seams)
		assert(crossings == 0)
		assert((seams > 0) == (preset == 1))
	print("PASS 800 terrains")
	quit()
