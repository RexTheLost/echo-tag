extends Node
## Autoload "Sound": every noise goes through make(). It plays the sound, draws its ring, and tells
## listeners (the bot). Drawing and hearing use the same numbers, so what you see is what they hear.

## Sent once per noise; see make() for the fields.
signal heard(event: Dictionary)

const MAX_EVENTS := 32          ## must match echo.gdshader
const SPEED := 11.0             ## ring speed in metres per second
const FADE := 2.0               ## seconds a lit surface takes to go dark
const HIDER := Color(0.25, 0.8, 1.0)
const SEEKER := Color(1.0, 0.36, 0.12)
const BELL := Color(1.0, 0.85, 0.25)
const GLASS := Color(0.35, 1.0, 0.45)
const TOY := Color(1.0, 0.4, 0.85)

var material := ShaderMaterial.new()
var field: SoundField
var events: Array[Dictionary] = []
var now := 0.0
var rng := RandomNumberGenerator.new()
var _layers: Texture2DArray
var _free_layers: Array[int] = []
var _players: Array[AudioStreamPlayer3D] = []
var _ui: Array[AudioStreamPlayer] = []
var _streams := {}


## Load the shader, work out the house acoustics, and make the audio players.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	rng.randomize()
	material.shader = load("res://shaders/echo.gdshader")
	var house := House.new()
	field = SoundField.new(house)
	house.free()
	var images: Array[Image] = []
	for i in MAX_EVENTS:
		images.append(Image.create_empty(House.W, House.H, false, Image.FORMAT_RF))
	_layers = Texture2DArray.new()
	_layers.create_from_images(images)
	material.set_shader_parameter("fields", _layers)
	material.set_shader_parameter("cell", House.CELL)
	var muffled := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(muffled, "Muffled")
	var low := AudioEffectLowPassFilter.new()
	low.cutoff_hz = 700
	AudioServer.add_bus_effect(muffled, low)
	for i in 20:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 6.0
		p.max_db = 3.0
		p.attenuation_filter_cutoff_hz = 20500
		add_child(p)
		_players.append(p)
	for i in 4:
		var p := AudioStreamPlayer.new()
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_ui.append(p)
	clear()
	field.prewarm()


## Stop the acoustics thread when the game closes.
func _exit_tree() -> void:
	field.stop()


## Forget every ring and silence world sounds (new round).
func clear() -> void:
	events.clear()
	_free_layers.assign(range(MAX_EVENTS))
	for p in _players:
		p.stop()


## Make a noise. who: "hider", "seeker", "glass", "toy" or "bell" (idle chimes). Returns the event.
func make(sound: String, at: Vector3, radius: float, color: Color, who: String, strength := 1.0, fade := FADE) -> Dictionary:
	if events.size() >= MAX_EVENTS:
		_drop(0)
	var layer: int = _free_layers.pop_back()
	var data := field.field(House.cell_of(at))
	_layers.update_layer(Image.create_from_data(House.W, House.H, false, Image.FORMAT_RF, data.to_byte_array()), layer)
	var e := {"sound": sound, "at": at, "radius": radius, "color": color, "who": who, "strength": strength,
		"fade": fade, "start": now, "layer": layer, "field": data}
	events.append(e)
	play(sound, at, radius)
	heard.emit(e)
	return e


## Remove a ring and free its texture layer.
func _drop(i: int) -> void:
	_free_layers.append(events[i].layer)
	events.remove_at(i)


## Advance the ring clock and drop rings that have fully faded.
func _physics_process(delta: float) -> void:
	now += delta
	for i in range(events.size() - 1, -1, -1):
		var e := events[i]
		if now - e.start > e.radius / SPEED + e.fade:
			_drop(i)


## Send the current rings to the shader.
func _process(_delta: float) -> void:
	var pos := PackedVector4Array()
	var shape := PackedVector4Array()
	var color := PackedVector4Array()
	var layer := PackedInt32Array()
	for i in MAX_EVENTS:
		if i < events.size():
			var e := events[i]
			pos.append(Vector4(e.at.x, e.at.y, e.at.z, e.start))
			shape.append(Vector4(e.radius, e.fade, e.strength, SPEED))
			color.append(Vector4(e.color.r, e.color.g, e.color.b, 1))
			layer.append(e.layer)
		else:
			pos.append(Vector4.ZERO)
			shape.append(Vector4.ONE)
			color.append(Vector4.ZERO)
			layer.append(0)
	material.set_shader_parameter("event_count", events.size())
	material.set_shader_parameter("now", now + Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second)
	material.set_shader_parameter("ev_pos", pos)
	material.set_shader_parameter("ev_shape", shape)
	material.set_shader_parameter("ev_color", color)
	material.set_shader_parameter("ev_layer", layer)


## How brightly a point is lit right now, 0 to 1 (same maths as the shader).
func light_at(p: Vector3) -> float:
	var c := field.nearest_open(House.cell_of(p))
	var best := 0.0
	for e in events:
		var d: float = p.distance_to(e.at) + e.field[c.y * House.W + c.x]
		var behind: float = (now - e.start) * SPEED - d
		if d >= e.radius or behind < 0.0:
			continue
		var glow := clampf(1.0 - behind / (SPEED * e.fade), 0.0, 1.0)
		best = maxf(best, glow * sqrt(glow) * pow(1.0 - d / e.radius, 0.6) * e.strength)
	return best


## Sound file by name; names ending in * pick a random numbered take ("fart*" -> fart1, fart2...).
func stream(sound: String) -> AudioStream:
	var id := sound
	if sound.ends_with("*"):
		var base := sound.trim_suffix("*")
		var takes := 1
		while ResourceLoader.exists("res://assets/sfx/%s%d.wav" % [base, takes + 1]):
			takes += 1
		id = "%s%d" % [base, rng.randi_range(1, takes)]
	if not _streams.has(id):
		_streams[id] = load("res://assets/sfx/%s.wav" % id)
	return _streams[id]


## Play a sound in the world, duller when walls are in the way.
func play(sound: String, at: Vector3, radius: float) -> void:
	if sound == "":
		return
	var pick := _players[0]
	for p in _players:
		if not p.playing:
			pick = p
			break
		if p.get_playback_position() > pick.get_playback_position():
			pick = p
	pick.stream = stream(sound)
	pick.position = at
	pick.pitch_scale = rng.randf_range(0.93, 1.07)
	pick.volume_db = linear_to_db(clampf(radius / 12.0, 0.06, 1.2))
	pick.bus = &"Master"
	var cam := get_viewport().get_camera_3d()
	if cam and field.distance(at, cam.global_position) - at.distance_to(cam.global_position) > 1.0:
		pick.bus = &"Muffled"
	pick.play()


## Play a menu or in-your-head sound that makes no ring and nobody else hears.
func play_ui(sound: String, volume := 1.0) -> void:
	var pick := _ui[0]
	for p in _ui:
		if not p.playing:
			pick = p
			break
	pick.stream = stream(sound)
	pick.volume_db = linear_to_db(maxf(volume, 0.001))
	pick.play()
