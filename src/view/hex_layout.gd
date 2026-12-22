class_name HexLayout
extends RefCounted
## Converts between axial hex coordinates and 2D positions for pointy-top hexes.

## Distance from a hex's center to each of its corners, in pixels.
var size: float
## Position of the center of hex (0, 0).
var origin: Vector2


func _init(hex_size: float, hex_origin: Vector2 = Vector2.ZERO) -> void:
	assert(hex_size > 0.0, "Hex size must be positive")
	size = hex_size
	origin = hex_origin


## Position of the center of a hex.
func hex_to_pixel(hex: Vector2i) -> Vector2:
	return origin + size * Vector2(sqrt(3.0) * (hex.x + hex.y / 2.0), 1.5 * hex.y)


## How far apart a wrapping map's copies are, or 0 if it does not wrap.
func period(map: GameMap) -> float:
	return map.width * sqrt(3.0) * size if map.wraps else 0.0


## The offsets to draw a map at, so that it runs on past its edges.
func copies(map: GameMap) -> Array[float]:
	var apart: float = period(map)
	var result: Array[float] = [0.0]
	if apart > 0.0:
		result.append_array([-apart, apart])
	return result


## The hex containing a position.
func pixel_to_hex(pixel: Vector2) -> Vector2i:
	var point: Vector2 = (pixel - origin) / size
	return Hex.from_fractional(sqrt(3.0) / 3.0 * point.x - point.y / 3.0, 2.0 / 3.0 * point.y)


## The six corners of a hex, clockwise on screen from the upper right.
func corners(hex: Vector2i) -> PackedVector2Array:
	var center: Vector2 = hex_to_pixel(hex)
	var result: PackedVector2Array = PackedVector2Array()
	for i: int in 6:
		result.append(center + Vector2.from_angle(deg_to_rad(60.0 * i - 30.0)) * size)
	return result
