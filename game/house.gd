class_name House
extends Node3D
## The gray-box house: room layout on a 0.5 m grid, meshes, collisions, and the bot's walking grid.

const CELL := 0.5
const W := 46
const H := 36
const WALL_H := 2.8
const DOOR_H := 2.15

## Floor kinds; the numbers match `kind` in echo.gdshader.
enum Floor { NONE, WOOD, CARPET, TILE, GRAVEL, PUDDLE }
## Ring size multiplier for a footstep on each floor.
const LOUDNESS := {Floor.NONE: 1.0, Floor.WOOD: 1.0, Floor.CARPET: 0.5, Floor.TILE: 1.2, Floor.GRAVEL: 1.8, Floor.PUDDLE: 1.25}
const FLOOR_NAMES := {Floor.NONE: "wood", Floor.WOOD: "wood", Floor.CARPET: "carpet", Floor.TILE: "tile", Floor.GRAVEL: "gravel", Floor.PUDDLE: "puddle"}

## name -> [cell rect, floor]
const ROOMS := {
	"kitchen": [Rect2i(1, 1, 14, 11), Floor.TILE],
	"bathroom": [Rect2i(16, 1, 10, 11), Floor.TILE],
	"bedroom": [Rect2i(27, 1, 18, 11), Floor.CARPET],
	"hall": [Rect2i(1, 13, 44, 5), Floor.WOOD],
	"living room": [Rect2i(1, 19, 20, 16), Floor.WOOD],
	"laundry": [Rect2i(22, 19, 10, 9), Floor.TILE],
	"workshop": [Rect2i(22, 29, 10, 6), Floor.WOOD],
	"rock garden": [Rect2i(33, 19, 12, 16), Floor.GRAVEL],
}
const DOORS: Array[Rect2i] = [
	Rect2i(6, 12, 3, 1), Rect2i(20, 12, 3, 1), Rect2i(36, 12, 3, 1), Rect2i(15, 4, 1, 3), Rect2i(26, 6, 1, 3),
	Rect2i(4, 18, 3, 1), Rect2i(16, 18, 3, 1), Rect2i(26, 18, 3, 1), Rect2i(38, 18, 3, 1),
	Rect2i(21, 22, 1, 3), Rect2i(32, 22, 1, 3), Rect2i(26, 28, 3, 1), Rect2i(21, 30, 1, 3), Rect2i(32, 30, 1, 3),
]
## Rugs and puddles lying on top of a room's own floor.
const PATCHES := [
	[Rect2i(5, 27, 9, 6), Floor.CARPET], [Rect2i(9, 14, 10, 3), Floor.CARPET],
	[Rect2i(19, 5, 5, 4), Floor.PUDDLE], [Rect2i(24, 22, 5, 4), Floor.PUDDLE],
	[Rect2i(38, 24, 3, 4), Floor.PUDDLE], [Rect2i(31, 14, 4, 2), Floor.PUDDLE],
]
## [cell rect, height in metres]: solid boxes. 1.1 m and up hides a creeping player.
const FURNITURE := [
	[Rect2i(1, 1, 9, 1), 0.9], [Rect2i(6, 5, 4, 2), 1.15], [Rect2i(1, 3, 2, 2), 1.9],
	[Rect2i(18, 1, 5, 2), 0.7], [Rect2i(25, 1, 1, 2), 0.9], [Rect2i(24, 10, 2, 2), 1.9],
	[Rect2i(33, 1, 5, 5), 0.75], [Rect2i(42, 1, 3, 2), 2.0], [Rect2i(28, 1, 3, 1), 1.2], [Rect2i(40, 6, 1, 4), 1.7],
	[Rect2i(11, 13, 3, 1), 1.2], [Rect2i(30, 17, 3, 1), 1.2], [Rect2i(24, 13, 1, 1), 1.6],
	[Rect2i(6, 25, 6, 2), 1.15], [Rect2i(6, 34, 6, 1), 1.2], [Rect2i(15, 27, 2, 2), 1.15], [Rect2i(1, 28, 1, 4), 2.0],
	[Rect2i(14, 21, 1, 4), 2.0], [Rect2i(1, 22, 2, 3), 1.3],
	[Rect2i(22, 19, 3, 2), 1.15], [Rect2i(29, 26, 2, 2), 1.15], [Rect2i(30, 19, 2, 2), 1.9],
	[Rect2i(24, 34, 6, 1), 1.1], [Rect2i(29, 29, 2, 1), 1.3],
	[Rect2i(36, 23, 2, 4), 1.2], [Rect2i(41, 23, 2, 4), 1.2], [Rect2i(36, 29, 6, 2), 1.2],
]
const BELL_SPOTS: Array[Vector2i] = [Vector2i(13, 1), Vector2i(44, 11), Vector2i(16, 10), Vector2i(1, 34), Vector2i(44, 34), Vector2i(22, 34), Vector2i(31, 25)]
const HIDER_SPOTS: Array[Vector2i] = [Vector2i(3, 31), Vector2i(29, 9), Vector2i(34, 27), Vector2i(12, 9)]
const SEEKER_SPOT := Vector2i(22, 15)

var open := PackedByteArray()        ## 1 = air at this cell (sound passes), 0 = wall
var floors := PackedByteArray()      ## Floor kind per cell
var nav := AStarGrid2D.new()         ## where the bot can walk
var ceiling := Node3D.new()


## Fill the grids from the room lists. Safe to call without adding the house to a scene.
func _init() -> void:
	open.resize(W * H)
	floors.resize(W * H)
	for key: String in ROOMS:
		_paint(ROOMS[key][0], ROOMS[key][1])
	for d in DOORS:
		_paint(d, Floor.WOOD)
	for p: Array in PATCHES:
		_paint(p[0], p[1])
	nav.region = Rect2i(0, 0, W, H)
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.update()
	for y in H:
		for x in W:
			if not open[y * W + x]:
				nav.set_point_solid(Vector2i(x, y))
	for f: Array in FURNITURE:
		nav.fill_solid_region(f[0])
	add_child(ceiling)


## Mark a cell rect as open air with this floor.
func _paint(r: Rect2i, kind: int) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			open[y * W + x] = 1
			floors[y * W + x] = kind


## Cell under a world position, clamped to the map.
static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(clampi(int(floor(p.x / CELL)), 0, W - 1), clampi(int(floor(p.z / CELL)), 0, H - 1))


## World position of a cell's centre, on the floor.
static func center(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * CELL, 0.0, (c.y + 0.5) * CELL)


## True when the cell is inside the map and not a wall.
func is_open(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < W and c.y < H and open[c.y * W + c.x] == 1


## Floor kind under a world position.
func floor_at(p: Vector3) -> int:
	var c := cell_of(p)
	return floors[c.y * W + c.x]


## Name of the room a world position is in ("doorway" between rooms).
func room_at(p: Vector3) -> String:
	for key: String in ROOMS:
		if (ROOMS[key][0] as Rect2i).has_point(cell_of(p)):
			return key
	return "doorway"


## Closest cell the bot can stand on, searching outward from c.
func nearest_walkable(c: Vector2i) -> Vector2i:
	for r in 8:
		var best := Vector2i(-1, -1)
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				var n := c + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == r and nav.is_in_boundsv(n) and not nav.is_point_solid(n):
					if best.x < 0 or (n - c).length_squared() < (best - c).length_squared():
						best = n
		if best.x >= 0:
			return best
	return SEEKER_SPOT


## Walking route between two world positions as floor points.
func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	for c in nav.get_id_path(nearest_walkable(cell_of(from)), nearest_walkable(cell_of(to))):
		out.append(center(c))
	return out


## Random walkable cell inside a room.
func random_spot(room: String, rng: RandomNumberGenerator) -> Vector2i:
	var r: Rect2i = ROOMS[room][0]
	for i in 60:
		var c := Vector2i(rng.randi_range(r.position.x, r.end.x - 1), rng.randi_range(r.position.y, r.end.y - 1))
		if not nav.is_point_solid(c):
			return c
	return nearest_walkable(r.get_center())


## Build all meshes and collision boxes.
func build() -> void:
	for key: String in ROOMS:
		var r: Rect2i = ROOMS[key][0]
		_floor_quad(r, ROOMS[key][1], 0.0)
		_floor_quad(r, 0, WALL_H, true).reparent(ceiling)
	for p: Array in PATCHES:
		_floor_quad(p[0], p[1], 0.012)
	for d in DOORS:
		_floor_quad(d, Floor.WOOD, 0.0)
		var size := Vector3(d.size.x * CELL, WALL_H - DOOR_H, d.size.y * CELL)
		var at := Vector3(d.position.x * CELL + size.x / 2, (WALL_H + DOOR_H) / 2, d.position.y * CELL + size.z / 2)
		_mesh(Shapes.box(size), at, 0)
		_solid(size, at)
	_walls()
	for f: Array in FURNITURE:
		var r: Rect2i = f[0]
		var size := Vector3(r.size.x * CELL, f[1], r.size.y * CELL)
		var at := Vector3(r.position.x * CELL + size.x / 2, size.y / 2, r.position.y * CELL + size.z / 2)
		_mesh(Shapes.box(size), at, 0)
		_solid(size, at)
	var whole := Vector3(W * CELL, 1.0, H * CELL)
	_solid(whole, Vector3(whole.x / 2, -0.5, whole.z / 2))
	_solid(whole, Vector3(whole.x / 2, WALL_H + 0.5, whole.z / 2))


## Wall faces: one quad per straight run, so drawn edges are real corners only. Collisions per row run.
func _walls() -> void:
	for dir: Vector2i in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
		var along := Vector2i(absi(dir.y), absi(dir.x))
		var across := Vector2i(absi(dir.x), absi(dir.y))
		for row in (H if dir.y != 0 else W):
			var cols := W if dir.y != 0 else H
			var start := -1
			for i in cols + 1:
				var c := along * i + across * row
				var face := i < cols and not is_open(c) and is_open(c + dir)
				if face and start < 0:
					start = i
				elif not face and start >= 0:
					_wall_face(row, start, i, dir)
					start = -1
	for y in H:
		var start := -1
		for x in W + 1:
			var solid := x < W and not is_open(Vector2i(x, y))
			if solid and start < 0:
				start = x
			elif not solid and start >= 0:
				var size := Vector3((x - start) * CELL, WALL_H, CELL)
				_solid(size, Vector3(start * CELL + size.x / 2, WALL_H / 2, (y + 0.5) * CELL))
				start = -1


## One flat stretch of wall looking toward dir.
func _wall_face(row: int, a: int, b: int, dir: Vector2i) -> void:
	var mid := (a + b) * 0.5 * CELL
	var plane := (row + 0.5) * CELL + (dir.x + dir.y) * CELL / 2
	var at := Vector3(mid, WALL_H / 2, plane) if dir.y != 0 else Vector3(plane, WALL_H / 2, mid)
	var m := _mesh(Shapes.quad(Vector2((b - a) * CELL, WALL_H)), at, 7)
	m.rotation.y = atan2(dir.x, dir.y)


## Flat floor (or downward-facing ceiling) covering a cell rect.
func _floor_quad(r: Rect2i, kind: int, y: float, down := false) -> MeshInstance3D:
	var size := Vector2(r.size) * CELL
	var m := _mesh(Shapes.quad(size), Vector3(r.position.x * CELL + size.x / 2, y, r.position.y * CELL + size.y / 2), kind)
	m.rotation.x = PI / 2 if down else -PI / 2
	return m


## Add a mesh drawn with the echo shader.
func _mesh(mesh: Mesh, at: Vector3, kind: int) -> MeshInstance3D:
	var m := Shapes.part(mesh, kind)
	m.position = at
	add_child(m)
	return m


## Add an invisible collision box on the world layer.
func _solid(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	add_child(body)
