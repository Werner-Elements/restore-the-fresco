class_name BellTimer
extends Node
## The evening Mass countdown. The one rule the game always explains to the player.
##
## Day 1 lasts the location's first bell length; each later day is 10% shorter,
## never below half of the first (both set in data/balance.json).
## Every in-game menu pauses it, and the helpers with it: set `paused`.

signal day_started(day: int, length_seconds: float)
signal warning_started        ## One minute left: soft bell, the timer turns amber.
signal candles_lit            ## Ten seconds left.
signal bell_rang(day: int)    ## Zero: soot returns to unsealed sections, loose fragments are lost.

@export var location_id: String = "village_chapel"

var day: int = 0
var time_left: float = 0.0
var running: bool = false
var paused: bool = false

var _warned := false
var _candles := false
var _balance: Node  # the Balance autoload, looked up by path so this script also compiles in tests


func _ready() -> void:
	_balance = get_node("/root/Balance")


func start() -> void:
	day = 1
	running = true
	_begin_day(0.0)


func stop() -> void:
	running = false


func is_warning() -> bool:
	return running and time_left <= float(_balance.data["bell"]["warning_seconds"])


func _process(delta: float) -> void:
	if running and not paused:
		advance(delta)


## Moves the clock on. Called every frame; tests call it directly.
func advance(seconds: float) -> void:
	time_left -= seconds
	var bell: Dictionary = _balance.data["bell"]
	if not _warned and time_left <= float(bell["warning_seconds"]):
		_warned = true
		warning_started.emit()
	if not _candles and time_left <= float(bell["candles_seconds"]):
		_candles = true
		candles_lit.emit()
	if time_left <= 0.0:
		bell_rang.emit(day)
		day += 1
		_begin_day(time_left)


func _begin_day(carry_over: float) -> void:
	time_left = _balance.bell_length_minutes(location_id, day) * 60.0 + carry_over
	_warned = false
	_candles = false
	day_started.emit(day, time_left)


## The countdown as the HUD shows it, e.g. "10:30".
func display_text() -> String:
	var total := maxi(int(ceil(time_left)), 0)
	return "%d:%02d" % [total / 60, total % 60]
