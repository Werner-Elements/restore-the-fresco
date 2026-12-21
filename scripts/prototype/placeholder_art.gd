class_name PlaceholderArt
extends RefCounted
## PLACEHOLDER: a simple geometric pattern drawn in code so the prototype has something to reveal.
## It stands in for Werner's village chapel fresco; replace it with the real painting
## (a square image at assets/frescoes/village_chapel.png) and delete this file.

const SIZE := 512


static func make_fresco(bays: int = 4) -> Image:
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	# A sky that warms toward the walls.
	var bands := 32
	for b in bands:
		var t := absf(float(b) / (bands - 1) * 2.0 - 1.0)
		var color := Color(0.33, 0.52, 0.78).lerp(Color(0.86, 0.72, 0.52), t * t)
		image.fill_rect(Rect2i(b * SIZE / bands, 0, SIZE / bands + 1, SIZE), color)
	# One medallion per section: a gold ring, a red center and eight rays.
	var bay_height := SIZE / bays
	for bay in bays:
		for side in 2:
			var center := Vector2(SIZE * (0.25 + 0.5 * side), bay_height * (bay + 0.5))
			_disc(image, center, bay_height * 0.36, Color(0.85, 0.66, 0.24))
			_disc(image, center, bay_height * 0.30, Color(0.95, 0.90, 0.78))
			_disc(image, center, bay_height * 0.16, Color(0.66, 0.16, 0.18))
			for ray in 8:
				var dir := Vector2.from_angle(TAU * ray / 8.0)
				for step in 18:
					var p := center + dir * (bay_height * 0.18 + step * bay_height * 0.006)
					_disc(image, p, 2.0, Color(0.70, 0.52, 0.18))
	# Painted frames between the sections.
	var frame := Color(0.55, 0.32, 0.18)
	for bay in bays + 1:
		image.fill_rect(Rect2i(0, clampi(bay * bay_height - 3, 0, SIZE - 6), SIZE, 6), frame)
	image.fill_rect(Rect2i(SIZE / 2 - 3, 0, 6, SIZE), frame)
	image.generate_mipmaps()
	return image


static func _disc(image: Image, center: Vector2, radius: float, color: Color) -> void:
	for y in range(maxi(int(center.y - radius), 0), mini(int(center.y + radius) + 1, SIZE)):
		for x in range(maxi(int(center.x - radius), 0), mini(int(center.x + radius) + 1, SIZE)):
			if Vector2(x + 0.5, y + 0.5).distance_to(center) <= radius:
				image.set_pixel(x, y, color)
