class_name SoundField
## How far a sound has to travel round the walls. For a source cell, field() gives every cell's
## EXTRA distance over a straight line (0 = in direct view). Wall cells hold -(1 + smallest neighbour).

var w := 0
var h := 0
var open := PackedByteArray()
var corners: Array[Vector2i] = []                ## open cells at outside corners: sound bends here
var corner_dist: Array[PackedFloat32Array] = []  ## shortest path between every two corners, in cells
var seen: Array[PackedInt32Array] = []           ## per cell: corners it can see
var _cache := {}
var _lock := Mutex.new()
var _thread: Thread
var _quit := false


## Prepare corner data for a house.
func _init(house: House) -> void:
	w = House.W
	h = House.H
	open = house.open
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			if not _open(x, y):
				continue
			for d: Vector2i in [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
				if not _open(x + d.x, y + d.y) and _open(x + d.x, y) and _open(x, y + d.y):
					corners.append(Vector2i(x, y))
					break
	seen.resize(w * h)
	for i in w * h:
		var list := PackedInt32Array()
		if open[i]:
			for k in corners.size():
				if sees(Vector2i(i % w, i / w), corners[k]):
					list.append(k)
		seen[i] = list
	var n := corners.size()
	for a in n:
		var row := PackedFloat32Array()
		row.resize(n)
		row.fill(9999.0)
		for b in seen[corners[a].y * w + corners[a].x]:
			row[b] = Vector2(corners[a] - corners[b]).length()
		corner_dist.append(row)
	for k in n:
		for a in n:
			for b in n:
				var via := corner_dist[a][k] + corner_dist[k][b]
				if via < corner_dist[a][b]:
					corner_dist[a][b] = via


## Open air at a cell (no bounds check).
func _open(x: int, y: int) -> bool:
	return open[y * w + x] == 1


## Straight line between two cell centres free of walls?
func sees(a: Vector2i, b: Vector2i) -> bool:
	var d := Vector2(b - a)
	var steps := int(ceil(maxf(absf(d.x), absf(d.y)) * 2.0))
	for i in range(1, steps):
		var p := Vector2(a) + d * (float(i) / steps) + Vector2(0.5, 0.5)
		if not open[int(p.y) * w + int(p.x)]:
			return false
	return true


## Closest open cell to c (for sounds made right at a wall).
func nearest_open(c: Vector2i) -> Vector2i:
	for r in 6:
		for y in range(maxi(0, c.y - r), mini(h, c.y + r + 1)):
			for x in range(maxi(0, c.x - r), mini(w, c.x + r + 1)):
				if _open(x, y):
					return Vector2i(x, y)
	return c


## Extra path length (metres) from a source cell to every cell. Cached.
func field(source: Vector2i) -> PackedFloat32Array:
	var s := nearest_open(source)
	var key := s.y * w + s.x
	_lock.lock()
	var hit: Variant = _cache.get(key)
	_lock.unlock()
	if hit != null:
		return hit
	var out := _compute(s)
	_lock.lock()
	_cache[key] = out
	_lock.unlock()
	return out


## Work out one field.
func _compute(s: Vector2i) -> PackedFloat32Array:
	var to_corner := PackedFloat32Array()
	to_corner.resize(corners.size())
	to_corner.fill(9999.0)
	for j in seen[s.y * w + s.x]:
		var first := Vector2(corners[j] - s).length()
		var row := corner_dist[j]
		for k in corners.size():
			to_corner[k] = minf(to_corner[k], first + row[k])
	var out := PackedFloat32Array()
	out.resize(w * h)
	for i in w * h:
		var c := Vector2i(i % w, i / w)
		if not open[i] or sees(s, c):
			continue
		var best := 9999.0
		for k in seen[i]:
			best = minf(best, to_corner[k] + Vector2(corners[k] - c).length())
		out[i] = maxf(0.0, best - Vector2(c - s).length()) * House.CELL
	for y in h:
		for x in w:
			if _open(x, y):
				continue
			var low := 98.0
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n := Vector2i(x, y) + d
				if n.x >= 0 and n.y >= 0 and n.x < w and n.y < h and _open(n.x, n.y):
					low = minf(low, out[n.y * w + n.x])
			out[y * w + x] = -1.0 - low
	return out


## Distance a sound travels from a to b, around walls, in metres.
func distance(a: Vector3, b: Vector3) -> float:
	var c := nearest_open(House.cell_of(b))
	return a.distance_to(b) + field(House.cell_of(a))[c.y * w + c.x]


## Fill the cache on a background thread so footsteps never stutter.
func prewarm() -> void:
	_thread = Thread.new()
	_thread.start(_warm, Thread.PRIORITY_LOW)


## Background worker for prewarm().
func _warm() -> void:
	for i in w * h:
		if _quit:
			return
		if open[i]:
			field(Vector2i(i % w, i / w))


## Stop the background worker (call before quitting).
func stop() -> void:
	_quit = true
	if _thread:
		_thread.wait_to_finish()
		_thread = null
