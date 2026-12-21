extends Control
## Placeholder start screen: proves the project runs, the data loads and the bell timer ticks.
## Replace with the real title screen once the art exists.
##
## Space pauses and resumes the timer, the way every in-game menu will.

var _timer: BellTimer
var _clock: Label
var _status: Label


func _ready() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(box)

	var title := Label.new()
	title.text = "Restore the Fresco"
	title.add_theme_font_size_override("font_size", 64)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var chapel := Balance.location("village_chapel")
	var subtitle := Label.new()
	subtitle.text = "Prototype · %s · first bell in %s minutes" % [chapel["name"], chapel["first_bell_minutes"]]
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(subtitle)

	_clock = Label.new()
	_clock.add_theme_font_size_override("font_size", 48)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_clock)

	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_status)

	var start := Button.new()
	start.text = "Start the chapel prototype"
	start.custom_minimum_size = Vector2(360, 64)
	start.add_theme_font_size_override("font_size", 24)
	start.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/prototype/chapel_prototype.tscn"))
	box.add_child(start)

	_timer = BellTimer.new()
	_timer.location_id = "village_chapel"
	add_child(_timer)
	_timer.warning_started.connect(func() -> void: _status.text = "The bell is about to ring")
	_timer.candles_lit.connect(func() -> void: _status.text = "The candles are lit")
	_timer.bell_rang.connect(func(day: int) -> void: _status.text = "Day %d: the bell rang" % day)
	_timer.start()


func _process(_delta: float) -> void:
	_clock.text = _timer.display_text()
	_clock.modulate = Color(1.0, 0.75, 0.3) if _timer.is_warning() else Color.WHITE


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		_timer.paused = not _timer.paused
		_status.text = "Paused" if _timer.paused else ""
