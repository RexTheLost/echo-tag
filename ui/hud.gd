class_name Hud
extends Control
## In-round display: clock, bells, bottle, how lit up you are, prompts and one-line messages.

var round_ref: Round
var _clock := Label.new()
var _items := Label.new()
var _prompt := Label.new()
var _toast := Label.new()
var _keys := Label.new()
var _toast_time := 0.0
var _age := 0.0
var _beat := 0.0


## Lay out the labels.
func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_label(_clock, PRESET_CENTER_TOP, 34, HORIZONTAL_ALIGNMENT_CENTER, Vector2(-300, 22))
	_label(_items, PRESET_TOP_LEFT, 24, HORIZONTAL_ALIGNMENT_LEFT, Vector2(30, 24))
	_label(_prompt, PRESET_CENTER_BOTTOM, 28, HORIZONTAL_ALIGNMENT_CENTER, Vector2(-300, -190))
	_label(_toast, PRESET_CENTER_BOTTOM, 26, HORIZONTAL_ALIGNMENT_CENTER, Vector2(-300, -130))
	_label(_keys, PRESET_CENTER_BOTTOM, 18, HORIZONTAL_ALIGNMENT_CENTER, Vector2(-300, -50))
	_prompt.modulate = Sound.BELL
	_toast.modulate = Color(1, 0.75, 0.85)


## Place one 600 px wide label.
func _label(l: Label, preset: LayoutPreset, size_px: int, align: HorizontalAlignment, offset: Vector2) -> void:
	add_child(l)
	l.set_anchors_preset(preset)
	l.add_theme_font_size_override("font_size", size_px)
	l.horizontal_alignment = align
	l.custom_minimum_size.x = 600
	l.offset_left = offset.x
	l.offset_top = offset.y
	l.offset_right = offset.x + 600
	l.offset_bottom = offset.y + size_px * 1.5


## Show a message for a few seconds.
func toast(text: String) -> void:
	_toast.text = text
	_toast_time = 3.5


## Refresh everything, and play the heartbeat when the seeker is near.
func _process(delta: float) -> void:
	if round_ref == null or round_ref.hider == null:
		return
	_age += delta
	var counting := round_ref.seeker.state == Seeker.State.COUNT
	var left := int(ceil(round_ref.time_left))
	_clock.text = "HIDE!" if counting else "%d:%02d" % [left / 60, left % 60]
	_clock.modulate = Color(1, 0.5, 0.3) if counting or left <= 20 else Color(0.75, 0.8, 0.85)
	_items.text = "Bells  %d / %d\nBottle  %s" % [round_ref.bells_rung, Round.BELLS_NEEDED, Controls.hint("throw") if round_ref.hider.has_bottle else "gone"]
	var bell := round_ref.bell_near(round_ref.hider.global_position)
	_prompt.text = Controls.hint("ring") + "  Ring the bell" if bell and not round_ref.over else ""
	_toast_time -= delta
	_toast.modulate.a = clampf(_toast_time, 0.0, 1.0)
	_keys.text = "%s creep    %s sprint    %s rude noise    %s pause" % [Controls.hint("creep"), Controls.hint("sprint"), Controls.hint("taunt"), Controls.hint("pause")]
	_keys.modulate = Color(0.6, 0.65, 0.7, clampf(16.0 - _age, 0.0, 1.0))
	if not round_ref.over and not counting:
		_heartbeat(delta)
	queue_redraw()


## Thump faster and louder the closer the seeker is (by walking distance, walls count).
func _heartbeat(delta: float) -> void:
	var dist := Sound.field.distance(round_ref.seeker.global_position, round_ref.hider.global_position)
	var near := clampf(1.0 - dist / 9.0, 0.0, 1.0)
	_beat -= delta * lerpf(0.9, 2.3, near)
	if _beat <= 0.0 and near > 0.0:
		_beat = 1.0
		Sound.play_ui("heart", near * 0.8)


## Eye icon: opens and turns blue as rings light you up.
func _draw() -> void:
	if round_ref == null or round_ref.hider == null:
		return
	var lit := round_ref.hider.lit
	var at := Vector2(size.x - 80, 52)
	var opened := clampf(lit * 1.6, 0.0, 1.0)
	var c := Color(0.35, 0.38, 0.42).lerp(Sound.HIDER, opened)
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	for i in 17:
		var x := i / 8.0 - 1.0
		var y := (1.0 - x * x) * (3.0 + 17.0 * opened)
		top.append(at + Vector2(x * 34, -y))
		bottom.append(at + Vector2(x * 34, y))
	draw_polyline(top, c, 3.0, true)
	draw_polyline(bottom, c, 3.0, true)
	if opened > 0.15:
		draw_circle(at, 9.0 * opened, c)
	var word := "LIT UP" if lit >= Seeker.SEE_LIGHT else "hidden"
	draw_string(get_theme_default_font(), at + Vector2(-50, 44), word, HORIZONTAL_ALIGNMENT_CENTER, 100, 18, c)
