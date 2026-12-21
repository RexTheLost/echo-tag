class_name Round
extends Node3D
## One round: builds the house, places everyone, and decides who wins.

signal finished(won: bool, reason: String)
signal clapped(at: Vector3)
signal message(text: String)

const LENGTH := 180.0
const BELLS_NEEDED := 3

var demo := false               ## title-screen mode: no hider, no ceiling, seeker just wanders
var house := House.new()
var hider: Hider
var seeker: Seeker
var bells: Array[Bell] = []
var traps: Array[Trap] = []
var time_left := LENGTH
var over := false
var won := false
var bells_rung := 0
var claps_survived := 0


## Build the world and place everyone.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Sound.clear()
	add_child(house)
	house.build()
	house.ceiling.visible = not demo
	_environment()
	clapped.connect(_mark_clap)
	seeker = Seeker.new()
	seeker.round_ref = self
	seeker.position = House.center(House.SEEKER_SPOT)
	if demo:
		_place_bells(Vector3(-99, 0, -99))
		add_child(seeker)
		return
	hider = Hider.new()
	hider.round_ref = self
	add_child(hider)
	var spot := House.center(House.HIDER_SPOTS[Sound.rng.randi() % House.HIDER_SPOTS.size()])
	var to_middle := House.center(Vector2i(23, 15)) - spot
	hider.place(spot, atan2(-to_middle.x, -to_middle.z))
	hider.camera.make_current()
	hider.threw.connect(_throw)
	hider.message.connect(func(t: String) -> void: message.emit(t))
	_place_bells(spot)
	_place_traps(spot)
	add_child(seeker)
	seeker.tagged.connect(func() -> void: finish(false, "tagged"))


## Pure black world with a little glow on bright lines.
func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.9
	var node := WorldEnvironment.new()
	node.environment = env
	add_child(node)


## Choose three spread-out bell spots away from the hider's start.
func _place_bells(start: Vector3) -> void:
	var spots: Array[Vector2i] = House.BELL_SPOTS.duplicate()
	for i in range(spots.size() - 1, 0, -1):
		var j := Sound.rng.randi_range(0, i)
		var keep := spots[i]
		spots[i] = spots[j]
		spots[j] = keep
	var picked: Array[Vector2i] = []
	for gap: float in [9.0, 6.0, 4.0, 0.0]:
		for s in spots:
			var at := House.center(s)
			var clear := picked.size() < BELLS_NEEDED and not picked.has(s) and at.distance_to(start) > minf(gap, 5.0)
			for p in picked:
				clear = clear and House.center(p).distance_to(at) > gap
			if clear:
				picked.append(s)
	for s in picked:
		var bell := Bell.new()
		bell.position = House.center(s)
		add_child(bell)
		house.nav.set_point_solid(s)
		bell.rung.connect(_on_bell)
		bells.append(bell)


## Scatter toys on the floor, not right beside the start or a bell.
func _place_traps(start: Vector3) -> void:
	var rooms := House.ROOMS.keys()
	for i in 6:
		for attempt in 30:
			var room: String = rooms[Sound.rng.randi() % rooms.size()]
			var at := House.center(house.random_spot(room, Sound.rng))
			var clear := at.distance_to(start) > 2.5 and at.distance_to(seeker.position) > 2.0
			for b in bells:
				clear = clear and at.distance_to(b.position) > 1.5
			for t in traps:
				clear = clear and at.distance_to(t.position) > 3.0
			if clear:
				var trap := Trap.new()
				trap.round_ref = self
				trap.duck = i % 3 == 2
				trap.position = at
				trap.rotation.y = Sound.rng.randf() * TAU
				add_child(trap)
				traps.append(trap)
				break


## How far through the round we are, 0 to 1.
func progress() -> float:
	return clampf(1.0 - time_left / LENGTH, 0.0, 1.0)


## Run the clock once the seeker has finished counting.
func _physics_process(delta: float) -> void:
	if demo or over or seeker.state == Seeker.State.COUNT:
		return
	time_left = maxf(0.0, time_left - delta)
	if time_left <= 0.0:
		finish(true, "time")


## Unrung bell within reach of a position, or null.
func bell_near(at: Vector3) -> Bell:
	for b in bells:
		if not b.done and Vector2(b.position.x - at.x, b.position.z - at.z).length() < Hider.REACH:
			return b
	return null


## Count a rung bell; the third one wins.
func _on_bell(_bell: Bell) -> void:
	bells_rung += 1
	if bells_rung >= BELLS_NEEDED:
		finish(true, "bells")
	else:
		message.emit("%d of %d bells. Everyone heard that. RUN." % [bells_rung, BELLS_NEEDED])


## End the round once.
func finish(did_win: bool, reason: String) -> void:
	if over:
		return
	over = true
	won = did_win
	hider.frozen = true
	finished.emit(won, reason)


## Launch the hider's bottle.
func _throw(from: Vector3, velocity: Vector3) -> void:
	var b := Bottle.new()
	b.round_ref = self
	b.position = from
	b.velocity = velocity
	b.smashed.connect(func(_at: Vector3, hit: bool) -> void:
		message.emit("BONK. Right on the head!" if hit else "Smash! Now be somewhere else."))
	add_child(b)


## Star burst at a clap, visible through walls for a moment, so everyone knows where it came from.
func _mark_clap(at: Vector3) -> void:
	claps_survived += 1
	var star := Label3D.new()
	star.text = "CLAP!"
	star.font_size = 72
	star.outline_size = 0
	star.modulate = Sound.SEEKER
	star.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	star.no_depth_test = true
	star.fixed_size = true
	star.pixel_size = 0.0006
	star.position = at + Vector3(0, 0.6, 0)
	add_child(star)
	var t := star.create_tween()
	t.tween_property(star, "scale", Vector3.ONE * 1.5, 0.12)
	t.tween_property(star, "modulate:a", 0.0, 2.0)
	t.tween_callback(star.queue_free)
