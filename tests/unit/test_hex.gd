extends GutTest

const CENTERS: Array[Vector2i] = [Vector2i.ZERO, Vector2i(3, -5), Vector2i(-4, 2)]


func test_neighbors_are_six_distinct_adjacent_hexes() -> void:
	for center: Vector2i in CENTERS:
		var found: Array[Vector2i] = Hex.neighbors(center)
		assert_eq(found.size(), 6)
		_assert_unique(found)
		for hex: Vector2i in found:
			assert_eq(Hex.distance(center, hex), 1)


func test_neighbor_matches_direction_order() -> void:
	assert_eq(Hex.neighbor(Vector2i(2, 2), 0), Vector2i(3, 2), "east")
	assert_eq(Hex.neighbor(Vector2i(2, 2), 3), Vector2i(1, 2), "west")


func test_distance() -> void:
	assert_eq(Hex.distance(Vector2i.ZERO, Vector2i.ZERO), 0)
	assert_eq(Hex.distance(Vector2i.ZERO, Vector2i(3, 0)), 3)
	assert_eq(Hex.distance(Vector2i.ZERO, Vector2i(2, -5)), 5)
	assert_eq(Hex.distance(Vector2i.ZERO, Vector2i(2, 3)), 5)
	assert_eq(Hex.distance(Vector2i(-1, 4), Vector2i(2, -1)), 5)
	assert_eq(Hex.distance(Vector2i(2, -1), Vector2i(-1, 4)), 5)


func test_ring() -> void:
	for center: Vector2i in CENTERS:
		for radius: int in range(1, 5):
			var found: Array[Vector2i] = Hex.ring(center, radius)
			assert_eq(found.size(), 6 * radius)
			_assert_unique(found)
			for i: int in found.size():
				assert_eq(Hex.distance(center, found[i]), radius)
				assert_eq(Hex.distance(found[i], found[(i + 1) % found.size()]), 1)


func test_ring_edge_cases() -> void:
	assert_eq(Hex.ring(Vector2i(1, 1), 0), [Vector2i(1, 1)] as Array[Vector2i])
	assert_eq(Hex.ring(Vector2i(1, 1), -1).size(), 0)


func test_range_is_the_union_of_rings() -> void:
	for center: Vector2i in CENTERS:
		for radius: int in range(0, 5):
			var expected: Array[Vector2i] = []
			for r: int in radius + 1:
				expected.append_array(Hex.ring(center, r))
			var found: Array[Vector2i] = Hex.hexes_in_range(center, radius)
			_assert_unique(found)
			expected.sort()
			found.sort()
			assert_eq(found, expected)


func test_range_with_negative_radius_is_empty() -> void:
	assert_eq(Hex.hexes_in_range(Vector2i.ZERO, -1).size(), 0)


func test_line_to_itself() -> void:
	assert_eq(Hex.line(Vector2i(2, 2), Vector2i(2, 2)), [Vector2i(2, 2)] as Array[Vector2i])


func test_straight_line() -> void:
	var expected: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)
	]
	assert_eq(Hex.line(Vector2i.ZERO, Vector2i(3, 0)), expected)


func test_lines_are_contiguous_and_reversible() -> void:
	# Includes lines that run exactly along hex edges, such as (0, 0) to (1, 1).
	for start: Vector2i in CENTERS:
		for end: Vector2i in Hex.hexes_in_range(start, 5):
			var path: Array[Vector2i] = Hex.line(start, end)
			assert_eq(path.size(), Hex.distance(start, end) + 1)
			assert_eq(path[0], start)
			assert_eq(path[-1], end)
			for i: int in path.size() - 1:
				assert_eq(Hex.distance(path[i], path[i + 1]), 1)
			var reversed_path: Array[Vector2i] = Hex.line(end, start)
			reversed_path.reverse()
			assert_eq(reversed_path, path, "%s to %s" % [start, end])


func _assert_unique(hexes: Array[Vector2i]) -> void:
	var seen: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in hexes:
		seen[hex] = true
	assert_eq(seen.size(), hexes.size(), "hexes should be unique")
