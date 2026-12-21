extends Node
## Autoload "Settings": volume, look speeds and fullscreen, saved next to the exe (never on C:).

const DEFAULTS := {"volume": 60.0, "mouse_speed": 1.0, "pad_speed": 1.0, "fullscreen": true}

var volume := 60.0
var mouse_speed := 1.0
var pad_speed := 1.0
var fullscreen := true
## Tests pass --test on the command line: nothing is saved and the window is left alone.
var testing := false


## Load the saved file and apply it.
func _ready() -> void:
	testing = OS.get_cmdline_user_args().has("--test")
	var file := ConfigFile.new()
	if not testing and file.load(_path()) == OK:
		for key: String in DEFAULTS:
			set(key, file.get_value("settings", key, DEFAULTS[key]))
	apply()


## settings.cfg beside the exe, or in saves/ when run from the project.
func _path() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://saves/settings.cfg")
	return OS.get_executable_path().get_base_dir().path_join("settings.cfg")


## Push the values into the engine.
func apply() -> void:
	var level := 5.0 if testing else volume
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(level / 100.0, 0.0001)))
	AudioServer.set_bus_mute(0, level <= 0.0)
	if not testing and DisplayServer.get_name() != "headless":
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != want:
			DisplayServer.window_set_mode(want)


## Change one value, apply it and save.
func change(key: String, value: Variant) -> void:
	set(key, value)
	apply()
	if testing:
		return
	DirAccess.make_dir_recursive_absolute(_path().get_base_dir())
	var file := ConfigFile.new()
	for k: String in DEFAULTS:
		file.set_value("settings", k, get(k))
	file.save(_path())
