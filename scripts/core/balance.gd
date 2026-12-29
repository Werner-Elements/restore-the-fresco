extends Node
## All tuning numbers, loaded from data/balance.json (autoload: Balance).
## The same formulas as the balance sheet, so the game and the sheet agree.

const DATA_PATH := "res://data/balance.json"

var data: Dictionary = {}
var _layers: Dictionary = {}     # layer id -> layer dictionary
var _locations: Dictionary = {}  # location id -> location dictionary


func _ready() -> void:
	load_data()


func load_data(path: String = DATA_PATH) -> void:
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Balance: could not read %s" % path)
		return
	data = parsed
	_layers.clear()
	for layer: Dictionary in data["layers"]:
		_layers[layer["id"]] = layer
	_locations.clear()
	for location: Dictionary in data["locations"]:
		_locations[location["id"]] = location


# --- Lookups -----------------------------------------------------------------

func layer(layer_id: String) -> Dictionary:
	return _layers.get(layer_id, {})


func location(location_id: String) -> Dictionary:
	return _locations.get(location_id, {})


func location_ids() -> Array:
	return _locations.keys()


func tool_name(layer_id: String, level: int) -> String:
	var tools: Array = layer(layer_id).get("tools", [])
	return tools[clampi(level, 1, tools.size()) - 1] if not tools.is_empty() else ""


func scaffold_name(level: int) -> String:
	var names: Array = data["scaffold"]
	return names[clampi(level, 1, names.size()) - 1]


# --- Tools -------------------------------------------------------------------

## How much faster a tool is at this level than at level 1.
func tool_speed(level: int) -> float:
	var speeds: Array = data["tool_levels"]["speed_multiplier"]
	return float(speeds[clampi(level, 1, speeds.size()) - 1])


## Expected breaks per square meter of one layer cleared at this tool level.
func break_rate(level: int) -> float:
	var rates: Array = data["tool_levels"]["breaks_per_m2_per_layer"]
	return float(rates[clampi(level, 1, rates.size()) - 1])


## Price of buying this tool level. Level 1 is free.
func tool_price(layer_id: String, level: int) -> int:
	if level <= 1:
		return 0
	var base: float = layer(layer_id)["level2_price"]
	var multipliers: Array = data["prices"]["level_price_multipliers"]
	return int(round(base * float(multipliers[clampi(level, 1, multipliers.size()) - 1])))


## Price of a Grip or a Head for this tool.
func addon_price(layer_id: String) -> int:
	return int(round(float(layer(layer_id)["level2_price"]) * data["prices"]["addon_multiplier"]))


func scaffold_price(level: int) -> int:
	if level <= 1:
		return 0
	return int(round(float(data["prices"]["scaffold_level2"]) * pow(data["prices"]["scaffold_ratio"], level - 2)))


## Helper slots on a scaffold level: the ladder has none, each level up adds one.
func helper_slots(scaffold_level: int) -> int:
	return maxi(scaffold_level - 1, 0)


# --- The bell ----------------------------------------------------------------

## Length of a given day's bell timer, in minutes. Day 1 is the first.
func bell_length_minutes(location_id: String, day: int) -> float:
	var first: float = location(location_id)["first_bell_minutes"]
	var bell: Dictionary = data["bell"]
	return maxf(first * pow(1.0 - bell["shrink_per_day"], day - 1), first * bell["floor_share"])


## How many bells ring before a job of this many minutes ends.
func bells_before(location_id: String, minutes: float) -> int:
	var elapsed := 0.0
	var count := 0
	var day := 1
	while day < 1000:
		elapsed += bell_length_minutes(location_id, day)
		if elapsed >= minutes:
			break
		count += 1
		day += 1
	return count


# --- Ranks and skills --------------------------------------------------------

func rank_for(reputation: int) -> String:
	var result := "Unknown"
	for rank: Dictionary in data["ranks"]:
		if reputation >= int(rank["reputation"]):
			result = rank["name"]
	return result


func rank_index(rank_name: String) -> int:
	var ranks: Array = data["ranks"]
	for i in ranks.size():
		if ranks[i]["name"] == rank_name:
			return i
	return -1


func skill_bonus(skill: String) -> float:
	return float(data["skills"]["bonus_per_level"].get(skill, 0.0))


func points_per_new_seal() -> int:
	return int(data["skills"]["points_per_new_seal"])


# --- Estimates (same formulas as the balance sheet) --------------------------

## Florins a first full clean of the location pays.
func florins_earned(location_id: String) -> float:
	var loc := location(location_id)
	var pay_per_m2 := 0.0
	for layer_id: String in loc["layers"]:
		pay_per_m2 += float(layer(layer_id)["pay_per_m2"])
	return float(loc["area_m2"]) * float(loc["pay_multiplier"]) * pay_per_m2


## What it costs to max every tool, add-on, scaffold level and helper at the location.
func cost_to_max(location_id: String) -> float:
	var loc := location(location_id)
	var prices: Dictionary = data["prices"]
	var top_tool: int = loc["top_tool_level"]
	var top_scaffold: int = loc["top_scaffold_level"]
	var level_sum := 0.0  # price of every level up to the cap, in level 2 prices
	var multipliers: Array = prices["level_price_multipliers"]
	for level in range(2, top_tool + 1):
		level_sum += float(multipliers[level - 1])
	var tools := 0.0
	for layer_id: String in loc["layers"]:
		tools += float(layer(layer_id)["level2_price"]) * (level_sum + 2.0 * prices["addon_multiplier"])
	var s_ratio: float = prices["scaffold_ratio"]
	var scaffold: float = prices["scaffold_level2"] * (pow(s_ratio, top_scaffold - 1) - 1.0) / (s_ratio - 1.0)
	var helpers := _helper_mix(top_tool, top_scaffold)
	var crew: float = helpers["assistants"] * (prices["assistant_hire"] + prices["assistant_training"]) \
		+ helpers["plasterer"] * (prices["plasterer_hire"] + prices["plasterer_training"])
	return tools + scaffold + crew


## Estimated minutes for a job at a given average tool level and number of skill points
## (spread evenly over the four skills, as the balance sheet assumes).
func estimate_minutes(location_id: String, tool_level: int, skill_points: float) -> float:
	var loc := location(location_id)
	var helpers := _helper_mix(loc["top_tool_level"], loc["top_scaffold_level"])
	var h: Dictionary = data["helpers"]
	var helper_factor: float = 1.0 + helpers["assistants"] * h["assistant_speed_share"] * h["helper_efficiency"]
	var per_skill := skill_points / 4.0
	var speed_from_skills := (1.0 + skill_bonus("hand") * per_skill) * (1.0 + skill_bonus("reach") * per_skill)
	var seconds_per_m2 := 0.0
	for layer_id: String in loc["layers"]:
		seconds_per_m2 += 10000.0 / float(layer(layer_id)["speed_cm2_per_s"])
	seconds_per_m2 /= float(data.get("play_efficiency", 1.0))  # real players overlap strokes and miss specks
	var area: float = loc["area_m2"]
	var cleaning := area * seconds_per_m2 / (tool_speed(tool_level) * speed_from_skills * helper_factor)
	var layer_count: int = loc["layers"].size()
	var breaks: float = area * layer_count * break_rate(tool_level) * (1.0 - skill_bonus("eye") * per_skill)
	var repair_factor: float = (1.0 - skill_bonus("mend") * per_skill) * (1.0 - h["plasterer_share_of_breaks"] * helpers["plasterer"])
	var repairing: float = breaks * data["repair_seconds"] * repair_factor
	return (cleaning + repairing) * (1.0 + data["time_lost_to_bells"]) / 60.0


## Helper mix when the scaffold is maxed: the plasterer takes a slot once level 4 tools exist.
func _helper_mix(top_tool: int, top_scaffold: int) -> Dictionary:
	var slots := helper_slots(top_scaffold)
	var plasterer := 1 if (top_tool >= 4 and slots >= 2) else 0
	return {"slots": slots, "plasterer": plasterer, "assistants": slots - plasterer}
