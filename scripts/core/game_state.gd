extends Node
## Everything that carries over between jobs (autoload: GameState):
## who the player is, their best seals, Reputation, skills and collection.
## Each save slot is one JSON file in the user folder.

signal reputation_changed(total: int)
signal rank_changed(rank: String)
signal seals_changed(location_id: String, seals: int)
signal skills_changed

const SAVE_VERSION := 1
const SLOT_COUNT := 3
const SKILLS := ["hand", "eye", "reach", "mend"]
const RESTORERS := ["matteo", "giulia", "nico"]
const BACKGROUNDS := ["carpenter", "chemist", "muralist"]

var slot: int = 1
var restorer: String = "matteo"
var background: String = "carpenter"
var display_name: String = "Matteo"
var reputation: int = 0
var best_seals: Dictionary = {}    # location id -> best seals earned (1 to 5)
var skills: Dictionary = {"hand": 0, "eye": 0, "reach": 0, "mend": 0}
var collectibles: Dictionary = {}  # collectible id -> true
var full_game_unlocked: bool = false


func new_game(new_slot: int, new_restorer: String, new_background: String, new_name: String) -> void:
	slot = new_slot
	restorer = new_restorer
	background = new_background
	display_name = new_name
	reputation = 0
	best_seals = {}
	skills = {"hand": 0, "eye": 0, "reach": 0, "mend": 0}
	collectibles = {}


# --- Rank, seals and skill points -------------------------------------------

func rank() -> String:
	return Balance.rank_for(reputation)


func total_seals() -> int:
	var total := 0
	for seals: int in best_seals.values():
		total += seals
	return total


func skill_points_earned() -> int:
	return total_seals() * Balance.points_per_new_seal()


func skill_points_spent() -> int:
	var spent := 0
	for level: int in skills.values():
		spent += level
	return spent


func skill_points_free() -> int:
	return skill_points_earned() - skill_points_spent()


## Can the player take this job? Needs the rank, and the full game for anything past the demo.
func can_take(location_id: String) -> bool:
	var loc := Balance.location(location_id)
	if loc.is_empty():
		return false
	if not loc.get("demo", false) and not full_game_unlocked:
		return false
	return Balance.rank_index(rank()) >= Balance.rank_index(loc["rank_needed"])


## Record a finished job. Seals don't stack: only seals above the best grade pay Reputation.
func record_job(location_id: String, seals: int) -> Dictionary:
	var loc := Balance.location(location_id)
	var previous: int = best_seals.get(location_id, 0)
	var gained := maxi(seals - previous, 0)
	var earned: int = int(loc["base_reputation"]) * gained
	var old_rank := rank()
	if gained > 0:
		best_seals[location_id] = seals
		reputation += earned
		seals_changed.emit(location_id, seals)
		reputation_changed.emit(reputation)
		if rank() != old_rank:
			rank_changed.emit(rank())
	return {"new_seals": gained, "reputation_earned": earned, "rank": rank()}


func buy_skill(skill: String) -> bool:
	if skill not in SKILLS or skill_points_free() <= 0:
		return false
	if skills[skill] >= int(Balance.data["skills"]["max_level"]):
		return false
	skills[skill] += 1
	skills_changed.emit()
	return true


## Return all skill points. Only from the job board; costs a little Reputation.
func respec(reputation_cost: int) -> void:
	for skill: String in SKILLS:
		skills[skill] = 0
	reputation = maxi(reputation - reputation_cost, 0)
	skills_changed.emit()
	reputation_changed.emit(reputation)


func add_collectible(collectible_id: String) -> bool:
	if collectibles.has(collectible_id):
		return false
	collectibles[collectible_id] = true
	return true


# --- Saving ------------------------------------------------------------------

func save_path(for_slot: int) -> String:
	return "user://save_slot_%d.json" % for_slot


func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"restorer": restorer,
		"background": background,
		"display_name": display_name,
		"reputation": reputation,
		"best_seals": best_seals,
		"skills": skills,
		"collectibles": collectibles,
		"full_game_unlocked": full_game_unlocked,
	}


func from_dict(saved: Dictionary) -> void:
	restorer = saved.get("restorer", "matteo")
	background = saved.get("background", "carpenter")
	display_name = saved.get("display_name", "Matteo")
	reputation = int(saved.get("reputation", 0))
	best_seals = {}
	for key: String in saved.get("best_seals", {}):
		best_seals[key] = int(saved["best_seals"][key])
	skills = {"hand": 0, "eye": 0, "reach": 0, "mend": 0}
	for key: String in saved.get("skills", {}):
		skills[key] = int(saved["skills"][key])
	collectibles = saved.get("collectibles", {})
	full_game_unlocked = saved.get("full_game_unlocked", false)


func save_game() -> bool:
	var file := FileAccess.open(save_path(slot), FileAccess.WRITE)
	if file == null:
		push_error("GameState: could not save slot %d" % slot)
		return false
	file.store_string(JSON.stringify(to_dict(), "\t"))
	return true


func load_game(from_slot: int) -> bool:
	var path := save_path(from_slot)
	if not FileAccess.file_exists(path):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	slot = from_slot
	from_dict(parsed)
	return true
