class_name HexQueue
## The hexes a search has still to look at, soonest first: by turn, then by the
## most movement left, then in the order they were added. A binary heap.


var _heap: Array[Array] = []
var _added: int = 0


func is_empty() -> bool:
	return _heap.is_empty()


func push(hex: Vector2i, turn: int, left: float) -> void:
	_heap.append([turn, left, _added, hex])
	_added += 1
	var at: int = _heap.size() - 1
	while at > 0:
		@warning_ignore("integer_division")
		var above: int = (at - 1) / 2
		if not _before(_heap[at], _heap[above]):
			return
		_swap(at, above)
		at = above


## The soonest entry, as [turn, movement left, order added, hex].
func pop() -> Array:
	var first: Array = _heap[0]
	var last: Array = _heap.pop_back()
	if _heap.is_empty():
		return first
	_heap[0] = last
	var at: int = 0
	while true:
		var best: int = at
		for below: int in [2 * at + 1, 2 * at + 2]:
			if below < _heap.size() and _before(_heap[below], _heap[best]):
				best = below
		if best == at:
			break
		_swap(at, best)
		at = best
	return first


static func _before(a: Array, b: Array) -> bool:
	if a[0] != b[0]:
		return a[0] < b[0]
	if a[1] != b[1]:
		return a[1] > b[1]
	return a[2] < b[2]


func _swap(a: int, b: int) -> void:
	var held: Array = _heap[a]
	_heap[a] = _heap[b]
	_heap[b] = held
