extends Node
## Screens and flow: title, how to play, settings, the round, pause, and win/lose.

const CAUGHT := ["TAGGED!", "FOUND YOU!", "GOT YOU!"]
const CAUGHT_LINES := [
	"Those shoes were a mistake.", "It heard you think.", "You have been honked at.",
	"Next time, blame the duck.", "Darkness: 0. Clown shoes: 1.",
]

var round_node: Round
var hud: Hud
var screen := ""                 ## "title", "howto", "settings", "pause", "over" or "" while playing
var _back_to := "title"
var _layer := CanvasLayer.new()
var _panel: Control
var _foot: Label
var _orbit: Camera3D
var _angle := 0.6
var _theme := Theme.new()
var _over_text := ["", "", Color.WHITE]


## Set up the menu look and open the title.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = true
	add_child(_layer)
	_make_theme()
	Controls.device_changed.connect(_on_device_changed)
	show_title()
	if Settings.testing and OS.get_cmdline_user_args().has("--play"):   # launch check of the built exe
		play()


## Build the shared button/label theme.
func _make_theme() -> void:
	_theme.default_font_size = 26
	var clear := StyleBoxFlat.new()
	clear.bg_color = Color(0.03, 0.04, 0.06, 0.75)
	clear.border_color = Color(0.2, 0.28, 0.34)
	clear.set_border_width_all(2)
	clear.set_corner_radius_all(6)
	clear.content_margin_left = 22
	clear.content_margin_right = 22
	clear.content_margin_top = 9
	clear.content_margin_bottom = 9
	var bright := clear.duplicate() as StyleBoxFlat
	bright.bg_color = Color(0.06, 0.16, 0.21, 0.95)
	bright.border_color = Sound.HIDER
	_theme.set_stylebox("normal", "Button", clear)
	_theme.set_stylebox("hover", "Button", bright)
	_theme.set_stylebox("focus", "Button", bright)
	_theme.set_stylebox("pressed", "Button", bright)
	_theme.set_color("font_color", "Button", Color(0.75, 0.82, 0.88))
	_theme.set_color("font_focus_color", "Button", Color.WHITE)
	_theme.set_color("font_color", "Label", Color(0.78, 0.84, 0.9))


## Remove the current menu panel.
func _close_panel() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null


## Start a new centred panel with a heading; returns the column to fill.
func _open_panel(name_: String, heading: String, color: Color, dim := 0.0) -> VBoxContainer:
	_close_panel()
	screen = name_
	_panel = Control.new()
	_panel.theme = _theme
	_layer.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if dim > 0.0:
		var shade := ColorRect.new()
		shade.color = Color(0, 0, 0, dim)
		_panel.add_child(shade)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var middle := CenterContainer.new()
	_panel.add_child(middle)
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.custom_minimum_size.x = 420
	middle.add_child(col)
	_text(col, heading, 84 if name_ in ["title", "over"] else 48, color)
	_foot = Label.new()
	_panel.add_child(_foot)
	_foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_foot.offset_top = -56
	_foot.offset_bottom = -20
	_foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_foot.add_theme_font_size_override("font_size", 20)
	_refresh_foot()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	return col


## Swap button names when the player picks up a pad or goes back to keys.
func _on_device_changed(_pad: bool) -> void:
	_refresh_foot()
	if screen == "howto":
		show_howto.call_deferred()


## Button hints along the bottom of every menu.
func _refresh_foot() -> void:
	if _foot and is_instance_valid(_foot):
		var move := "D-pad / stick: move" if Controls.pad else "Arrows or mouse: move"
		_foot.text = "%s     %s select     %s back" % [move, Controls.hint("accept"), Controls.hint("back")]


## Centred text line.
func _text(col: Control, words: String, size_px: int, color := Color(0.78, 0.84, 0.9)) -> Label:
	var l := Label.new()
	l.text = words
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	col.add_child(l)
	return l


## Menu button; the first one in a panel takes focus.
func _button(col: Control, words: String, action: Callable, focus := false) -> Button:
	var b := Button.new()
	b.text = words
	col.add_child(b)
	b.pressed.connect(func() -> void:
		Sound.play_ui("ui_ok", 0.5)
		action.call())
	b.mouse_entered.connect(func() -> void: b.grab_focus())
	if focus:
		b.grab_focus()
	b.focus_entered.connect(func() -> void: Sound.play_ui("ui_move", 0.35))
	return b


## Slider row with a live value; left/right on keys or pad changes it.
func _slider(col: Control, words: String, key: String, low: float, high: float, step: float, unit: String) -> HSlider:
	var label := _text(col, "", 22)
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = step
	s.value = Settings.get(key)
	s.custom_minimum_size = Vector2(420, 30)
	col.add_child(s)
	var show_value := func() -> void:
		label.text = "%s   %s%s" % [words, str(int(s.value)) if step >= 1.0 else "%.1f" % s.value, unit]
	show_value.call()
	s.value_changed.connect(func(v: float) -> void:
		Settings.change(key, v)
		show_value.call()
		Sound.play_ui("ui_move", 0.5))
	s.focus_entered.connect(func() -> void: label.add_theme_color_override("font_color", Sound.HIDER))
	s.focus_exited.connect(func() -> void: label.add_theme_color_override("font_color", Color(0.78, 0.84, 0.9)))
	s.mouse_entered.connect(func() -> void: s.grab_focus())
	return s


## Replace the running round (or title backdrop) with a new one.
func _new_round(demo: bool) -> void:
	get_tree().paused = false
	if round_node:
		remove_child(round_node)
		round_node.queue_free()
	if hud:
		hud.queue_free()
		hud = null
	round_node = Round.new()
	round_node.demo = demo
	add_child(round_node)


## Title screen over a doll's-house view of the seeker wandering.
func show_title() -> void:
	if round_node == null or not round_node.demo:
		_new_round(true)
		_orbit = Camera3D.new()
		_orbit.fov = 50
		round_node.add_child(_orbit)
		_orbit.make_current()
	var col := _open_panel("title", "ECHO TAG", Sound.HIDER)
	_text(col, "Hide and seek in the dark. Sound is the only light.", 24)
	_button(col, "Play", play, true)
	_button(col, "How to play", show_howto)
	_button(col, "Settings", show_settings)
	_button(col, "Quit", func() -> void: get_tree().quit())


## Rules and controls, for whichever device is in use.
func show_howto() -> void:
	if screen != "howto":
		_back_to = screen
	var col := _open_panel("howto", "How to play", Sound.HIDER, 0.82)
	for line: String in [
		"It is pitch dark. Every sound sends out a ring that shows the room for a moment, to everyone.",
		"Blue rings are yours. Orange rings are the seeker. If a ring lights you up, it can see you.",
		"Win by lasting 3 minutes, or by ringing all 3 bells. Bells are loud. Listen for their chimes.",
		"Carpet is quiet. Gravel is loud. Puddles glow longer. Mind the whoopee cushions.",
		"Do not sit in one spot: your stomach will growl.",
	]:
		_text(col, line, 22)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 26)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(grid)
	for row: Array in [["move", "Move"], ["look", "Look"], ["creep", "Creep (hold)"], ["creep_toggle", "Creep on/off"],
			["sprint", "Sprint"], ["throw", "Throw bottle"], ["ring", "Ring bell"], ["taunt", "Rude noise"]]:
		var key := _text(grid, Controls.hint(row[0]), 22, Sound.BELL)
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_text(grid, row[1], 22).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_button(col, "Back", go_back, true)


## Volume, look speed and fullscreen.
func show_settings() -> void:
	_back_to = screen
	var col := _open_panel("settings", "Settings", Sound.HIDER, 0.82)
	var first := _slider(col, "Volume", "volume", 0, 100, 5, "%")
	_slider(col, "Mouse speed", "mouse_speed", 0.2, 3.0, 0.1, "x")
	_slider(col, "Stick speed", "pad_speed", 0.2, 3.0, 0.1, "x")
	var full := _button(col, "", func() -> void: Settings.change("fullscreen", not Settings.fullscreen))
	var name_it := func() -> void: full.text = "Fullscreen: %s" % ("on" if Settings.fullscreen else "off")
	full.pressed.connect(name_it)
	name_it.call()
	_button(col, "Back", go_back)
	first.grab_focus()


## Start a fresh round.
func play() -> void:
	_close_panel()
	screen = ""
	_new_round(false)
	hud = Hud.new()
	hud.round_ref = round_node
	hud.theme = _theme
	hud.process_mode = Node.PROCESS_MODE_PAUSABLE
	_layer.add_child(hud)
	round_node.message.connect(hud.toast)
	round_node.finished.connect(_on_finished)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Freeze the round and show the pause menu.
func show_pause() -> void:
	get_tree().paused = true
	var col := _open_panel("pause", "Paused", Sound.HIDER, 0.7)
	_button(col, "Resume", resume, true)
	_button(col, "Restart", play)
	_button(col, "How to play", show_howto)
	_button(col, "Settings", show_settings)
	_button(col, "Quit to title", show_title)


## Back into the round.
func resume() -> void:
	_close_panel()
	screen = ""
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Let the last rings play out, then show the result.
func _on_finished(won: bool, reason: String) -> void:
	var lasted := int(Round.LENGTH - round_node.time_left)
	var stats := "Lasted %d:%02d     Bells %d / %d     Claps survived %d" % [lasted / 60, lasted % 60, round_node.bells_rung, Round.BELLS_NEEDED, round_node.claps_survived]
	var ended := round_node
	if won:
		_over_text = ["YOU WIN!", "All three bells! It is furious." if reason == "bells" else "Three minutes in the dark. Breathe out.", Sound.BELL, stats]
		Sound.play_ui("win", 0.8)
		Sound.make("", ended.hider.global_position + Vector3(0, 1, 0), 20.0, Sound.BELL, "bell", 1.0, 4.0)
	else:
		_over_text = [CAUGHT[Sound.rng.randi() % CAUGHT.size()], CAUGHT_LINES[Sound.rng.randi() % CAUGHT_LINES.size()], Sound.SEEKER, stats]
		Sound.play_ui("lose", 0.8)
		var to := ended.seeker.global_position - ended.hider.global_position
		ended.hider.rotation.y = atan2(-to.x, -to.z)
		ended.hider.head.rotation.x = 0.0
		ended.seeker.rotation.y = ended.hider.rotation.y + PI
		Sound.make("", ended.hider.global_position + Vector3(0, 1.2, 0), 20.0, Sound.SEEKER, "bell", 1.0, 4.0)
	await get_tree().create_timer(1.6, false).timeout
	if round_node == ended:
		show_over()


## Win or lose screen.
func show_over() -> void:
	if hud:
		hud.visible = false
	var col := _open_panel("over", _over_text[0], _over_text[2], 0.45)
	_text(col, _over_text[1], 28)
	_text(col, _over_text[3], 22)
	_button(col, "Play again", play, true)
	_button(col, "Settings", show_settings)
	_button(col, "Title", show_title)


## Leave the current menu the way the player came in.
func go_back() -> void:
	match screen:
		"howto", "settings":
			match _back_to:
				"pause": show_pause()
				"over": show_over()
				_: show_title()
		"pause":
			resume()
		"over":
			show_title()


## Pause key, and B/Esc to go back in menus.
func _unhandled_input(event: InputEvent) -> void:
	if screen == "":
		if event.is_action_pressed("pause") and not round_node.over:
			get_viewport().set_input_as_handled()
			show_pause()
	elif event.is_action_pressed("ui_cancel") or (event.is_action_pressed("pause") and screen == "pause"):
		get_viewport().set_input_as_handled()
		go_back()


## Pause by itself when the player alt-tabs away.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and screen == "" and not Settings.testing and round_node and not round_node.over:
		show_pause()


## Slowly circle the title-screen house.
func _process(delta: float) -> void:
	if round_node and round_node.demo and _orbit:
		_angle += delta * 0.06
		var mid := Vector3(House.W, 0, House.H) * House.CELL / 2
		_orbit.position = mid + Vector3(cos(_angle) * 15.0, 15.0, sin(_angle) * 15.0)
		_orbit.look_at(mid + Vector3(0, -1, 0))
