extends SceneTree
## Checks the game's numbers against the balance sheet and the core rules.
## Run from the project folder:
##   godot --headless --script res://tests/run_tests.gd
## Exits with code 0 when everything passes.

var _failures := 0
var _checks := 0


func _initialize() -> void:
	# Wait one frame so the Balance and GameState autoloads are ready.
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var balance: Node = root.get_node_or_null("Balance")
	var state: Node = root.get_node_or_null("GameState")
	if balance == null or state == null:
		print("FAIL  The Balance or GameState autoload didn't load; check the errors above.")
		quit(1)
		return

	# Matches the balance sheet's Locations tab.
	_near("Chapel first run (min)", balance.estimate_minutes("village_chapel", 2, 0), 34.6, 0.1)
	_near("Chapel replay at max (min)", balance.estimate_minutes("village_chapel", 3, 0), 21.5, 0.1)
	_near("Sistine first run (min)", balance.estimate_minutes("sistine_chapel", 4, 12), 75.0, 0.1)
	_near("Chapel cost to max", balance.cost_to_max("village_chapel"), 3240.0, 0.5)
	_near("Chapel florins earned", balance.florins_earned("village_chapel"), 2210.0, 0.5)
	_near("Dome cost to max", balance.cost_to_max("cathedral_dome"), 171810.0, 0.5)
	_equal("Chapel bells on a first run", balance.bells_before("village_chapel", 34.595), 3)
	_equal("Sistine bells on a first run", balance.bells_before("sistine_chapel", 74.957), 5)
	for id: String in balance.location_ids():
		var share: float = balance.florins_earned(id) / balance.cost_to_max(id)
		_near("Affordable share, %s" % id, share, 0.67, 0.015)

	# Prices and the bell.
	_equal("Varnish level 3 price", balance.tool_price("varnish", 3), 720)
	_equal("Rolling tower price", balance.scaffold_price(3), 400)
	_near("Chapel day 2 bell (min)", balance.bell_length_minutes("village_chapel", 2), 9.45, 0.001)
	_near("Chapel day 20 bell hits the floor (min)", balance.bell_length_minutes("village_chapel", 20), 5.25, 0.001)

	# Ranks and the typical path: chapel, parish church, refectory, dome at 3 seals each.
	state.new_game(1, "giulia", "chemist", "Giulia")
	state.full_game_unlocked = true
	_equal("Starts Unknown", state.rank(), "Unknown")
	_check("Can take the chapel", state.can_take("village_chapel"))
	_check("Can't take the Sistine yet", not state.can_take("sistine_chapel"))
	state.record_job("village_chapel", 3)
	_equal("Journeyman after the chapel", state.rank(), "Journeyman")
	state.record_job("parish_church", 3)
	_equal("Craftsman after the parish church", state.rank(), "Craftsman")
	state.record_job("monastery_refectory", 3)
	_equal("Master after the refectory", state.rank(), "Master")
	state.record_job("cathedral_dome", 3)
	_equal("Maestro after the dome", state.rank(), "Maestro")
	_check("Can take the Sistine now", state.can_take("sistine_chapel"))
	_equal("Skill points after 12 seals", state.skill_points_earned(), 12)

	# Replays: seals don't stack, only new seals pay.
	var replay: Dictionary = state.record_job("village_chapel", 5)
	_equal("Replay 3 to 5 pays two seals", replay["reputation_earned"], 200)
	var worse: Dictionary = state.record_job("village_chapel", 2)
	_equal("A worse replay pays nothing", worse["reputation_earned"], 0)

	# Demo lock.
	state.new_game(2, "nico", "muralist", "Nico")
	state.reputation = 9999
	state.full_game_unlocked = false  # the unlock is per purchase, not per save
	_check("Demo players can't take full-game jobs", not state.can_take("parish_church"))

	# Grading.
	_equal("A perfect job earns five seals", Grading.seals(1.0, 0, 30.0, 35.0, 34.0), 5)
	_check("A slow, careless job earns few seals", Grading.seals(1.0, 30, 90.0, 35.0, 34.0) <= 2)
	_equal("A typical first run earns three seals", Grading.seals(1.0, 4, 44.0, 35.0, 34.0), 3)

	# Bell timer.
	var timer := BellTimer.new()
	root.add_child(timer)
	var rang := [0]
	timer.bell_rang.connect(func(_day: int) -> void: rang[0] += 1)
	timer.start()
	timer.advance(10.5 * 60.0 + 1.0)
	_equal("The first chapel bell rings after 10.5 minutes", rang[0], 1)
	_equal("Day 2 has begun", timer.day, 2)
	timer.paused = true
	var before: float = timer.time_left
	timer._process(5.0)
	_near("Paused timer doesn't move", timer.time_left, before, 0.0001)
	timer.queue_free()

	print("\n%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL  ", label)
	else:
		print("ok    ", label)


func _equal(label: String, actual: Variant, expected: Variant) -> void:
	_check("%s (got %s, want %s)" % [label, actual, expected], actual == expected)


func _near(label: String, actual: float, expected: float, tolerance: float) -> void:
	_check("%s (got %.3f, want %.3f)" % [label, actual, expected], absf(actual - expected) <= tolerance)
