class_name Bottle
extends Node3D
## A thrown bottle: flies in an arc and smashes on the first thing it hits. A head counts.

signal smashed(at: Vector3, hit_seeker: bool)

const SMASH_RADIUS := 13.0

var round_ref: Round
var velocity := Vector3.ZERO
var _mesh := Node3D.new()


## Build the bottle.
func _ready() -> void:
	add_child(_mesh)
	Shapes.tube(_mesh, Vector3.ZERO, 0.045, 0.045, 0.17, Sound.GLASS)
	Shapes.tube(_mesh, Vector3(0, 0.13, 0), 0.04, 0.016, 0.1, Sound.GLASS)


## Fly, and check for walls, furniture and the seeker.
func _physics_process(delta: float) -> void:
	velocity.y -= 9.8 * delta
	var next := position + velocity * delta
	_mesh.rotation.x -= 14.0 * delta
	var seeker := round_ref.seeker
	if seeker and seeker.state != Seeker.State.COUNT:
		var body := seeker.global_position
		var flat := Vector2(next.x - body.x, next.z - body.z).length()
		if flat < 0.45 and next.y < 2.0:
			_smash(next, true)
			return
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(position, next, 1))
	if hit:
		_smash(hit.position + hit.normal * 0.05, false)
		return
	position = next
	if position.y < -2.0:
		queue_free()


## Break: a big green ring at the impact spot.
func _smash(at: Vector3, on_seeker: bool) -> void:
	Sound.make("smash", at, SMASH_RADIUS, Sound.GLASS, "glass")
	if on_seeker:
		round_ref.seeker.bonk()
	smashed.emit(at, on_seeker)
	queue_free()
