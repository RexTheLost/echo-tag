class_name Bell
extends Node3D
## A bell on a little post. Chimes softly so you can find it; ringing it is loud and only counts once.

signal rung(bell: Bell)

const CHIME_EVERY := 5.0
const RING_RADIUS := 16.0

var done := false
var _wait := 1.0
var _swing := 0.0
var _top := Node3D.new()


## Build the post and the bell.
func _ready() -> void:
	Shapes.tube(self, Vector3(0, 0.04, 0), 0.2, 0.17, 0.08, Sound.BELL)
	Shapes.tube(self, Vector3(0, 0.42, 0), 0.035, 0.035, 0.75, Sound.BELL)
	add_child(_top)
	_top.position.y = 1.05
	Shapes.tube(_top, Vector3(0, -0.12, 0), 0.17, 0.07, 0.24, Sound.BELL)
	Shapes.blob(_top, Vector3(0, 0.02, 0), Vector3(0.15, 0.1, 0.15), Sound.BELL)
	Shapes.blob(_top, Vector3(0, -0.26, 0), Vector3(0.07, 0.07, 0.07), Sound.BELL)
	_wait = Sound.rng.randf_range(0.5, CHIME_EVERY)


## Idle chime (until rung) and swing.
func _physics_process(delta: float) -> void:
	_swing = maxf(0.0, _swing - delta)
	_top.rotation.z = sin(_swing * 18.0) * _swing * 0.35
	if done:
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = CHIME_EVERY
		_swing = maxf(_swing, 0.4)
		Sound.make("chime", global_position + Vector3(0, 0.9, 0), 2.6, Sound.BELL, "bell", 0.8)


## Ring it: a huge noise that lights up whoever did it.
func ring() -> void:
	if done:
		return
	done = true
	_swing = 2.0
	Sound.make("bell", global_position + Vector3(0, 0.9, 0), RING_RADIUS, Sound.BELL, "hider")
	rung.emit(self)
