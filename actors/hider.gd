class_name Hider
extends CharacterBody3D
## The player: first-person body that turns movement, panic and bad luck into noise.

## Short line for the HUD ("Your stomach gurgles...").
signal message(text: String)
signal threw(from: Vector3, velocity: Vector3)

enum Gait { CREEP, WALK, SPRINT }
const SPEEDS := {Gait.CREEP: 1.4, Gait.WALK: 2.8, Gait.SPRINT: 5.2}
## Base footstep ring radius on plain wood, before the floor multiplier.
const STEP_RADIUS := {Gait.CREEP: 1.1, Gait.WALK: 4.0, Gait.SPRINT: 11.0}
const STEP_STRENGTH := {Gait.CREEP: 0.35, Gait.WALK: 0.8, Gait.SPRINT: 1.0}
const STRIDE := {Gait.CREEP: 0.65, Gait.WALK: 0.85, Gait.SPRINT: 1.25}
const STAMINA := 7.0
const REACH := 1.7
const GROWL_AFTER := 25.0       ## seconds in one spot before the stomach gives you away
const STAND_EYE := 1.55
const CREEP_EYE := 0.82

var round_ref: Round
var remote := false             ## true: tests/scripts fill `intent`, the keyboard and pad are ignored
var intent := {"move": Vector2.ZERO, "gait": Gait.WALK}
var gait := Gait.WALK
var has_bottle := true
var stamina := STAMINA
var lit := 0.0                  ## how visible you are right now, 0 to 1
var frozen := false
var head := Node3D.new()
var camera := Camera3D.new()
var _shape := CollisionShape3D.new()
var _body := Node3D.new()
var _shoes: Array[Node3D] = []
var _bottle := Node3D.new()
var _walked := 0.0
var _foot := 0
var _creep_latch := false
var _sprint_latch := false
var _anchor := Vector3.ZERO
var _still := 0.0
var _warned := false
var _pants := 0
var _pant_wait := 0.0
var _bump_wait := 0.0
var _taunt_wait := 0.0
var _bob := 0.0


## Build the body, camera and collision capsule.
func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.22
	capsule.height = 1.0
	_shape.shape = capsule
	_shape.position.y = 0.53
	add_child(_shape)
	add_child(head)
	head.position.y = STAND_EYE
	head.add_child(camera)
	camera.fov = 80
	camera.near = 0.03
	add_child(_body)
	for side: float in [-1.0, 1.0]:
		var shoe := Node3D.new()
		_body.add_child(shoe)
		shoe.position = Vector3(side * 0.13, 0, 0)
		Shapes.blob(shoe, Vector3(0, 0.07, -0.08), Vector3(0.15, 0.13, 0.36), Sound.HIDER)
		Shapes.tube(shoe, Vector3(0, 0.3, 0.02), 0.06, 0.08, 0.45, Sound.HIDER)
		_shoes.append(shoe)
	Shapes.blob(_body, Vector3(0, 0.72, 0.06), Vector3(0.42, 0.5, 0.36), Sound.HIDER)
	camera.add_child(_bottle)
	_bottle.position = Vector3(0.36, -0.36, -0.62)
	_bottle.rotation = Vector3(-0.25, 0, -0.2)
	Shapes.tube(_bottle, Vector3.ZERO, 0.045, 0.045, 0.17, Sound.GLASS)
	Shapes.tube(_bottle, Vector3(0, 0.12, 0), 0.04, 0.016, 0.07, Sound.GLASS)
	Shapes.tube(_bottle, Vector3(0, 0.18, 0), 0.016, 0.018, 0.06, Sound.GLASS)
	Shapes.blob(_bottle, Vector3(0, -0.03, 0.03), Vector3(0.12, 0.1, 0.12), Sound.HIDER)
	_anchor = global_position


## Put the hider somewhere and reset the standing-still timer.
func place(at: Vector3, yaw := 0.0) -> void:
	position = at
	rotation.y = yaw
	_anchor = at
	_still = 0.0
	_warned = false


## Mouse look, and one-shot buttons.
func _unhandled_input(event: InputEvent) -> void:
	if remote or frozen:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(-event.relative * 0.0022 * Settings.mouse_speed)
	elif event.is_action_pressed("throw"):
		throw_bottle()
	elif event.is_action_pressed("ring"):
		ring_bell()
	elif event.is_action_pressed("taunt"):
		taunt()
	elif event.is_action_pressed("creep_toggle"):
		_creep_latch = not _creep_latch


## Turn the view: x = yaw, y = pitch, in radians.
func look(turn: Vector2) -> void:
	rotation.y += turn.x
	head.rotation.x = clampf(head.rotation.x + turn.y, -1.4, 1.4)


## Read held keys and sticks into `intent`.
func _read_input(delta: float) -> void:
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down", 0.15)
	look(-stick * stick.length() * Vector2(3.4, 2.4) * Settings.pad_speed * delta)
	intent.move = Input.get_vector("move_left", "move_right", "move_forward", "move_back", 0.2)
	if Input.is_action_just_pressed("sprint_toggle"):
		_sprint_latch = true
	if intent.move.length() < 0.5:
		_sprint_latch = false
	if Input.is_action_pressed("sprint") or _sprint_latch:
		intent.gait = Gait.SPRINT
		_creep_latch = false
	elif Input.is_action_pressed("creep") or _creep_latch:
		intent.gait = Gait.CREEP
	else:
		intent.gait = Gait.WALK


## Move, make footsteps, and run the body's embarrassing timers.
func _physics_process(delta: float) -> void:
	lit = maxf(Sound.light_at(global_position + Vector3(0, 0.75, 0)), Sound.light_at(head.global_position))
	if frozen:
		return
	if not remote:
		_read_input(delta)
	gait = intent.gait
	var move: Vector2 = intent.move.limit_length()
	if gait == Gait.SPRINT and (stamina <= 0.0 or _pants > 0 or move.length() < 0.1):
		gait = Gait.WALK
	if gait == Gait.SPRINT:
		stamina -= delta
		if stamina <= 0.0:
			_pants = 3
			_pant_wait = 0.2
			message.emit("Out of breath! Wheezing like a kettle.")
	elif _pants == 0:
		stamina = minf(STAMINA, stamina + delta * 0.6)
	var want := basis * Vector3(move.x, 0, move.y) * float(SPEEDS[gait])
	velocity = velocity.lerp(want, 1.0 - exp(-12.0 * delta))
	velocity.y = 0
	var speed_before := velocity.length()
	var before := global_position
	move_and_slide()
	global_position.y = 0.0
	_walk(before.distance_to(global_position))
	_bump(speed_before)
	_panting(delta)
	_stomach(delta)
	_bump_wait -= delta
	_taunt_wait -= delta
	_pose(delta)


## Count distance walked and take a step each stride.
func _walk(dist: float) -> void:
	_walked += dist
	_bob += dist / float(STRIDE[gait]) * PI
	if _walked < float(STRIDE[gait]):
		return
	_walked = 0.0
	_foot = 1 - _foot
	step()


## One footstep: ring size comes from gait times floor; shoes squeak when hurrying.
func step() -> void:
	var kind := round_ref.house.floor_at(global_position)
	var radius := minf(16.0, float(STEP_RADIUS[gait]) * float(House.LOUDNESS[kind]))
	var strength: float = STEP_STRENGTH[gait]
	if gait == Gait.CREEP and kind == House.Floor.GRAVEL:
		strength = 0.55
	var side := basis.x * (0.13 if _foot else -0.13)
	var fade := Sound.FADE * (2.0 if kind == House.Floor.PUDDLE else 1.0)
	var sound: String = "step_%s*" % House.FLOOR_NAMES[kind]
	if gait != Gait.CREEP and Sound.rng.randf() < (0.3 if gait == Gait.SPRINT else 0.12):
		sound = "squeak*"
		radius *= 1.25
	Sound.make(sound, global_position + side + Vector3(0, 0.05, 0), radius, Sound.HIDER, "hider", strength, fade)


## Running into things hurts, loudly.
func _bump(speed_before: float) -> void:
	if _bump_wait > 0.0 or speed_before < 3.6 or get_slide_collision_count() == 0:
		return
	if velocity.length() < speed_before * 0.45:
		_bump_wait = 1.5
		Sound.make("oof*", global_position + Vector3(0, 1, 0), 7.0, Sound.HIDER, "hider")
		message.emit(["Found the wall.", "That was furniture.", "Ow. Ow ow ow."][Sound.rng.randi() % 3])


## Wheeze a few times after running out of breath.
func _panting(delta: float) -> void:
	if _pants <= 0:
		return
	_pant_wait -= delta
	if _pant_wait <= 0.0:
		_pants -= 1
		_pant_wait = 0.75
		stamina = maxf(stamina, 0.5)
		Sound.make("pant", head.global_position, 3.5, Sound.HIDER, "hider", 0.8)


## Anti-camping: stay within 3 m for too long and your stomach growls.
func _stomach(delta: float) -> void:
	if global_position.distance_to(_anchor) > 3.0:
		_anchor = global_position
		_still = 0.0
		_warned = false
	_still += delta
	if _still > GROWL_AFTER - 6.0 and not _warned:
		_warned = true
		message.emit("Your stomach is about to say something. Move!")
	if _still > GROWL_AFTER:
		_still = GROWL_AFTER - 12.0
		_warned = false
		Sound.make("growl", global_position + Vector3(0, 0.8, 0), 7.0, Sound.HIDER, "hider")


## Eye height, head bob, shoe swing and held bottle.
func _pose(delta: float) -> void:
	var low := gait == Gait.CREEP
	var eye := CREEP_EYE if low else STAND_EYE
	head.position.y = lerpf(head.position.y, eye, 1.0 - exp(-10.0 * delta))
	camera.position.y = sin(_bob * 2.0) * (0.035 if gait == Gait.SPRINT else 0.015)
	for i in 2:
		_shoes[i].position.z = sin(_bob + i * PI) * 0.16 * minf(1.0, velocity.length())
	_body.scale.y = 0.6 if low else 1.0
	_bottle.visible = has_bottle


## Throw the bottle where you are looking. One per round.
func throw_bottle() -> bool:
	if not has_bottle or frozen:
		return false
	has_bottle = false
	Sound.make("hup", head.global_position, 2.5, Sound.HIDER, "hider", 0.6)
	var dir := -camera.global_basis.z
	threw.emit(camera.global_position + dir * 0.35, dir * 11.0 + Vector3(0, 2.2, 0))
	return true


## Ring the nearest unrung bell within reach.
func ring_bell() -> bool:
	var bell := round_ref.bell_near(global_position)
	if frozen or bell == null:
		return false
	bell.ring()
	return true


## Blow a raspberry on purpose: a lure, or just bad manners.
func taunt() -> void:
	if _taunt_wait > 0.0 or frozen:
		return
	_taunt_wait = 1.5
	Sound.make("raspberry*", head.global_position, 8.0, Sound.HIDER, "hider")
