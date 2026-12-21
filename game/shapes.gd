class_name Shapes
## Mesh helpers. Box and quad faces carry UV in metres and UV2 = face size, which the echo shader uses to draw edges.


## Upright quad facing +Z.
static func quad(size: Vector2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_face(st, Vector3.ZERO, Vector3.RIGHT, Vector3.UP, size)
	return st.commit()


## Box centred on the origin.
static func box(size: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_face(st, Vector3(0, 0, size.z / 2), Vector3.RIGHT, Vector3.UP, Vector2(size.x, size.y))
	_face(st, Vector3(0, 0, -size.z / 2), Vector3.LEFT, Vector3.UP, Vector2(size.x, size.y))
	_face(st, Vector3(size.x / 2, 0, 0), Vector3.FORWARD, Vector3.UP, Vector2(size.z, size.y))
	_face(st, Vector3(-size.x / 2, 0, 0), Vector3.BACK, Vector3.UP, Vector2(size.z, size.y))
	_face(st, Vector3(0, size.y / 2, 0), Vector3.RIGHT, Vector3.FORWARD, Vector2(size.x, size.z))
	_face(st, Vector3(0, -size.y / 2, 0), Vector3.RIGHT, Vector3.BACK, Vector2(size.x, size.z))
	return st.commit()


## Append one rectangular face; its normal is right x up.
static func _face(st: SurfaceTool, mid: Vector3, right: Vector3, up: Vector3, size: Vector2) -> void:
	var n := right.cross(up)
	for c: Vector2 in [Vector2(0, 0), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), Vector2(0, 1), Vector2(1, 1)]:
		st.set_normal(n)
		st.set_uv(c * size)
		st.set_uv2(size)
		st.add_vertex(mid + right * (c.x - 0.5) * size.x + up * (c.y - 0.5) * size.y)


## Mesh instance using the shared echo material.
static func part(mesh: Mesh, kind: int, tint := Color.WHITE) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = Sound.material
	m.set_instance_shader_parameter("kind", kind)
	m.set_instance_shader_parameter("tint", tint)
	return m


## Round body part (stretched sphere) added to a parent.
static func blob(parent: Node3D, at: Vector3, size: Vector3, tint: Color) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radial_segments = 24
	s.rings = 12
	var m := part(s, 6, tint)
	m.position = at
	m.scale = size
	parent.add_child(m)
	return m


## Upright cylinder or cone added to a parent.
static func tube(parent: Node3D, at: Vector3, bottom: float, top: float, height: float, tint: Color) -> MeshInstance3D:
	var s := CylinderMesh.new()
	s.bottom_radius = bottom
	s.top_radius = top
	s.height = height
	s.radial_segments = 20
	var m := part(s, 6, tint)
	m.position = at
	parent.add_child(m)
	return m
