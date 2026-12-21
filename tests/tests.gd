extends Node
## Automated checks. Run headless: godot --headless --fixed-fps 60 --path . res://tests/tests.tscn -- --test
## Add "sim" after --test to also play whole rounds with simple fake players (balance check).

const MAIN := preload("res://game/main.tscn")

var fails := 0
var checks := 0
var main: Node


## Run every test_ function, then report.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	main = MAIN.instantiate()
	add_child(main)
	await frames(5)
	for m in get_method_list():
		if (m.name as String).begins_with("test_"):
			print("-- ", (m.name as String).trim_prefix("test_").replace("_", " "))
			await call(m.name)
	if OS.get_cmdline_user_args().has("sim"):
		await simulate()
	print("RESULT: %d checks, %d failed" % [checks, fails])
	get_tree().quit(1 if fails else 0)


## Record one check.
func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		fails += 1
	print("  %s %s" % ["ok  " if ok else "FAIL", what])


## Wait this many physics ticks.
func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Fresh round with a scripted hider; the seeker is parked (stunned for ages) unless awake.
func fresh(hider_cell: Vector2i, seeker_cell: Vector2i, awake := false) -> Round:
	main.play()
	var r: Round = main.round_node
	for t in r.traps:
		t.queue_free()
	r.traps.clear()
	for b in r.bells:
		b._wait = 1e9
	r.hider.remote = true
	r.hider.intent = {"move": Vector2.ZERO, "gait": Hider.Gait.WALK}
	r.hider.place(House.center(hider_cell))
	r.seeker.global_position = House.center(seeker_cell)
	r.seeker.state = Seeker.State.SEARCH if awake else Seeker.State.STUNNED
	r.seeker._timer = 1e9
	r.seeker._wheezes = 0
	r.seeker.clap_wait = 1e9
	await frames(2)
	return r


## Press and release a pad button through the real input system.
func pad_button(b: JoyButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		e.pressed = down
		Input.parse_input_event(e)
		await frames(3)


## Hold a pad stick or trigger at a value.
func pad_axis(a: JoyAxis, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = a
	e.axis_value = v
	Input.parse_input_event(e)
	await frames(2)


## Press and release a key through the real input system.
func key(k: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await frames(3)


## Every room, bell spot and start can be walked to; no furniture blocks a door.
func test_house_is_connected() -> void:
	var h := House.new()
	var ok := true
	for c: Vector2i in House.BELL_SPOTS + House.HIDER_SPOTS:
		ok = ok and not h.nav.is_point_solid(c) and h.nav.get_id_path(House.SEEKER_SPOT, c).size() > 0
	check(ok, "bells and starts reachable")
	var lost := 0
	for y in House.H:
		for x in House.W:
			var c := Vector2i(x, y)
			if not h.nav.is_point_solid(c) and h.nav.get_id_path(House.SEEKER_SPOT, c).is_empty():
				lost += 1
	check(lost == 0, "no sealed-off floor (%d cells)" % lost)
	h.free()


## Walls make sound take the long way round.
func test_sound_goes_around_walls() -> void:
	var f := Sound.field
	var kitchen := House.center(Vector2i(13, 10))
	var hall := House.center(Vector2i(13, 14))
	check(absf(f.distance(kitchen, House.center(Vector2i(3, 10))) - 5.0) < 0.01, "same room is a straight line")
	check(f.distance(kitchen, hall) > kitchen.distance_to(hall) + 2.0, "through a wall is much further (%.1f m vs %.1f m)" % [f.distance(kitchen, hall), kitchen.distance_to(hall)])
	check(absf(f.distance(kitchen, hall) - f.distance(hall, kitchen)) < 0.3, "same distance both ways")
	var begin := Time.get_ticks_usec()
	f._compute(Vector2i(22, 15))
	print("     one sound field takes %.1f ms" % ((Time.get_ticks_usec() - begin) / 1000.0))


## Rings light up when the front arrives and go dark about 2 seconds later.
func test_ring_light_and_fade() -> void:
	await fresh(Vector2i(3, 31), Vector2i(44, 2))
	var p := House.center(Vector2i(22, 15)) + Vector3(0, 1, 0)
	check(Sound.light_at(p + Vector3(4, 0, 0)) == 0.0, "dark with no sound")
	Sound.make("", p, 12.0, Sound.BELL, "bell")
	await frames(6)
	check(Sound.light_at(p + Vector3(4, 0, 0)) == 0.0, "dark before the ring arrives")
	await frames(24)
	check(Sound.light_at(p + Vector3(4, 0, 0)) > 0.4, "lit after it passes")
	await frames(130)
	check(Sound.light_at(p + Vector3(4, 0, 0)) < 0.02, "dark again after 2 seconds")


## Gait and floor decide how big a footstep ring is.
func test_footsteps_by_gait_and_floor() -> void:
	var r := await fresh(Vector2i(3, 31), Vector2i(44, 2))
	var size := func(cell: Vector2i, gait: int) -> float:
		r.hider.place(House.center(cell))
		r.hider.gait = gait
		var low := 99.0
		for i in 12:
			r.hider.step()
			low = minf(low, Sound.events[-1].radius)
		return low
	var wood := Vector2i(3, 14)
	var creep: float = size.call(wood, Hider.Gait.CREEP)
	var walk: float = size.call(wood, Hider.Gait.WALK)
	var sprint: float = size.call(wood, Hider.Gait.SPRINT)
	check(creep < 1.5 and walk > 3.0 and walk < 6.0 and sprint > 10.0, "creep %.1f, walk %.1f, sprint %.1f m" % [creep, walk, sprint])
	check(size.call(Vector2i(30, 5), Hider.Gait.WALK) < walk, "carpet is quieter")
	check(size.call(Vector2i(34, 21), Hider.Gait.WALK) > walk, "gravel is louder")
	r.hider.place(House.center(Vector2i(21, 6)))
	r.hider.step()
	check(Sound.events[-1].fade > 3.0, "puddles glow longer")


## Sprinting really moves the body, makes steps and lights the player up.
func test_moving_makes_noise() -> void:
	var r := await fresh(Vector2i(3, 15), Vector2i(44, 2))
	r.hider.rotation.y = -PI / 2
	var from := r.hider.global_position
	r.hider.intent = {"move": Vector2(0, -1), "gait": Hider.Gait.CREEP}
	await frames(90)
	check(r.hider.lit < Seeker.SEE_LIGHT, "creeping stays hidden (lit %.2f)" % r.hider.lit)
	var crept := r.hider.global_position.distance_to(from)
	r.hider.intent = {"move": Vector2(0, -1), "gait": Hider.Gait.SPRINT}
	await frames(90)
	check(r.hider.lit > 0.5, "sprinting lights you up (lit %.2f)" % r.hider.lit)
	check(r.hider.global_position.distance_to(from) > crept * 2.5, "sprinting is much faster")


## The bot hears loud things, misses quiet or far ones, and only knows where the noise was.
func test_bot_hearing() -> void:
	var r := await fresh(Vector2i(3, 31), Vector2i(22, 15), true)
	var noise := House.center(Vector2i(30, 15))
	Sound.make("", noise, 1.1, Sound.HIDER, "hider")
	await frames(60)
	check(r.seeker.state == Seeker.State.SEARCH, "misses a creep step 4 m away")
	Sound.make("", noise, 8.0, Sound.HIDER, "hider")
	await frames(5)
	check(r.seeker.state == Seeker.State.SEARCH, "does not react before the ring gets there")
	await frames(60)
	check(r.seeker.state == Seeker.State.INVESTIGATE, "goes to look at a loud noise")
	check(r.seeker.goal.distance_to(noise) < 1.5, "heads for the noise, not the hider")
	r = await fresh(Vector2i(3, 31), Vector2i(13, 14), true)
	Sound.make("", House.center(Vector2i(13, 10)), 4.0, Sound.HIDER, "hider")
	await frames(60)
	check(r.seeker.state == Seeker.State.SEARCH, "walls muffle: 2 m away through a wall goes unheard")


## The bot sees only a lit hider, in front of it, with a clear line.
func test_bot_sight_needs_light() -> void:
	var r := await fresh(Vector2i(28, 15), Vector2i(22, 15), true)
	r.seeker.rotation.y = -PI / 2
	r.seeker._base_yaw = -PI / 2
	await frames(30)
	check(r.seeker.state == Seeker.State.SEARCH, "blind to a hider 3 m away in the dark")
	r.seeker.clap_wait = 0.0
	await frames(120)
	check(r.seeker.state == Seeker.State.CHASE, "its own clap reveals them")
	r = await fresh(Vector2i(28, 15), Vector2i(22, 15))
	r.hider.lit = 1.0
	r.seeker.rotation.y = PI / 2
	check(not r.seeker.can_see(r.hider), "cannot see behind itself")
	r = await fresh(Vector2i(9, 4), Vector2i(8, 9))
	r.hider.intent.gait = Hider.Gait.CREEP
	r.seeker.rotation.y = 0.0
	await frames(60)
	r.hider.lit = 1.0
	check(not r.seeker.can_see(r.hider), "creeping behind the kitchen island hides you even when lit")
	r.hider.intent.gait = Hider.Gait.WALK
	await frames(60)
	r.hider.lit = 1.0
	check(r.seeker.can_see(r.hider), "standing up behind it does not")


## A long chase wears the seeker out for a moment.
func test_seeker_gets_winded() -> void:
	var r := await fresh(Vector2i(3, 15), Vector2i(40, 15), true)
	r.seeker.state = Seeker.State.CHASE
	r.seeker._go(House.center(Vector2i(3, 15)))
	r.seeker._chased = Seeker.PUFF - 0.2
	await frames(40)
	check(r.seeker.state == Seeker.State.STUNNED, "stops to wheeze")
	await frames(60)
	check(Sound.events.any(func(e: Dictionary) -> bool: return e.sound == "pant" and e.who == "seeker"), "wheezing is audible")
	await frames(120)
	check(r.seeker.state == Seeker.State.SEARCH, "then goes back to looking")


## Getting tagged loses; walls stop a tag.
func test_lose_by_tag() -> void:
	var r := await fresh(Vector2i(24, 15), Vector2i(22, 15), true)
	Sound.make("", r.hider.global_position, 5.0, Sound.HIDER, "hider")
	for i in 240:
		await frames(1)
		if r.over:
			break
	check(r.over and not r.won, "seeker follows the noise and tags")
	await frames(110)
	check(main.screen == "over", "lose screen opens")
	r = await fresh(Vector2i(10, 11), Vector2i(10, 13))
	check(not r.seeker.can_tag(r.hider), "no tagging through a wall")


## Surviving the clock wins.
func test_win_by_time() -> void:
	var r := await fresh(Vector2i(3, 31), Vector2i(44, 2))
	r.time_left = 0.5
	await frames(40)
	check(r.over and r.won, "clock at zero wins")
	await frames(110)
	check(main.screen == "over" and main._over_text[0] == "YOU WIN!", "win screen opens")


## Ringing three bells wins; reach matters; each bell counts once.
func test_bells() -> void:
	var r := await fresh(Vector2i(22, 15), Vector2i(44, 2))
	check(r.bells.size() == 3, "three bells placed")
	check(not r.hider.ring_bell(), "cannot ring from across the house")
	for i in 3:
		r.hider.global_position = r.bells[i].position + Vector3(0, 0, 0.0)
		check(r.hider.ring_bell(), "ring bell %d" % (i + 1))
		check(Sound.events.any(func(e: Dictionary) -> bool: return e.sound == "bell" and e.radius > 12.0), "it is loud")
		if i == 0:
			check(not r.hider.ring_bell() and r.bells_rung == 1, "same bell does not count twice")
	check(r.over and r.won, "third bell wins")
	var apart := true
	for n in 20:
		main.play()
		var b: Array[Bell] = main.round_node.bells
		apart = apart and b.size() == 3 and b[0].position.distance_to(b[1].position) > 4.0 and b[1].position.distance_to(b[2].position) > 4.0
	check(apart, "bells always spread out (20 rounds)")


## One bottle: it flies, smashes loudly, lures the bot, and stuns on a direct hit.
func test_bottle() -> void:
	var r := await fresh(Vector2i(24, 15), Vector2i(22, 15), true)
	r.seeker.global_position = House.center(Vector2i(40, 21))
	r.hider.rotation.y = PI / 2
	check(r.hider.throw_bottle(), "throws")
	check(not r.hider.throw_bottle(), "only one bottle")
	var smash := {}
	for i in 180:
		await frames(1)
		for e in Sound.events:
			if e.sound == "smash":
				smash = e
		if smash:
			break
	check(not smash.is_empty() and smash.at.distance_to(r.hider.global_position) > 4.0, "smashes well away from you")
	r = await fresh(Vector2i(40, 15), Vector2i(22, 15), true)
	Sound.make("", House.center(Vector2i(10, 15)), 13.0, Sound.GLASS, "glass")
	await frames(80)
	check(r.seeker.goal.x < 8.0, "seeker goes to the smash, away from the hider")
	r = await fresh(Vector2i(28, 15), Vector2i(22, 15), true)
	r.hider.rotation.y = PI / 2
	r.hider.throw_bottle()
	await frames(50)
	check(r.seeker.state == Seeker.State.STUNNED, "bonk: a direct hit stuns it")


## Sitting still too long makes a noise; moving on resets it.
func test_stomach_stops_camping() -> void:
	var r := await fresh(Vector2i(3, 31), Vector2i(44, 2))
	r.hider._still = Hider.GROWL_AFTER - 0.1
	await frames(15)
	check(Sound.events.any(func(e: Dictionary) -> bool: return e.sound == "growl"), "stomach growls after %d s" % Hider.GROWL_AFTER)


## Toys go off underfoot.
func test_traps() -> void:
	var r := await fresh(Vector2i(22, 15), Vector2i(44, 2))
	var t := Trap.new()
	t.round_ref = r
	t.position = r.hider.global_position
	r.add_child(t)
	await frames(3)
	check(Sound.events.any(func(e: Dictionary) -> bool: return e.sound == "fart*"), "whoopee cushion works")


## Every screen and every action works from a pad alone.
func test_gamepad() -> void:
	main.show_title()
	await frames(3)
	await pad_button(JOY_BUTTON_DPAD_DOWN)
	check(Controls.pad and Controls.hint("ring") == "[A]", "hints switch to pad buttons")
	await pad_button(JOY_BUTTON_A)
	check(main.screen == "howto", "D-pad down + A opens How to play")
	await pad_button(JOY_BUTTON_B)
	check(main.screen == "title", "B goes back")
	await pad_button(JOY_BUTTON_DPAD_DOWN)
	await pad_button(JOY_BUTTON_DPAD_DOWN)
	await pad_button(JOY_BUTTON_A)
	check(main.screen == "settings", "opens Settings")
	var v := Settings.volume
	await pad_button(JOY_BUTTON_DPAD_LEFT)
	check(Settings.volume == v - 5.0, "D-pad changes the volume")
	await pad_button(JOY_BUTTON_DPAD_RIGHT)
	await pad_button(JOY_BUTTON_B)
	await pad_button(JOY_BUTTON_A)
	check(main.screen == "" and main.round_node.hider != null, "A on Play starts a round")
	var r: Round = main.round_node
	r.seeker.state = Seeker.State.STUNNED
	r.seeker._timer = 1e9
	r.hider.place(House.center(Vector2i(22, 15)))
	var at := r.hider.global_position
	await pad_axis(JOY_AXIS_LEFT_Y, -1.0)
	await frames(30)
	check(r.hider.global_position.distance_to(at) > 0.5, "left stick walks")
	await pad_button(JOY_BUTTON_LEFT_STICK)
	check(r.hider.gait == Hider.Gait.SPRINT, "clicking the stick sprints")
	await pad_axis(JOY_AXIS_LEFT_Y, 0.0)
	var yaw := r.hider.rotation.y
	await pad_axis(JOY_AXIS_RIGHT_X, 1.0)
	await frames(10)
	await pad_axis(JOY_AXIS_RIGHT_X, 0.0)
	check(r.hider.rotation.y < yaw - 0.1, "right stick turns right")
	await pad_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	check(r.hider.gait == Hider.Gait.CREEP, "LT creeps")
	await pad_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await pad_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	check(not r.hider.has_bottle, "RT throws")
	r.hider._taunt_wait = 0.0
	await pad_button(JOY_BUTTON_Y)
	check(Sound.events.any(func(e: Dictionary) -> bool: return e.sound == "raspberry*"), "Y is rude")
	r.hider.global_position = r.bells[0].position
	await pad_button(JOY_BUTTON_A)
	check(r.bells_rung == 1, "A rings a bell")
	await pad_button(JOY_BUTTON_START)
	check(main.screen == "pause" and get_tree().paused, "Start pauses")
	await pad_button(JOY_BUTTON_B)
	check(main.screen == "" and not get_tree().paused, "B resumes")
	r.finish(false, "tagged")
	await frames(110)
	await pad_button(JOY_BUTTON_A)
	check(main.screen == "" and main.round_node != r and not main.round_node.over, "A on the lose screen restarts")


## Keyboard works too, and hints switch back.
func test_keyboard() -> void:
	main.play()
	await frames(2)
	await key(KEY_Q)
	check(not Controls.pad and Controls.hint("ring") == "[E]", "hints switch to keys")
	check(Sound.events.any(func(e: Dictionary) -> bool: return e.sound == "raspberry*"), "Q is rude")
	await key(KEY_ESCAPE)
	check(main.screen == "pause", "Esc pauses")
	await key(KEY_ESCAPE)
	check(main.screen == "", "Esc resumes")
	await key(KEY_ESCAPE)
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	check(main.screen == "" and main.round_node.time_left == Round.LENGTH, "arrow + Enter restarts from pause")


## Play full rounds with fake players and print how they go.
func simulate() -> void:
	for style: String in ["sit still", "creep to bells", "walk to bells", "sprint to bells", "flee and creep"]:
		var wins := 0
		var total := 0.0
		var bells := 0
		for n in 12:
			main.play()
			var r: Round = main.round_node
			r.hider.remote = true
			var route := PackedVector3Array()
			var fleeing := 0.0
			var rung := false
			while not r.over:
				await frames(1)
				if style == "sit still" or r.seeker.state == Seeker.State.COUNT:
					continue
				var target: Bell = null
				for b in r.bells:
					if not b.done and (target == null or b.position.distance_to(r.hider.position) < target.position.distance_to(r.hider.position)):
						target = b
				if target and r.hider.ring_bell():
					rung = true
					route.clear()
					continue
				if style[0] == "f":
					fleeing -= 1.0 / 60.0
					if (r.seeker.state == Seeker.State.CHASE or rung) and fleeing <= 0.0:
						rung = false
						fleeing = 3.5
						var far := 0.0
						for room: String in House.ROOMS:
							var c := House.center(r.house.random_spot(room, Sound.rng))
							var gain := c.distance_to(r.seeker.position) - 0.6 * r.house.path(r.hider.position, c).size() * House.CELL
							if gain > far or far == 0.0:
								far = gain
								route = r.house.path(r.hider.position, c)
				if route.is_empty() and target:
					route = r.house.path(r.hider.position, target.position)
				var dir := Vector3.ZERO
				if not route.is_empty():
					dir = route[0] - r.hider.position
					dir.y = 0
					if dir.length() < 0.15:
						route.remove_at(0)
				dir = dir.normalized()
				var gait: int = {"c": Hider.Gait.CREEP, "w": Hider.Gait.WALK, "s": Hider.Gait.SPRINT, "f": Hider.Gait.CREEP}[style[0]]
				if r.seeker.state == Seeker.State.CHASE or fleeing > 0.0:
					gait = Hider.Gait.SPRINT
				r.hider.rotation.y = 0
				r.hider.intent = {"move": Vector2(dir.x, dir.z), "gait": gait}
			wins += int(r.won)
			total += Round.LENGTH - r.time_left
			bells += r.bells_rung
		print("SIM %-16s won %d/12, lasted %.0f s, %.1f bells on average" % [style, wins, total / 12, bells / 12.0])
