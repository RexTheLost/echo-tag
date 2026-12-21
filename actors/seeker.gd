class_name Seeker
extends Node3D
## The bot that hunts you. It never reads the hider's position directly: it only knows what it hears
## (hear) and what rings light up in front of it (can_see). Moves along the house's walking grid.

signal tagged

enum State { COUNT, PATROL, INVESTIGATE, SEARCH, CHASE, STUNNED }
const WALK := 1.8
const TIPTOE := 1.3
const RUN := 3.8
const EAR := 1.0                ## hears this far compared with how far the ring reaches
const VIEW_COS := 0.45          ## half angle of about 63 degrees
const SEE_LIGHT := 0.25         ## how lit the hider must be to be noticed
const PUFF := 6.5              ## seconds of chasing before it has to stop and wheeze
const DOUBLE_TAKE := 0.8       ## "huh?" pause before it goes to look
const NOTICE := 0.35            ## seconds of looking at a lit hider before it clicks
const TAG_RANGE := 0.85
const COUNT_FROM := 5

var round_ref: Round
var state := State.COUNT
var goal := Vector3.ZERO        ## where it believes it should go (never the true position unless seen)
var route := PackedVector3Array()
var clap_wait := 11.0
var sees_hider := false
var last_seen := -100.0         ## Sound.now of the last sighting
var pending: Array[Dictionary] = []   ## noises on their way to its ears: {at, when, radius, dist}
var visited := {}               ## room -> Sound.now of the last visit
var _noticed := 0.0
var _chased := 0.0
var _pause := 0.0
var _wheezes := 0
var _timer := 1.0
var _count := COUNT_FROM
var _windup := 0.0
var _base_yaw := 0.0
var _walked := 0.0
var _foot := 0
var _sneaky := false
var _bob := 0.0
var _body := Node3D.new()
var _shoes: Array[Node3D] = []
var _hands: Array[Node3D] = []


## Build the round, big-shoed body and start listening.
func _ready() -> void:
	add_child(_body)
	var c := Sound.SEEKER
	Shapes.blob(_body, Vector3(0, 0.95, 0), Vector3(0.78, 0.95, 0.7), c)
	Shapes.blob(_body, Vector3(0, 1.62, 0), Vector3(0.5, 0.52, 0.48), c)
	Shapes.blob(_body, Vector3(0, 1.6, -0.27), Vector3(0.15, 0.15, 0.15), Color(1, 0.1, 0.1))
	for side: float in [-1.0, 1.0]:
		Shapes.blob(_body, Vector3(side * 0.11, 1.7, -0.2), Vector3(0.14, 0.17, 0.1), Color.WHITE)
		Shapes.blob(_body, Vector3(side * 0.095, 1.69, -0.245), Vector3(0.05, 0.06, 0.03), Color.BLACK)
		Shapes.tube(_body, Vector3(side * 0.13, 1.95, 0), 0.05, 0.02, 0.2, c)
		var hand := Node3D.new()
		_body.add_child(hand)
		Shapes.blob(hand, Vector3.ZERO, Vector3(0.26, 0.28, 0.16), Color(1, 0.75, 0.5))
		_hands.append(hand)
		var shoe := Node3D.new()
		add_child(shoe)
		shoe.position.x = side * 0.2
		Shapes.blob(shoe, Vector3(0, 0.09, -0.14), Vector3(0.24, 0.2, 0.56), Color(1, 0.2, 0.15))
		Shapes.tube(shoe, Vector3(0, 0.32, 0.02), 0.07, 0.09, 0.4, c)
		_shoes.append(shoe)
	Sound.heard.connect(hear)


## Stop listening as soon as the round is taken down.
func _exit_tree() -> void:
	Sound.heard.disconnect(hear)


## Where its eyes are.
func eyes() -> Vector3:
	return global_position + Vector3(0, 1.68, 0)


## Every noise in the game arrives here; keep the ones loud enough to reach its ears.
func hear(event: Dictionary) -> void:
	if event.who == "seeker" or event.who == "bell" or state == State.COUNT or state == State.STUNNED:
		return
	var dist := Sound.field.distance(event.at, global_position)
	if dist > event.radius * EAR:
		return
	pending.append({"at": event.at, "radius": event.radius, "dist": dist, "when": Sound.now + dist / Sound.SPEED + 0.25})


## React to a noise that has reached its ears: guess where it came from and go look.
func _react(noise: Dictionary) -> void:
	if state == State.STUNNED or (state == State.CHASE and Sound.now - last_seen < 0.5):
		return
	var blur: float = noise.dist * 0.12
	var guess: Vector3 = noise.at + Vector3(Sound.rng.randf_range(-blur, blur), 0, Sound.rng.randf_range(-blur, blur))
	var fresh := state != State.INVESTIGATE and state != State.CHASE
	if fresh:
		_voice("huh*", 4.5)
		_pause = DOUBLE_TAKE
		_sneaky = noise.dist > 4.0 and Sound.rng.randf() < 0.3
	if state != State.CHASE:
		state = State.INVESTIGATE
	_windup = 0.0
	_go(guess)


## Is the hider lit by a ring, in front of it, with nothing in the way?
func can_see(hider: Hider) -> bool:
	if hider.lit < SEE_LIGHT:
		return false
	var to := hider.global_position - global_position
	to.y = 0
	if to.length() > 0.6 and to.normalized().dot(-global_basis.z) < VIEW_COS:
		return false
	var space := get_world_3d().direct_space_state
	for target: Vector3 in [hider.head.global_position, hider.global_position + Vector3(0, 0.6, 0)]:
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(eyes(), target, 1)).is_empty():
			return true
	return false


## Close enough to tag, with no wall or furniture between?
func can_tag(hider: Hider) -> bool:
	var to := hider.global_position - global_position
	if Vector2(to.x, to.z).length() > TAG_RANGE:
		return false
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.4, 0), hider.global_position + Vector3(0, 0.4, 0), 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Think, move, and animate.
func _physics_process(delta: float) -> void:
	if round_ref.over:
		_bob += delta * 9.0
		_animate(delta)
		return
	clap_wait -= delta
	for i in range(pending.size() - 1, -1, -1):
		if Sound.now >= pending[i].when:
			var noise := pending[i]
			pending.remove_at(i)
			_react(noise)
	var hider := round_ref.hider
	sees_hider = hider != null and state != State.COUNT and state != State.STUNNED and can_see(hider)
	_noticed = _noticed + delta if sees_hider else maxf(0.0, _noticed - delta)
	if sees_hider and (state == State.CHASE or _noticed >= NOTICE):
		_noticed = NOTICE
		_spot(hider)
	if hider and state != State.COUNT and state != State.STUNNED and can_tag(hider):
		state = State.CHASE
		_voice("aha*", 12.0)
		tagged.emit()
		return
	if _windup > 0.0:
		_windup -= delta
		if _windup <= 0.0:
			_clap()
	else:
		_think(delta)
	_animate(delta)


## The hider is visible: shout and chase where it was seen.
func _spot(hider: Hider) -> void:
	if state != State.CHASE:
		_voice("aha*", 8.0)
	state = State.CHASE
	last_seen = Sound.now
	_windup = 0.0
	_go(hider.global_position)


## Behaviour for the current state.
func _think(delta: float) -> void:
	_timer -= delta
	_chased = _chased + delta if state == State.CHASE else maxf(0.0, _chased - delta)
	match state:
		State.COUNT:
			if _timer <= 0.0:
				_timer = 1.0
				if _count > 0:
					_voice("count%d" % _count, 6.0)
					_count -= 1
				else:
					_voice("heh", 8.0)
					state = State.PATROL
					_pick_room()
		State.STUNNED:
			if _wheezes > 0 and _timer < _wheezes * 0.8:
				_wheezes -= 1
				Sound.make("pant", eyes(), 5.0, Sound.SEEKER, "seeker", 0.8)
			if _timer <= 0.0:
				_look_around(1.5)
		State.SEARCH:
			rotation.y = lerp_angle(rotation.y, _base_yaw + sin(_timer * 1.9) * 1.7, 1.0 - exp(-6.0 * delta))
			if clap_wait <= 0.0:
				_start_clap()
			elif _timer <= 0.0:
				state = State.PATROL
				_pick_room()
		State.PATROL:
			if clap_wait <= -4.0:
				_start_clap()
			elif _follow(WALK, delta):
				_look_around(3.2)
		State.INVESTIGATE:
			_pause -= delta
			if _pause > 0.0:
				var to := goal - global_position
				rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-5.0 * delta))
			elif _follow(TIPTOE if _sneaky else WALK * 1.4, delta):
				clap_wait = minf(clap_wait, 1.2)
				_look_around(3.2)
		State.CHASE:
			if _chased > PUFF:
				_wheeze()
			elif _follow(RUN, delta) and not sees_hider:
				clap_wait = minf(clap_wait, 0.4)
				_look_around(3.5)
	visited[round_ref.house.room_at(global_position)] = Sound.now


## Stop and sweep its head for a while.
func _look_around(seconds: float) -> void:
	state = State.SEARCH
	_timer = seconds
	_base_yaw = rotation.y


## Wander to the room it has not checked for longest (with some luck mixed in).
func _pick_room() -> void:
	var best := ""
	var high := -INF
	for room: String in House.ROOMS:
		var mid := House.center((House.ROOMS[room][0] as Rect2i).get_center())
		var score: float = minf(Sound.now - float(visited.get(room, -60.0)), 60.0) + Sound.rng.randf() * 25.0 - mid.distance_to(global_position)
		if score > high:
			high = score
			best = room
	_sneaky = false
	_go(House.center(round_ref.house.random_spot(best, Sound.rng)))


## Set a destination and plan the route.
func _go(to: Vector3) -> void:
	goal = to
	route = round_ref.house.path(global_position, to)
	if route.size() > 1:
		route.remove_at(0)


## Walk along the route; true when it has arrived.
func _follow(speed: float, delta: float) -> bool:
	if route.is_empty():
		return true
	var to := route[0] - global_position
	to.y = 0
	var dist := to.length()
	if dist < speed * delta + 0.02:
		route.remove_at(0)
		return route.is_empty()
	var dir := to / dist
	global_position += dir * speed * delta
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-9.0 * delta))
	var stride := 1.25 if speed >= RUN else (0.6 if speed == TIPTOE else 0.85)
	_walked += speed * delta
	_bob += speed * delta / stride * PI
	if _walked >= stride:
		_walked = 0.0
		_foot = 1 - _foot
		_step(speed)
	return false


## Squeaky clown footstep; its ring shows you where it is.
func _step(speed: float) -> void:
	var kind := round_ref.house.floor_at(global_position)
	var loud: float = House.LOUDNESS[kind]
	var at := global_position + global_basis.x * (0.2 if _foot else -0.2) + Vector3(0, 0.05, 0)
	var fade := Sound.FADE * (2.0 if kind == House.Floor.PUDDLE else 1.0)
	if speed == TIPTOE:
		Sound.make("tiptoe*", at, 1.8 * loud, Sound.SEEKER, "seeker", 0.6, fade)
	elif speed >= RUN:
		Sound.make("clown*", at, minf(14.0, 9.0 * loud), Sound.SEEKER, "seeker", 0.9, fade)
	else:
		Sound.make("clown*" if _foot else "step_%s*" % House.FLOOR_NAMES[kind], at, 5.0 * loud, Sound.SEEKER, "seeker", 0.8, fade)


## Rub hands together: the warning before a clap.
func _start_clap() -> void:
	_windup = 0.8
	Sound.make("rub", eyes(), 3.0, Sound.SEEKER, "seeker", 0.6)


## The big clap: lights most of the house and marks the spot it came from.
func _clap() -> void:
	clap_wait = Sound.rng.randf_range(0.8, 1.2) * lerpf(16.0, 9.0, round_ref.progress())
	Sound.make("clap", global_position + Vector3(0, 1.3, 0), 20.0, Sound.SEEKER, "seeker")
	round_ref.clapped.emit(global_position + Vector3(0, 1.3, 0))
	_timer = maxf(_timer, 1.6)


## Say something; talking makes a ring too.
func _voice(sound: String, radius: float) -> void:
	Sound.make(sound, eyes(), radius, Sound.SEEKER, "seeker", 0.8)


## Out of breath after a long chase: the hider's chance to vanish.
func _wheeze() -> void:
	_chased = 0.0
	state = State.STUNNED
	_timer = 2.8
	_wheezes = 3
	route.clear()
	pending.clear()


## A bottle to the head: seeing stars for a while.
func bonk() -> void:
	state = State.STUNNED
	pending.clear()
	route.clear()
	_windup = 0.0
	_timer = 3.5
	_wheezes = 0
	Sound.make("bonk", eyes(), 9.0, Sound.SEEKER, "seeker")


## Waddle, hand and shoe motion.
func _animate(delta: float) -> void:
	var swing := sin(_bob)
	_body.rotation.z = swing * 0.09
	_body.position.y = absf(swing) * 0.05
	if state == State.STUNNED:
		_body.rotation.z = sin(_timer * 7.0) * 0.3
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_shoes[i].position.z = sin(_bob + i * PI) * 0.22
		var rest := Vector3(side * 0.5, 0.95, -0.1 + sin(_bob + (1 - i) * PI) * 0.2)
		if _windup > 0.0:
			rest = Vector3(side * (0.14 + absf(sin(_windup * 14.0)) * 0.05), 1.3, -0.5)
		elif state == State.CHASE:
			rest = Vector3(side * 0.3, 1.35 + swing * 0.08 * side, -0.6)
		_hands[i].position = _hands[i].position.lerp(rest, 1.0 - exp(-14.0 * delta))
