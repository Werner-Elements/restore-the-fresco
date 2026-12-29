extends Node3D
## PROTOTYPE: the first minutes in the village chapel.
##
## Look up at the vault, scrub away dust, soot and varnish with the right tool for each,
## earn florins, buy better tools, seal bare sections before the bell, and finish the chapel.
## Placeholder art and placeholder text throughout: Werner paints the fresco and writes
## the final words. Not in this prototype yet: scaffold, breaks and repairs, helpers, collectibles.
##
## Controls: hold the left mouse button (or a finger) to scrub. 1, 2, 3 pick a tool.
## B opens the shop, S seals ready sections, Esc pauses. The mouse wheel or the up/down arrows
## move along the chapel; clicking a section on the map looks straight up at it.
## F1 toggles test speed (10x) for checking the bell and sealing quickly.

const LOCATION := "village_chapel"
const BAYS := 4

var _surface: FrescoSurface
var _vault_body: StaticBody3D
var _vault: MeshInstance3D
var _material: ShaderMaterial
var _camera: Camera3D
var _timer: BellTimer
var _location: Dictionary
var _levels: Dictionary = {}     # layer id -> tool level bought
var _selected: int = 0
var _florins: float = 0.0
var _florins_earned: float = 0.0  # total paid this job, before spending
var _scrubbing := false
var _menu_open := false
var _finished := false
var _elapsed := 0.0
var _bells := 0
var _focus_z := -0.75        ## The point along the chapel the camera looks up at.
var _focus_target := -0.75

var _florins_label: Label
var _restored_label: Label
var _clock_label: Label
var _message_label: Label
var _message_left := 0.0
var _hover_label: Label
var _sections_label: Label
var _map_cells: Array[Button] = []
var _map_labels: Array[Label] = []
var _map_styles: Dictionary = {}
var _seal_button: Button
var _pointer_tip: Label
var _tool_buttons: Array[Button] = []
var _shop_panel: PanelContainer
var _shop_rows: VBoxContainer
var _pause_panel: PanelContainer
var _finish_panel: PanelContainer
var _finish_label: Label


func _ready() -> void:
	_location = Balance.location(LOCATION)
	for layer_id: String in _location["layers"]:
		_levels[layer_id] = 1
	_surface = FrescoSurface.new(Balance, LOCATION, BAYS)
	_surface.section_ready.connect(_on_section_ready)
	_build_world()
	_build_ui()
	_timer = BellTimer.new()
	_timer.location_id = LOCATION
	add_child(_timer)
	_timer.warning_started.connect(func() -> void: _say("The bell will ring in a minute. Seal what you can."))
	_timer.candles_lit.connect(func() -> void: _say("The candles are lit."))
	_timer.bell_rang.connect(_on_bell)
	_timer.start()
	_select_tool(0)
	_say("Hold the mouse button to scrub. Dust first, then soot, then varnish.", 6.0)


# --- The room ----------------------------------------------------------------

func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.04, 0.035)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.86, 0.68)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	for z: float in [-1.6, 1.6]:
		var light := OmniLight3D.new()
		light.position = Vector3(0.0, 2.6, z)
		light.light_color = Color(1.0, 0.78, 0.52)
		light.light_energy = 1.0
		light.omni_range = 7.0
		light.omni_attenuation = 1.4
		add_child(light)

	var plaster := StandardMaterial3D.new()
	plaster.albedo_color = Color(0.58, 0.52, 0.44)
	plaster.roughness = 0.95
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.42, 0.38, 0.33)
	stone.roughness = 0.9

	var w := VaultBuilder.WIDTH
	var l := VaultBuilder.LENGTH
	var h := VaultBuilder.WALL_HEIGHT
	_add_box(Vector3(w, 0.1, l), Vector3(0.0, -0.05, 0.0), stone)                       # floor
	_add_box(Vector3(0.2, h, l), Vector3(-w / 2.0 - 0.1, h / 2.0, 0.0), plaster)       # left wall
	_add_box(Vector3(0.2, h, l), Vector3(w / 2.0 + 0.1, h / 2.0, 0.0), plaster)        # right wall
	var end_height := h + VaultBuilder.RISE + 0.3
	_add_box(Vector3(w + 0.4, end_height, 0.2), Vector3(0.0, end_height / 2.0, -l / 2.0 - 0.1), plaster)
	_add_box(Vector3(w + 0.4, end_height, 0.2), Vector3(0.0, end_height / 2.0, l / 2.0 + 0.1), plaster)

	_material = ShaderMaterial.new()
	_material.shader = load("res://shaders/fresco_grime.gdshader")
	var fresco := ImageTexture.create_from_image(PlaceholderArt.make_fresco(BAYS))
	_material.set_shader_parameter("fresco", fresco)
	_material.set_shader_parameter("mask_dust", _surface.textures[0])
	_material.set_shader_parameter("mask_soot", _surface.textures[1])
	_material.set_shader_parameter("mask_varnish", _surface.textures[2])
	_material.set_shader_parameter("sealed_map", _surface.sealed_texture)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.03
	var noise_texture := NoiseTexture2D.new()
	noise_texture.width = 256
	noise_texture.height = 256
	noise_texture.seamless = true
	noise_texture.noise = noise
	_material.set_shader_parameter("grime_noise", noise_texture)

	_vault = MeshInstance3D.new()
	_vault.mesh = VaultBuilder.build_mesh()
	_vault.material_override = _material
	add_child(_vault)
	_vault_body = StaticBody3D.new()
	var shape := _vault.mesh.create_trimesh_shape()
	shape.backface_collision = true
	var collision := CollisionShape3D.new()
	collision.shape = shape
	_vault_body.add_child(collision)
	_vault.add_child(_vault_body)

	_camera = Camera3D.new()
	_camera.fov = 70.0
	add_child(_camera)
	_place_camera()


func _add_box(size: Vector3, at: Vector3, material: Material) -> void:
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	box.mesh = mesh
	box.position = at
	box.material_override = material
	add_child(box)


## Stand a little behind the focus point and look up at it, so a whole bay (both sides) fills the view.
func _place_camera() -> void:
	var half := VaultBuilder.LENGTH / 2.0
	_camera.position = Vector3(0.0, 1.7, clampf(_focus_z + 1.6, -half + 0.2, half - 0.2))
	_camera.look_at(Vector3(0.0, VaultBuilder.WALL_HEIGHT + 0.9, _focus_z), Vector3.UP)


## Centre of a bay along the chapel; bay 0 is the far end.
func _bay_center_z(bay: int) -> float:
	var bay_length := VaultBuilder.LENGTH / BAYS
	return -VaultBuilder.LENGTH / 2.0 + bay_length * (bay + 0.5)


func _focus_on_section(section: int) -> void:
	_focus_target = _bay_center_z(section / _surface.sides)


# --- Every frame -------------------------------------------------------------

func _process(delta: float) -> void:
	if not _menu_open and not _finished:
		_elapsed += delta
	if absf(_focus_target - _focus_z) > 0.001:
		_focus_z = lerpf(_focus_z, _focus_target, clampf(delta / maxf(Engine.time_scale, 1.0) * 6.0, 0.0, 1.0))
		_place_camera()
	var uv := _pointer_uv()
	var layer_id: String = _location["layers"][_selected]
	var level: int = _levels[layer_id]
	_update_pointer_tip(uv)
	if uv.x >= 0.0:
		_material.set_shader_parameter("hover_uv", uv)
		_material.set_shader_parameter("brush_radius_uv", float(_surface.brush_radius(level)) / FrescoSurface.SIZE)
		_hover_label.text = _describe_spot(uv)
	else:
		_material.set_shader_parameter("hover_uv", Vector2(-1.0, -1.0))
		_hover_label.text = ""
	if _scrubbing and not _menu_open and not _finished and uv.x >= 0.0:
		var paid := _surface.scrub(uv, _selected, level, delta)
		_florins += paid
		_florins_earned += paid
		_surface.refresh_textures()
	_update_hud(delta)
	if _surface.all_sealed() and not _finished:
		_finish()


func _pointer_uv() -> Vector2:
	var mouse := get_viewport().get_mouse_position()
	var from := _camera.project_ray_origin(mouse)
	var to := from + _camera.project_ray_normal(mouse) * 30.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit["collider"] != _vault_body:
		return Vector2(-1.0, -1.0)
	return VaultBuilder.uv_at(_vault.to_local(hit["position"]))


func _update_pointer_tip(uv: Vector2) -> void:
	var show := uv.x >= 0.0 and not _menu_open and _surface.is_section_ready(_surface.section_at_uv(uv))
	_pointer_tip.visible = show
	if show:
		_pointer_tip.text = "Ready to seal · S"
		_pointer_tip.position = get_viewport().get_mouse_position() + Vector2(28.0, 20.0)


## PLACEHOLDER text: what's under the pointer and which tool it needs.
func _describe_spot(uv: Vector2) -> String:
	var section := _surface.section_at_uv(uv)
	if _surface.sealed[section]:
		return "Section %d · sealed" % (section + 1)
	if _surface.is_section_ready(section):
		return "Section %d · ready to seal (S)" % (section + 1)
	var top := _surface.top_layer_at_uv(uv)
	if top < 0:
		return "Section %d · bare paint" % (section + 1)
	var layer_id: String = _location["layers"][top]
	var needs := Balance.tool_name(layer_id, _levels[layer_id])
	var hint := "" if top == _selected else "  (needs the %s, key %d)" % [needs, top + 1]
	return "Section %d · %s%s" % [section + 1, Balance.layer(layer_id)["name"], hint]


# --- Input -------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_scrubbing = mb.pressed and not _menu_open
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_walk(-0.3)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_walk(0.3)
	elif event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		match key.keycode:
			KEY_1: _select_tool(0)
			KEY_2: _select_tool(1)
			KEY_3: _select_tool(2)
			KEY_B, KEY_TAB: _toggle_shop()
			KEY_S: _seal()
			KEY_ESCAPE: _toggle_pause()
			KEY_UP: _walk(-0.75)
			KEY_DOWN: _walk(0.75)
			KEY_F1 when OS.is_debug_build():  # off in release exports, so testers can't trip it
				Engine.time_scale = 1.0 if Engine.time_scale > 1.0 else 10.0
				_say("Test speed %s." % ("on (10x)" if Engine.time_scale > 1.0 else "off"))


func _walk(step: float) -> void:
	_focus_target = clampf(_focus_target + step, _bay_center_z(0), _bay_center_z(BAYS - 1))


func _select_tool(index: int) -> void:
	_selected = clampi(index, 0, _tool_buttons.size() - 1)
	for i in _tool_buttons.size():
		_tool_buttons[i].button_pressed = i == _selected
		_tool_buttons[i].modulate = Color(1.25, 1.05, 0.7) if i == _selected else Color(0.85, 0.85, 0.85)


# --- Bell, sealing, finishing ------------------------------------------------

func _on_bell(_day: int) -> void:
	_bells += 1
	_surface.bell_rings()
	_say("The bell rang. Soot settled on every section that wasn't sealed.", 5.0)


func _on_section_ready(section: int) -> void:
	_say("Section %d is bare. Seal it before the bell (S)." % (section + 1), 4.0)


func _seal() -> void:
	var count := _surface.seal_ready()
	if count > 0:
		_say("Sealed %d section%s. The bell can't touch %s now." % [count, "" if count == 1 else "s", "it" if count == 1 else "them"])
		return
	var closest := _surface.closest_to_ready()
	if closest >= 0:
		_say("Nothing is ready to seal yet. Section %d is %d%% bare; it needs %d%%." % [
			closest + 1, int(_surface.bare_share(closest) * 100.0), int(FrescoSurface.READY_SHARE * 100.0)], 4.0)


func _finish() -> void:
	_finished = true
	_scrubbing = false
	_timer.stop()
	var minutes := _elapsed / 60.0
	var seals := Grading.seals(1.0, 0, minutes, float(_location["target_minutes"]), float(_location["area_m2"]))
	var result := GameState.record_job(LOCATION, seals)
	_finish_label.text = "The village chapel is restored.\n\n%d of 5 seals\n%.1f minutes · %d bell%s · ƒ%d earned\nReputation +%d · %s" % [
		seals, minutes, _bells, "" if _bells == 1 else "s", int(round(_florins_earned)), result["reputation_earned"], result["rank"]]
	_set_menu(_finish_panel, true)


# --- Shop --------------------------------------------------------------------

func _toggle_shop() -> void:
	if _finished or _pause_panel.visible:
		return
	if _shop_panel.visible:
		_set_menu(_shop_panel, false)
	else:
		_fill_shop()
		_set_menu(_shop_panel, true)


func _fill_shop() -> void:
	for child in _shop_rows.get_children():
		child.queue_free()
	var cap: int = _location["top_tool_level"]
	for i in _location["layers"].size():
		var layer_id: String = _location["layers"][i]
		var level: int = _levels[layer_id]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		var name_label := Label.new()
		name_label.custom_minimum_size.x = 420
		name_label.text = "%s\n%s · level %d · %.0f%% speed" % [
			Balance.layer(layer_id)["name"], Balance.tool_name(layer_id, level), level, Balance.tool_speed(level) * 100.0]
		row.add_child(name_label)
		var buy := Button.new()
		buy.custom_minimum_size = Vector2(320, 56)
		if level >= cap:
			buy.text = "Top level for this chapel"
			buy.disabled = true
		else:
			var price := Balance.tool_price(layer_id, level + 1)
			buy.text = "Buy %s · ƒ%d" % [Balance.tool_name(layer_id, level + 1), price]
			buy.disabled = _florins < price
			buy.pressed.connect(_buy.bind(layer_id))
		row.add_child(buy)
		_shop_rows.add_child(row)


func _buy(layer_id: String) -> void:
	var next: int = _levels[layer_id] + 1
	var price := Balance.tool_price(layer_id, next)
	if _florins < price or next > int(_location["top_tool_level"]):
		return
	_florins -= price
	_levels[layer_id] = next
	_refresh_tool_buttons()
	_fill_shop()


# --- Menus -------------------------------------------------------------------

## Every in-game menu pauses the bell timer (and, once they exist, the helpers).
func _set_menu(panel: Control, open: bool) -> void:
	panel.visible = open
	_menu_open = _shop_panel.visible or _pause_panel.visible or _finish_panel.visible
	_timer.paused = _menu_open
	if _menu_open:
		_scrubbing = false


func _toggle_pause() -> void:
	if _finished:
		return
	if _shop_panel.visible:
		_set_menu(_shop_panel, false)
		return
	_set_menu(_pause_panel, not _pause_panel.visible)


func _back_to_title() -> void:
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file("res://scenes/main.tscn")


# --- HUD ---------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := MarginContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]:
		root.add_theme_constant_override("margin_" + side, 28)
	layer.add_child(root)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(column)

	# Top row: money and progress, the bell, the menu buttons.
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(top)
	var info := VBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(info)
	_florins_label = _label(30)
	info.add_child(_florins_label)
	_restored_label = _label(22)
	info.add_child(_restored_label)
	var center := VBoxContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(center)
	_clock_label = _label(54)
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(_clock_label)
	_message_label = _label(22)
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message_label.custom_minimum_size.x = 640
	center.add_child(_message_label)
	var buttons := HBoxContainer.new()
	buttons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(buttons)
	buttons.add_child(_button("Shop (B)", _toggle_shop))
	buttons.add_child(_button("Pause (Esc)", _toggle_pause))

	var middle := Control.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(middle)

	# Bottom row: what's under the pointer, the tool belt, sealing.
	var bottom := HBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(bottom)
	_hover_label = _label(20)
	_hover_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hover_label.size_flags_vertical = Control.SIZE_SHRINK_END
	_hover_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bottom.add_child(_hover_label)
	var belt := HBoxContainer.new()
	belt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	belt.add_theme_constant_override("separation", 12)
	bottom.add_child(belt)
	var group := ButtonGroup.new()
	for i in _location["layers"].size():
		var tool := Button.new()
		tool.toggle_mode = true
		tool.button_group = group
		tool.custom_minimum_size = Vector2(230, 84)
		tool.size_flags_vertical = Control.SIZE_SHRINK_END
		tool.add_theme_font_size_override("font_size", 18)
		tool.pressed.connect(_select_tool.bind(i))
		belt.add_child(tool)
		_tool_buttons.append(tool)
	_refresh_tool_buttons()
	# The seal button sits in the belt, where the player is already looking.
	_seal_button = _button("Seal (S)", _seal)
	_seal_button.custom_minimum_size = Vector2(200, 84)
	_seal_button.size_flags_vertical = Control.SIZE_SHRINK_END
	_seal_button.add_theme_font_size_override("font_size", 18)
	belt.add_child(_seal_button)
	var seal_box := VBoxContainer.new()
	seal_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seal_box.alignment = BoxContainer.ALIGNMENT_END
	seal_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(seal_box)
	_build_section_map(seal_box)
	_sections_label = _label(20)
	_sections_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	seal_box.add_child(_sections_label)

	# A tip that follows the pointer over a section that's ready to seal.
	_pointer_tip = _label(20)
	_pointer_tip.add_theme_color_override("font_color", Color(0.75, 1.0, 0.7))
	_pointer_tip.visible = false
	layer.add_child(_pointer_tip)

	# Menus.
	_shop_rows = VBoxContainer.new()
	_shop_rows.add_theme_constant_override("separation", 14)
	_shop_panel = _menu_panel(layer, "Shop", _shop_rows, "Close (B)", _toggle_shop)
	var pause_text := _label(22)
	pause_text.text = "The bell is paused."
	_pause_panel = _menu_panel(layer, "Paused", pause_text, "Resume (Esc)", _toggle_pause)
	_pause_panel.get_child(0).add_child(_button("Back to title", _back_to_title))
	_finish_label = _label(24)
	_finish_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_finish_panel = _menu_panel(layer, "Restored", _finish_label, "Back to title", _back_to_title)


func _update_hud(delta: float) -> void:
	_florins_label.text = "ƒ %d" % int(_florins)
	_restored_label.text = "Restored %d%%" % int(_surface.restored_share() * 100.0)
	_clock_label.text = _timer.display_text()
	_clock_label.modulate = Color(1.0, 0.72, 0.3) if _timer.is_warning() else Color.WHITE
	var ready := _surface.ready_sections().size()
	_sections_label.text = "Sealed %d of %d" % [_surface.sealed_count(), _surface.section_count()]
	if ready > 0:
		_seal_button.text = "Seal (S)\n%d ready" % ready
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 250.0)
		_seal_button.modulate = Color(0.7, 1.0, 0.65).lerp(Color(0.95, 1.25, 0.9), pulse)
	else:
		_seal_button.text = "Seal (S)\nnothing ready"
		_seal_button.modulate = Color(0.7, 0.7, 0.7)
	_update_section_map()
	if _message_left > 0.0:
		_message_left -= delta / maxf(Engine.time_scale, 1.0)
		_message_label.modulate.a = clampf(_message_left, 0.0, 1.0)


## A small map of the 8 sections, far end at the top: sealed, ready to seal, or how bare.
func _build_section_map(parent: Control) -> void:
	var title := _label(16)
	title.text = "Sections · click to look (far end at top)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	parent.add_child(title)
	var grid := GridContainer.new()
	grid.columns = _surface.sides
	grid.size_flags_horizontal = Control.SIZE_SHRINK_END
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	parent.add_child(grid)
	for state: String in ["working", "ready", "sealed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = {"working": Color(0.15, 0.13, 0.12, 0.85), "ready": Color(0.25, 0.55, 0.25, 0.95),
			"sealed": Color(0.75, 0.58, 0.22, 0.95)}[state]
		style.set_corner_radius_all(4)
		style.set_content_margin_all(4)
		_map_styles[state] = style
	for i in _surface.section_count():
		var cell := Button.new()
		cell.custom_minimum_size = Vector2(96, 40)
		cell.pressed.connect(_focus_on_section.bind(i))
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		var label := _label(14)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(label)
		grid.add_child(cell)
		_map_cells.append(cell)
		_map_labels.append(label)


func _update_section_map() -> void:
	for i in _map_cells.size():
		var state := "working"
		var text := "%d · %d%%" % [i + 1, int(_surface.bare_share(i) * 100.0)]
		if _surface.sealed[i]:
			state = "sealed"
			text = "%d · Sealed" % (i + 1)
		elif _surface.is_section_ready(i):
			state = "ready"
			text = "%d · Ready" % (i + 1)
		for look: String in ["normal", "hover", "pressed", "focus"]:
			_map_cells[i].add_theme_stylebox_override(look, _map_styles[state])
		_map_labels[i].text = text


func _refresh_tool_buttons() -> void:
	for i in _tool_buttons.size():
		var layer_id: String = _location["layers"][i]
		var level: int = _levels[layer_id]
		_tool_buttons[i].text = "%d · %s\n%s (level %d)" % [i + 1, Balance.layer(layer_id)["name"], Balance.tool_name(layer_id, level), level]


func _say(text: String, seconds: float = 3.5) -> void:
	_message_label.text = text
	_message_left = seconds
	_message_label.modulate.a = 1.0


func _label(size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	return label


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 52)
	button.add_theme_font_size_override("font_size", 20)
	button.pressed.connect(action)
	return button


func _menu_panel(parent: Node, title: String, body: Control, close_text: String, close_action: Callable) -> PanelContainer:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(center)
	var panel := PanelContainer.new()
	panel.visible = false
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)
	var heading := _label(36)
	heading.text = title
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(heading)
	box.add_child(body)
	box.add_child(_button(close_text, close_action))
	var margin := StyleBoxFlat.new()
	margin.bg_color = Color(0.12, 0.10, 0.09, 0.95)
	margin.set_corner_radius_all(12)
	margin.set_content_margin_all(32)
	panel.add_theme_stylebox_override("panel", margin)
	return panel
