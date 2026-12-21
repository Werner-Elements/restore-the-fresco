class_name FrescoSurface
extends RefCounted
## The restorable ceiling as data, with no rendering of its own.
##
## Each grime layer has a mask: 1.0 = covered, 0.0 = clean. Layers come off top to bottom
## (dust, then soot, then varnish), and a tool only works its own layer where every layer
## above it is already clean. The ceiling is split into sections (bays along the length,
## two sides across), which can be sealed once bare. The chapel prototype draws the masks
## as textures.

signal section_ready(section: int)

const SIZE := 512                ## Mask resolution, in pixels per side.
const CLEAN := 0.05              ## A layer counts as gone below this.
const READY_SHARE := 0.90        ## Share of a section's pixels that must be bare to seal it.
const BRUSH_RADIUS := [16, 22, 28, 34, 40]  ## Brush radius in mask pixels, by tool level.

var layer_ids: Array[String] = []
var masks: Array[PackedFloat32Array] = []
var images: Array[Image] = []
var textures: Array[ImageTexture] = []
var sealed_image: Image
var sealed_texture: ImageTexture
var bays: int = 4
var sides: int = 2
var sealed: Array[bool] = []
var area_m2: float = 1.0
var cm2_per_pixel: float = 1.0

var _px_per_second: PackedFloat64Array = PackedFloat64Array()  # level-1 clearing rate per layer
var _florins_per_pixel: PackedFloat64Array = PackedFloat64Array()
var _paid: PackedFloat64Array = PackedFloat64Array()
var _cleared: PackedFloat64Array = PackedFloat64Array()        # pixels' worth cleared, per layer
var _clean_count: PackedInt32Array = PackedInt32Array()        # per section: pixels with every layer clean
var _section_pixels: PackedInt32Array = PackedInt32Array()
var _ready_reported: Array[bool] = []
var _balance: Node


## `balance` is the Balance autoload; `sections` is how many bays run along the length
## (the doc's chapel has 8 sections: 4 bays on each of 2 sides).
func _init(balance: Node, location_id: String, bay_count: int = 4) -> void:
	_balance = balance
	var loc: Dictionary = balance.location(location_id)
	area_m2 = float(loc["area_m2"])
	bays = bay_count
	var pixel_count := SIZE * SIZE
	cm2_per_pixel = area_m2 * 10000.0 / pixel_count
	for layer_id: String in loc["layers"]:
		layer_ids.append(layer_id)
		var mask := PackedFloat32Array()
		mask.resize(pixel_count)
		mask.fill(1.0)
		masks.append(mask)
		var image := Image.create(SIZE, SIZE, false, Image.FORMAT_L8)
		image.fill(Color.WHITE)
		images.append(image)
		textures.append(ImageTexture.create_from_image(image))
		var layer: Dictionary = balance.layer(layer_id)
		_px_per_second.append(float(layer["speed_cm2_per_s"]) / cm2_per_pixel)
		_florins_per_pixel.append(float(layer["pay_per_m2"]) * float(loc["pay_multiplier"]) * area_m2 / pixel_count)
		_paid.append(0.0)
		_cleared.append(0.0)
	var section_count := bays * sides
	for s in section_count:
		sealed.append(false)
		_ready_reported.append(false)
		_clean_count.append(0)
		_section_pixels.append(0)
	for s in section_count:
		var rect := section_rect(s)
		_section_pixels[s] = rect.size.x * rect.size.y
	sealed_image = Image.create(sides, bays, false, Image.FORMAT_L8)
	sealed_image.fill(Color.BLACK)
	sealed_texture = ImageTexture.create_from_image(sealed_image)


# --- Where things are --------------------------------------------------------

func section_at(x: int, y: int) -> int:
	var bay := clampi(y * bays / SIZE, 0, bays - 1)
	var side := clampi(x * sides / SIZE, 0, sides - 1)
	return bay * sides + side


func section_at_uv(uv: Vector2) -> int:
	return section_at(int(uv.x * SIZE), int(uv.y * SIZE))


## The block of mask pixels a section covers.
func section_rect(section: int) -> Rect2i:
	var bay := section / sides
	var side := section % sides
	var x0 := _first_pixel(side, sides)
	var y0 := _first_pixel(bay, bays)
	return Rect2i(x0, y0, _first_pixel(side + 1, sides) - x0, _first_pixel(bay + 1, bays) - y0)


func _first_pixel(cell: int, cells: int) -> int:
	# The first pixel p with p * cells / SIZE == cell (matches section_at's integer division).
	return (cell * SIZE + cells - 1) / cells


func section_count() -> int:
	return bays * sides


func brush_radius(level: int) -> int:
	return BRUSH_RADIUS[clampi(level, 1, BRUSH_RADIUS.size()) - 1]


## The topmost grime layer still showing at this spot, or -1 if it's bare.
func top_layer_at_uv(uv: Vector2) -> int:
	var i := _index(int(uv.x * SIZE), int(uv.y * SIZE))
	for layer in masks.size():
		if masks[layer][i] > CLEAN:
			return layer
	return -1


# --- Scrubbing ---------------------------------------------------------------

## Scrub with the tool for `layer` at `uv` for `delta` seconds. Returns florins earned.
## `speed_bonus` multiplies the clearing rate (skills, helpers, test speed).
func scrub(uv: Vector2, layer: int, level: int, delta: float, speed_bonus: float = 1.0) -> float:
	if layer < 0 or layer >= masks.size():
		return 0.0
	var cx := uv.x * SIZE
	var cy := uv.y * SIZE
	var radius := float(brush_radius(level))
	var budget: float = _px_per_second[layer] * _balance.tool_speed(level) * speed_bonus * delta
	if budget <= 0.0:
		return 0.0

	# Find the pixels this tool can work: inside the brush, its layer showing, every layer above gone.
	var picked := PackedInt32Array()
	var weights := PackedFloat32Array()
	var total_weight := 0.0
	var mask: PackedFloat32Array = masks[layer]
	for y in range(maxi(int(cy - radius), 0), mini(int(cy + radius) + 1, SIZE)):
		for x in range(maxi(int(cx - radius), 0), mini(int(cx + radius) + 1, SIZE)):
			var d := Vector2(x + 0.5 - cx, y + 0.5 - cy).length()
			if d > radius:
				continue
			if sealed[section_at(x, y)]:
				continue
			var i := _index(x, y)
			if mask[i] <= 0.0 or not _layers_above_clean(layer, i):
				continue
			var w := maxf(1.0 - d / radius, 0.15)
			picked.append(i)
			weights.append(w)
			total_weight += w
	if picked.is_empty():
		return 0.0

	var removed := 0.0
	var image: Image = images[layer]
	for k in picked.size():
		var i := picked[k]
		var before := mask[i]
		var was_bare := _is_bare(i)
		var after := maxf(before - budget * weights[k] / total_weight, 0.0)
		if after < CLEAN * 0.5:
			after = 0.0
		mask[i] = after
		removed += before - after
		image.set_pixel(i % SIZE, i / SIZE, Color(after, after, after))
		if not was_bare and _is_bare(i):
			var s := section_at(i % SIZE, i / SIZE)
			_clean_count[s] += 1
			if not _ready_reported[s] and is_section_ready(s):
				_ready_reported[s] = true
				_set_state(s, 0.5)
				section_ready.emit(s)
	masks[layer] = mask
	_cleared[layer] += removed
	return _pay(layer, removed)


## Push changed masks to their textures. Call once a frame after scrubbing.
func refresh_textures() -> void:
	for layer in images.size():
		textures[layer].update(images[layer])


# --- Sections and sealing ----------------------------------------------------

func is_section_ready(section: int) -> bool:
	return not sealed[section] and _clean_count[section] >= int(READY_SHARE * _section_pixels[section])


func ready_sections() -> Array[int]:
	var result: Array[int] = []
	for s in section_count():
		if is_section_ready(s):
			result.append(s)
	return result


## Seal every section that's bare. Sealed sections can't be scrubbed and the bell can't touch them.
## Any grime left in the few stray pixels allowed is cleared as the coat goes on.
func seal_ready() -> int:
	var to_seal := ready_sections()
	if to_seal.is_empty():
		return 0
	for s: int in to_seal:
		sealed[s] = true
		_set_state(s, 1.0)
	for layer in masks.size():
		var mask: PackedFloat32Array = masks[layer]
		var image: Image = images[layer]
		for s: int in to_seal:
			var rect := section_rect(s)
			for y in range(rect.position.y, rect.end.y):
				for x in range(rect.position.x, rect.end.x):
					var i := _index(x, y)
					if mask[i] > 0.0:
						_cleared[layer] += mask[i]
						mask[i] = 0.0
						image.set_pixel(x, y, Color.BLACK)
		masks[layer] = mask
	sealed_texture.update(sealed_image)
	refresh_textures()
	return to_seal.size()


## Share of a section that's bare paint (0 to 1).
func bare_share(section: int) -> float:
	if sealed[section]:
		return 1.0
	return float(_clean_count[section]) / float(maxi(_section_pixels[section], 1))


## The unsealed section closest to being ready, or -1 if every section is sealed.
func closest_to_ready() -> int:
	var best := -1
	for s in section_count():
		if not sealed[s] and (best < 0 or bare_share(s) > bare_share(best)):
			best = s
	return best


func sealed_count() -> int:
	return sealed.count(true)


func all_sealed() -> bool:
	return sealed_count() == section_count()


# --- The bell ----------------------------------------------------------------

## Evening Mass: one layer of soot settles back over every cleaned patch in unsealed sections.
## Returns how many pixels got soot again.
func bell_rings(soot_layer_id: String = "soot") -> int:
	var soot := layer_ids.find(soot_layer_id)
	if soot < 0:
		return 0
	var returned := 0
	var soot_mask: PackedFloat32Array = masks[soot]
	for y in SIZE:
		for x in SIZE:
			if sealed[section_at(x, y)]:
				continue
			var i := _index(x, y)
			# Soot lands only where the layers above it (dust) are already gone.
			if soot_mask[i] < 1.0 and _layers_above_clean(soot, i):
				_cleared[soot] -= 1.0 - soot_mask[i]
				soot_mask[i] = 1.0
				images[soot].set_pixel(x, y, Color.WHITE)
				returned += 1
	masks[soot] = soot_mask
	_recount_sections()
	refresh_textures()
	return returned


# --- Progress ----------------------------------------------------------------

## Share of all grime removed, across every layer: what the HUD shows as "restored".
func restored_share() -> float:
	if all_sealed():
		return 1.0
	var total := 0.0
	for layer in masks.size():
		total += _cleared[layer]
	return clampf(total / float(masks.size() * SIZE * SIZE), 0.0, 1.0)


func florins_paid() -> float:
	var total := 0.0
	for value: float in _paid:
		total += value
	return total


# --- Internals ---------------------------------------------------------------

## Section state for the shader: 0 = working, 0.5 = ready to seal, 1 = sealed.
func _set_state(section: int, value: float) -> void:
	sealed_image.set_pixel(section % sides, section / sides, Color(value, value, value))
	sealed_texture.update(sealed_image)


func _index(x: int, y: int) -> int:
	return clampi(y, 0, SIZE - 1) * SIZE + clampi(x, 0, SIZE - 1)


func _layers_above_clean(layer: int, i: int) -> bool:
	for above in layer:
		if masks[above][i] > CLEAN:
			return false
	return true


func _is_bare(i: int) -> bool:
	for layer in masks.size():
		if masks[layer][i] > CLEAN:
			return false
	return true


## Pay for grime removed, but never more than the layer's full value: soot the bell
## brings back pays nothing the second time.
func _pay(layer: int, pixels_removed: float) -> float:
	var cap: float = _florins_per_pixel[layer] * SIZE * SIZE
	var earned := minf(pixels_removed * _florins_per_pixel[layer], cap - _paid[layer])
	earned = maxf(earned, 0.0)
	_paid[layer] += earned
	return earned


func _recount_sections() -> void:
	for s in section_count():
		_clean_count[s] = 0
	for y in SIZE:
		for x in SIZE:
			if _is_bare(_index(x, y)):
				_clean_count[section_at(x, y)] += 1
	for s in section_count():
		if not sealed[s]:
			var ready := is_section_ready(s)
			_ready_reported[s] = ready
			_set_state(s, 0.5 if ready else 0.0)
