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
	_near("Chapel cost to max", balance.cost_to_max("village_chapel"), 3225.0, 0.5)
	_near("Chapel florins earned", balance.florins_earned("village_chapel"), 3315.0, 0.5)
	_near("Dome cost to max", balance.cost_to_max("cathedral_dome"), 86275.0, 0.5)
	_equal("Chapel bells on a first run", balance.bells_before("village_chapel", 34.595), 3)
	_equal("Sistine bells on a first run", balance.bells_before("sistine_chapel", 74.957), 5)
	for id: String in balance.location_ids():
		var share: float = balance.florins_earned(id) / balance.cost_to_max(id)
		if id == "village_chapel":
			_check("The demo chapel lets a first run max everything (%.2f)" % share, share >= 1.0)
		else:
			_near("Affordable share, %s" % id, share, 0.67, 0.02)

	# Prices and the bell.
	_equal("Varnish level 3 price", balance.tool_price("varnish", 3), 300)
	_equal("Rolling tower price", balance.scaffold_price(3), 1200)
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

	_test_surface(balance)

	print("\n%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## The chapel prototype's ceiling: layer order, pay, sealing and the bell.
func _test_surface(balance: Node) -> void:
	var surface := FrescoSurface.new(balance, "village_chapel", 4)
	_equal("Chapel ceiling has 8 sections", surface.section_count(), 8)
	var spot := Vector2(0.25, 0.125)  # middle of section 1

	_equal("Soot can't be cleaned through dust", surface.scrub(spot, 1, 1, 1.0), 0.0)
	var earned := 0.0
	for i in 600:
		earned += surface.scrub(spot, 0, 1, 1.0 / 60.0)
	_check("Scrubbing dust pays florins (got %.2f)" % earned, earned > 0.0)
	_equal("Dust is gone under the brush", surface.top_layer_at_uv(spot), 1)
	_check("Soot can be cleaned once the dust is off", surface.scrub(spot, 1, 1, 0.5) > 0.0)

	# Level 3 clears four times as fast as level 1, and pays the same per cm².
	var slow := FrescoSurface.new(balance, "village_chapel", 4)
	var fast := FrescoSurface.new(balance, "village_chapel", 4)
	var slow_pay := slow.scrub(Vector2(0.75, 0.375), 0, 1, 0.05)
	var fast_pay := fast.scrub(Vector2(0.75, 0.375), 0, 3, 0.05)
	_near("Level 3 dust tool earns 4x per second", fast_pay / slow_pay, 4.0, 0.05)

	# Clean a whole section, seal it, then ring the bell.
	var full := FrescoSurface.new(balance, "village_chapel", 4)
	_clean_section(full, 0)
	_check("A bare section is ready to seal", full.is_section_ready(0))
	_check("A dirty section isn't", not full.is_section_ready(1))
	_clean_section(full, 1)
	for layer in 2:  # strip dust and soot only from section 3
		_scrub_section(full, 2, layer)
	_equal("Sealing seals the two bare sections", full.seal_ready(), 2)
	_equal("Sealed count", full.sealed_count(), 2)
	var returned := full.bell_rings()
	_check("The bell brings soot back to unsealed cleaned areas (%d pixels)" % returned, returned > 0)
	_equal("Sealed sections stay clean after the bell", full.top_layer_at_uv(Vector2(0.25, 0.125)), -1)
	_equal("Unsealed cleaned areas get soot again", full.top_layer_at_uv(Vector2(0.25, 0.375)), 1)
	_near("Full chapel pay matches the sheet (3,315)", _max_pay(balance), 3315.0, 1.5)


func _scrub_section(surface: FrescoSurface, section: int, layer: int) -> void:
	var side := section % 2
	var bay := section / 2
	var step := 30.0 / FrescoSurface.SIZE
	var v := bay * 0.25 + step / 2.0
	while v < (bay + 1) * 0.25:
		var u := side * 0.5 + step / 2.0
		while u < (side + 1) * 0.5:
			for repeat in 2:
				surface.scrub(Vector2(u, v), layer, 5, 0.5)
			u += step
		v += step


func _clean_section(surface: FrescoSurface, section: int) -> void:
	for layer in 3:
		_scrub_section(surface, section, layer)


## What a whole chapel pays when every layer is cleared once.
func _max_pay(balance: Node) -> float:
	var surface := FrescoSurface.new(balance, "village_chapel", 1)
	var total := 0.0
	for layer in 3:
		for section in 2:
			var side := section % 2
			var step := 30.0 / FrescoSurface.SIZE
			var v := step / 2.0
			while v < 1.0:
				var u := side * 0.5 + step / 2.0
				while u < (side + 1) * 0.5:
					for repeat in 2:
						total += surface.scrub(Vector2(u, v), layer, 5, 1.0)
					u += step
				v += step
	return total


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
