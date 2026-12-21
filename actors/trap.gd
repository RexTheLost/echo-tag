class_name Trap
extends Node3D
## A whoopee cushion or rubber duck left on the floor. Anyone who steps on it announces themselves.

const RANGE := 0.36
const REFILL := 12.0

var round_ref: Round
var duck := false
var _wait := 0.0
var _mesh := Node3D.new()


## Build the toy.
func _ready() -> void:
	add_child(_mesh)
	if duck:
		Shapes.blob(_mesh, Vector3(0, 0.08, 0), Vector3(0.2, 0.15, 0.26), Sound.BELL)
		Shapes.blob(_mesh, Vector3(0, 0.2, -0.08), Vector3(0.14, 0.14, 0.14), Sound.BELL)
		Shapes.blob(_mesh, Vector3(0, 0.19, -0.17), Vector3(0.08, 0.03, 0.08), Sound.SEEKER)
	else:
		Shapes.blob(_mesh, Vector3(0, 0.05, 0), Vector3(0.4, 0.1, 0.4), Sound.TOY)
		Shapes.blob(_mesh, Vector3(0, 0.04, 0.24), Vector3(0.12, 0.04, 0.14), Sound.TOY)


## Go off when a foot lands on it, then slowly refill.
func _physics_process(delta: float) -> void:
	_wait = maxf(0.0, _wait - delta)
	_mesh.scale.y = lerpf(1.0, 0.25, _wait / REFILL)
	if _wait > 0.0:
		return
	for who: Node3D in [round_ref.hider, round_ref.seeker]:
		if who and Vector2(who.position.x - position.x, who.position.z - position.z).length() < RANGE:
			_wait = REFILL
			var by := "seeker" if who == round_ref.seeker else "toy"
			Sound.make("duck" if duck else "fart*", position + Vector3(0, 0.1, 0), 7.5, Sound.TOY, by)
			if who == round_ref.hider:
				round_ref.hider.message.emit("Rubber duck. Of course." if duck else "Whoopee cushion. Classic.")
			return
