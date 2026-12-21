extends Node
## Takes screenshots of set-up moments into tests/out/. Run on the hidden desktop only:
## python -I D:/AI/scratch/tmp/gquiet.py D:/AI/echo-tag --audio-driver Dummy --resolution 1600x900 res://tests/capture.tscn -- --test

var main: Node


## Stage each shot in turn, then quit.
func _ready() -> void:
	main = preload("res://game/main.tscn").instantiate()
	add_child(main)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/out"))
	await wait(8.0)
	await shot("01_title")
	main.show_howto()
	await wait(0.2)
	await shot("02_howto")
	main.go_back()
	main.show_settings()
	await wait(0.2)
	await shot("03_settings")
	var r := start(Vector2i(3, 24), Vector2i(44, 2), -PI * 0.75)
	await wait(3.0)
	await shot("04_dark")
	r.hider.gait = Hider.Gait.CREEP
	r.hider.head.rotation.x = -0.7
	r.hider.step()
	await wait(0.12)
	await shot("05_creep_step")
	await wait(3.0)
	r.hider.head.rotation.x = -0.15
	r.hider.gait = Hider.Gait.WALK
	r.hider.step()
	await wait(0.35)
	await shot("06_walk_step")
	await wait(3.0)
	r.hider.gait = Hider.Gait.SPRINT
	r.hider.step()
	await wait(0.45)
	await shot("07_sprint_ring_moving")
	await wait(0.6)
	await shot("08_sprint_fading")
	r = start(Vector2i(28, 15), Vector2i(22, 15), PI / 2)
	r.seeker.rotation.y = -PI / 2
	r.seeker.state = Seeker.State.SEARCH
	r.seeker._base_yaw = -PI / 2
	r.seeker._start_clap()
	await wait(0.4)
	await shot("09_clap_windup")
	await wait(0.75)
	await shot("10_clap")
	await wait(0.6)
	await shot("11_chase")
	r = start(Vector2i(34, 21), Vector2i(2, 2), -PI * 0.8)
	r.hider.head.rotation.x = -0.35
	r.hider.gait = Hider.Gait.WALK
	r.hider.step()
	await wait(0.6)
	await shot("12_gravel")
	r = start(Vector2i(17, 7), Vector2i(44, 33), -PI / 2)
	r.hider.head.rotation.x = -0.4
	Sound.make("", House.center(Vector2i(20, 6)), 8.0, Sound.HIDER, "hider", 1.0, 4.0)
	await wait(1.2)
	await shot("13_puddle")
	r = start(Vector2i(6, 20), Vector2i(44, 2), PI)
	var bell := r.bells[0]
	r.hider.place(bell.position + (r.house.path(bell.position, House.center(Vector2i(22, 15)))[3] - bell.position))
	var to := bell.position - r.hider.position
	r.hider.rotation.y = atan2(-to.x, -to.z)
	r.hider.head.rotation.x = -0.3
	bell._wait = 0.0
	await wait(0.3)
	await shot("14_bell_chime")
	r = start(Vector2i(3, 15), Vector2i(8, 8), -PI / 2)
	Sound.make("", House.center(Vector2i(8, 8)), 14.0, Sound.SEEKER, "seeker")
	await wait(0.75)
	await shot("15_ring_through_doorway")
	r = start(Vector2i(24, 15), Vector2i(22, 15), PI / 2)
	r.finish(false, "tagged")
	await wait(2.0)
	await shot("16_lose")
	get_tree().quit()


## New round with the player and a parked seeker in set places.
func start(hider_cell: Vector2i, seeker_cell: Vector2i, yaw: float) -> Round:
	main.play()
	var r: Round = main.round_node
	r.hider.remote = true
	r.hider.place(House.center(hider_cell), yaw)
	r.seeker.global_position = House.center(seeker_cell)
	r.seeker.state = Seeker.State.STUNNED
	r.seeker._timer = 1e9
	return r


## Wait real seconds.
func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


## Save the screen, and print how bright it is on average.
func shot(title: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://tests/out/%s.png" % title)
	img.resize(64, 36, Image.INTERPOLATE_BILINEAR)
	var sum := 0.0
	for y in 36:
		for x in 64:
			sum += img.get_pixel(x, y).get_luminance()
	print("%s brightness %.4f fps %d" % [title, sum / 2304.0, Engine.get_frames_per_second()])
