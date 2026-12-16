extends GutTest

const SIZE: float = 32.0
const ORIGIN: Vector2 = Vector2(100.0, -50.0)

var _layout: HexLayout


func before_each() -> void:
	_layout = HexLayout.new(SIZE, ORIGIN)


func test_origin_hex() -> void:
	assert_eq(_layout.hex_to_pixel(Vector2i.ZERO), ORIGIN)


func test_axes_for_pointy_top_hexes() -> void:
	var east: Vector2 = _layout.hex_to_pixel(Vector2i(1, 0)) - ORIGIN
	assert_almost_eq(east, Vector2(sqrt(3.0) * SIZE, 0.0), Vector2(0.001, 0.001))
	var south_east: Vector2 = _layout.hex_to_pixel(Vector2i(0, 1)) - ORIGIN
	assert_almost_eq(south_east, Vector2(sqrt(3.0) / 2.0 * SIZE, 1.5 * SIZE), Vector2(0.001, 0.001))


func test_points_inside_a_hex_map_back_to_it() -> void:
	# Just inside each corner and edge: the places where rounding is most likely to fail.
	for hex: Vector2i in Hex.hexes_in_range(Vector2i.ZERO, 4):
		var center: Vector2 = _layout.hex_to_pixel(hex)
		assert_eq(_layout.pixel_to_hex(center), hex)
		for i: int in 6:
			var corner: Vector2 = Vector2.from_angle(deg_to_rad(60.0 * i - 30.0)) * SIZE
			var edge_middle: Vector2 = Vector2.from_angle(deg_to_rad(60.0 * i)) * SIZE * sqrt(3.0) / 2.0
			assert_eq(_layout.pixel_to_hex(center + corner * 0.98), hex)
			assert_eq(_layout.pixel_to_hex(center + edge_middle * 0.98), hex)


func test_point_past_an_edge_maps_to_the_neighbor() -> void:
	var past_east_edge: Vector2 = ORIGIN + Vector2(SIZE * sqrt(3.0) / 2.0 * 1.02, 0.0)
	assert_eq(_layout.pixel_to_hex(past_east_edge), Vector2i(1, 0))
