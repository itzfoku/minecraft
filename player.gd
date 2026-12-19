extends CharacterBody3D

@export var mouse_sensitivity: float = 0.003

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var ray_cast: RayCast3D = $Head/Camera3D/RayCast3D if has_node("Head/Camera3D/RayCast3D") else null
@onready var raycast: RayCast3D = ray_cast
@onready var collision_shape: CollisionShape3D = $CollisionShape3D if has_node("CollisionShape3D") else null

# Ссылка на воксельный мир
var world: Node3D = null

# Габариты игрока (AABB)
const PLAYER_WIDTH: float = 0.6
const STAND_HEIGHT: float = 1.8
const SNEAK_HEIGHT: float = 1.5
const LOW_HEIGHT: float = 0.62
var current_height: float = STAND_HEIGHT

const STAND_HEAD_Y: float = 1.62
const SNEAK_HEAD_Y: float = 1.27
const LOW_HEAD_Y: float = 0.4

# Скорости (м/с)
const SPEED_WALK: float = 4.3
const SPEED_SPRINT: float = 5.6
const SPEED_SNEAK: float = 1.3
const SPEED_SWIM: float = 2.2
const SPEED_WADE: float = 1.95
const SPEED_FAST_SWIM: float = 3.9

# Физика
const GRAVITY: float = 32.0
const TERMINAL_VELOCITY: float = -78.4
const JUMP_VELOCITY: float = 8.95
const JUMP_REPEAT_DELAY: float = 0.15
const SWIM_UP_VELOCITY: float = 3.0
const SWIM_DOWN_VELOCITY: float = -2.4
const WATER_SINK_SPEED: float = -0.85
var jump_cooldown := 0.0
var is_swimming := false
var is_crawling := false
var sprint_blocked := false
var movement_sprinting := false
var mouse_released := false
var bob_strength := 0.0

# Кастомный флаг нахождения на полу
var on_floor: bool = false

# Спринт на двойное W
var last_w_press_time: int = -1000
var is_sprint_active: bool = false

# Покачивание камеры (View Bobbing)
var distance_walked: float = 0.0
var bob_offset_y: float = 0.0
var bob_offset_x: float = 0.0

# FOV
var normal_fov: float = 75.0
var settings = preload("res://game_settings.gd").new()
var settings_menu = preload("res://settings_menu.gd").new()

# Рамка выделения блока и выбор блока (Хотбар / Инвентарь)
var swing_tween: Tween
var hand_pivot: Node3D = null
var explorer = preload("res://explorer.gd").new()
var pack = preload("res://pack_ui.gd").new()
var held_mesh: MeshInstance3D
var displayed_id := -1
var equip_offset := 0.0
var sway := Vector2.ZERO
const HAND_IDLE_POS := Vector3(0.29, -0.275, -0.61)
const HAND_IDLE_ROT := Vector3(24, 22, -12)
var is_loading: bool = true
var is_inventory_open: bool = false
var inventory: Array = []
var craft_input: Array = []
var workbench_grid: Array = []
var using_bench := false
var using_furnace := false
var active_furnace := {}
var furnace_refresh := 0.0
var craft_result: Dictionary = {"id": 0, "count": 0}
var held_item: Dictionary = {"id": 0, "count": 0}
var hotbar: Array = []
var active_hotbar_slot := 0
var selection_box: MeshInstance3D = null
const Mining = preload("res://mining.gd")
const Cracks = preload("res://mining_cracks.gd")
var mining_overlay: MeshInstance3D
var mining_armed := false
var mining_target := Vector3i.ZERO
var mining_id := -1
var mining_slot := -1
var mining_tool := -1
var mining_progress := 0.0
var mining_cooldown := 0.0
var mining_stage := -1
var mining_swing := 0.0
const Survival = preload("res://survival.gd")
var vitals := Survival.new()
var respawning := false
var spawn_protected := false
var water_crossed := false
var eat_armed := false
var eat_progress := 0.0
var eat_slot := -1
var eat_id := -1
var leaf_harvests := 0

# Звуки шагов и блоков
var sfx_footsteps = AudioStreamPlayer.new()
var sfx_blocks = AudioStreamPlayer.new()
var snd_grass: AudioStream = null
var snd_stone: AudioStream = null
var last_step_distance: float = 0.0

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	settings.load_settings()

	snd_grass = _load_audio_stream("res://grass_step.ogg")
	snd_stone = _load_audio_stream("res://stone_step.ogg")
	add_child(sfx_footsteps)
	add_child(sfx_blocks)
	
	# Отключаем физическую коллизию с телами, но оставляем слой для Area3D (дропы)
	collision_mask = 0
	if collision_shape:
		collision_shape.disabled = false
		collision_shape.shape = collision_shape.shape.duplicate()
	
	# Поиск воксельного мира в сцене
	if get_parent() and get_parent().has_method("get_block_id"):
		world = get_parent()
	elif get_tree() and get_tree().current_scene and get_tree().current_scene.has_method("get_block_id"):
		world = get_tree().current_scene

	if camera != null:
		camera.fov = normal_fov
		if ray_cast == null:
			ray_cast = RayCast3D.new()
			ray_cast.name = "RayCast3D"
			camera.add_child(ray_cast)
			raycast = ray_cast
	if ray_cast:
		ray_cast.target_position = Vector3(0, 0, -5.0)
		ray_cast.collide_with_areas = false
		ray_cast.collide_with_bodies = true
		ray_cast.add_exception(self)
		ray_cast.enabled = true

	# Инициализация руки от первого лица (Viewmodel)
	if camera != null:
		setup_viewmodel()

	# Программное создание черной рамки SelectionBox и добавление в корень мира
	selection_box = _create_selection_box()
	mining_overlay = Cracks.build()
	selection_box.add_child(mining_overlay)
	var world_root: Node = get_parent() if get_parent() else get_tree().current_scene
	if world_root:
		world_root.add_child.call_deferred(selection_box)

	for group in ["hotbar", "inventory", "craft", "bench"]:
		var cells := slots(group)
		var capacity: int = {"hotbar": 9, "inventory": 27, "craft": 4, "bench": 9}[group]
		for i in range(capacity):
			cells.append(_empty())
	hotbar[0] = {"id": 1, "count": 64}
	hotbar[1] = {"id": 2, "count": 32}
	hotbar[2] = {"id": 7, "count": 16}
	inventory[26] = {"id": Items.FRUIT, "count": 6}
	pack.name = "PackUI"
	add_child(pack)
	pack.setup(self)
	settings_menu.name = "SettingsMenu"
	add_child(settings_menu)
	settings_menu.setup(self, settings)
	apply_settings.call_deferred()

	# Экран загрузки мира (Building Terrain)
	var loading_ui := CanvasLayer.new()
	loading_ui.name = "LoadingUI"
	loading_ui.layer = 10

	var loading_bg := ColorRect.new()
	loading_bg.color = Color(0.1, 0.1, 0.1, 1.0)
	loading_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading_ui.add_child(loading_bg)

	var loading_label := Label.new()
	loading_label.text = "Generating World..."
	loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	loading_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading_label.add_theme_font_size_override("font_size", 32)
	loading_bg.add_child(loading_label)

	add_child(loading_ui)

	_update_inventory_ui.call_deferred()

func finish_loading() -> void:
	is_loading = false
	if respawning:
		respawning = false
		pack.hide_death()
		mouse_released = false
		hand_pivot.show()
		pack.show_pack(false,false)
		pack.refresh_vitals()
		_update_inventory_ui()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if has_node("LoadingUI"):
		get_node("LoadingUI").queue_free()

func _load_audio_stream(audio_path: String) -> AudioStream:
	var f := FileAccess.open(audio_path, FileAccess.READ)
	if f == null or f.get_length() < 4:
		return null
	if f.get_buffer(4).get_string_from_ascii() != "OggS":
		return null
	if FileAccess.file_exists(audio_path + ".import") and ResourceLoader.exists(audio_path):
		var imported := load(audio_path) as AudioStream
		if imported != null:
			return imported
	return AudioStreamOggVorbis.load_from_file(ProjectSettings.globalize_path(audio_path))

func _play_sfx(sfx_player: AudioStreamPlayer, stream: AudioStream) -> void:
	if stream == null:
		return
	sfx_player.stream = stream
	sfx_player.pitch_scale = randf_range(0.8, 1.2)
	sfx_player.play()

func _create_selection_box() -> MeshInstance3D:
	var box_inst := MeshInstance3D.new()
	box_inst.name = "SelectionBox"
	box_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	var h: float = 1.01 * 0.5
	var corners := [
		Vector3(-h, -h, -h),
		Vector3( h, -h, -h),
		Vector3( h, -h,  h),
		Vector3(-h, -h,  h),
		Vector3(-h,  h, -h),
		Vector3( h,  h, -h),
		Vector3( h,  h,  h),
		Vector3(-h,  h,  h)
	]
	var edges := [
		0, 1,  1, 2,  2, 3,  3, 0,
		4, 5,  5, 6,  6, 7,  7, 4,
		0, 4,  1, 5,  2, 6,  3, 7
	]
	for idx in edges:
		st.add_vertex(corners[idx])

	var line_mat := StandardMaterial3D.new()
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_mat.albedo_color = Color(0, 0, 0, 0.8)
	line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line_mat.no_depth_test = false
	line_mat.render_priority = 1

	var line_mesh := st.commit()
	line_mesh.surface_set_material(0, line_mat)
	box_inst.mesh = line_mesh
	box_inst.hide()
	return box_inst

const Items = preload("res://craft_items.gd")
const Crafting = preload("res://crafting.gd")
const STACK_LIMIT := 64
const LOG := 5
const PINE_LOG := 14
const BEDROCK := 19
const PLANKS := 3
const BENCH := 9

func _empty() -> Dictionary:
	return {"id": 0, "count": 0}

func slots(group: String) -> Array:
	match group:
		"inventory": return inventory
		"hotbar": return hotbar
		"craft": return craft_input
		"bench": return workbench_grid
		"furnace_input": return active_furnace.get("input", [])
		"furnace_fuel": return active_furnace.get("fuel", [])
	return []

# Fill partial stacks first. Keep any overflow with its original owner.
func _deposit(stack: Dictionary, destinations: Array) -> void:
	if stack.count <= 0:
		return
	for fill_empty in [false, true]:
		for group in destinations:
			for cell in group:
				if is_same(cell, stack):
					continue
				if (cell.count == 0) != fill_empty:
					continue
				if cell.count > 0 and cell.id != stack.id:
					continue
				var amount := mini(stack.count, Items.stack_limit(stack.id) - cell.count)
				if amount <= 0:
					continue
				cell.id = stack.id
				if Items.is_tool_item(stack.id):
					cell.durability = Items.durability(stack)
				else:
					cell.erase("durability")
				cell.count += amount
				stack.count -= amount
				if stack.count == 0:
					stack.id = 0
					stack.erase("durability")
					return

func slot_click(group: String, index: int, right: bool, quick: bool) -> void:
	if not is_inventory_open:
		return
	if group == "result":
		_take_result(quick and not right)
	else:
		var cells := slots(group)
		if index < 0 or index >= cells.size():
			return
		var cell: Dictionary = cells[index]
		if quick and not right and held_item.count == 0:
			var targets := [inventory] if group == "hotbar" else [hotbar]
			if group in ["craft", "bench", "furnace_input", "furnace_fuel"]:
				targets = [hotbar, inventory]
			_deposit(cell, targets)
		elif held_item.count == 0:
			if cell.count > 0:
				var amount := ceili(cell.count / 2.0) if right else int(cell.count)
				held_item = cell.duplicate()
				held_item.count = amount
				cell.count -= amount
				if cell.count == 0:
					cells[index] = _empty()
		elif cell.count == 0 or cell.id == held_item.id:
			var amount := mini(1 if right else held_item.count, Items.stack_limit(held_item.id) - cell.count)
			if amount <= 0:
				if not right and Items.is_tool_item(cell.id):
					cells[index] = held_item
					held_item = cell
				_update_inventory_ui()
				return
			cell.id = held_item.id
			if Items.is_tool_item(held_item.id):
				cell.durability = Items.durability(held_item)
			else:
				cell.erase("durability")
			cell.count += amount
			held_item.count -= amount
			if held_item.count == 0:
				held_item = _empty()
		elif not right:
			cells[index] = held_item
			held_item = cell
	_update_inventory_ui()

func _check_recipe() -> void:
	if using_furnace:
		craft_result = active_furnace.output[0].duplicate()
	else:
		craft_result = Crafting.match_recipe(workbench_grid if using_bench else craft_input, 3 if using_bench else 2)

func _capacity(id: int) -> int:
	var total := 0
	for cells in [hotbar, inventory]:
		for cell in cells:
			if cell.count == 0 or cell.id == id:
				total += maxi(0, Items.stack_limit(id) - cell.count)
	return total

func _take_result(quick := false) -> void:
	_check_recipe()
	while craft_result.count > 0:
		var product := craft_result.duplicate()
		if quick:
			if _capacity(product.id) < product.count:
				return
			_deposit(product, [hotbar, inventory])
		else:
			if held_item.count > 0 and held_item.id != product.id:
				return
			if held_item.count + product.count > Items.stack_limit(product.id):
				return
			held_item.id = product.id
			if Items.is_tool_item(product.id):
				held_item.durability = Items.durability(product)
			else:
				held_item.erase("durability")
			held_item.count += product.count
		if using_furnace:
			active_furnace.output[0] = _empty()
		else:
			for cell in (workbench_grid if using_bench else craft_input):
				if cell.count > 0:
					cell.count -= 1
					if cell.count == 0:
						cell.id = 0
						cell.erase("durability")
		_check_recipe()
		if not quick:
			return

func fill_recipe(index: int) -> bool:
	if not is_inventory_open or using_furnace or held_item.count > 0:
		return false
	var recipes := Crafting.recipes()
	if index < 0 or index >= recipes.size():
		return false
	var cells := workbench_grid if using_bench else craft_input
	var width := 3 if using_bench else 2
	var pattern: Array = recipes[index].pattern
	if pattern.size() > width or pattern[0].size() > width:
		return false
	for cell in cells:
		if cell.count > 0:
			return false
	var sources := hotbar + inventory
	var counts: Array[int] = []
	for cell in sources:
		counts.append(cell.count)
	var plan := []
	for y in range(pattern.size()):
		for x in range(pattern[y].size()):
			var wanted: int = pattern[y][x]
			if wanted == 0:
				continue
			var found := -1
			for i in range(sources.size()):
				if counts[i] > 0 and Crafting.accepts(wanted, sources[i].id):
					found = i
					break
			if found == -1:
				return false
			counts[found] -= 1
			plan.append([y * width + x, found, sources[found].id])
	for entry in plan:
		cells[entry[0]] = {"id":entry[2], "count":1}
		sources[entry[1]].count -= 1
		if sources[entry[1]].count == 0:
			sources[entry[1]].id = 0
	_update_inventory_ui()
	return true

func _update_inventory_ui() -> void:
	if is_inventory_open:
		_check_recipe()
	pack.refresh()
	var selected: int = hotbar[active_hotbar_slot].id
	if selected != displayed_id and held_mesh:
		displayed_id = selected
		pack.announce(selected)
		held_mesh.mesh = world.mesh_library.get_item_mesh(selected) if selected > 0 and world else null
		held_mesh.visible = held_mesh.mesh != null
		held_mesh.scale = Vector3.ONE * 0.155
		if selected == 7 or selected >= Items.STICK and not Items.is_block(selected):
			held_mesh.scale = Vector3.ONE * 0.26
		equip_offset = 0.075

func add_to_inventory(id: int) -> bool:
	if vitals.dead or respawning:
		return false
	var stack := {"id": 1 if id == 0 else id, "count": 1}
	_deposit(stack, [hotbar, inventory])
	if stack.count > 0:
		return false
	_update_inventory_ui()
	return true

func _pickup_item(item_id: int) -> void:
	add_to_inventory(item_id)

func _toggle_inventory(bench := false, furnace := false) -> void:
	if vitals.dead or respawning:
		return
	_cancel_eating()
	_cancel_mining()
	if is_inventory_open:
		_deposit(held_item, [hotbar, inventory])
		if held_item.count > 0:
			_update_inventory_ui()
			pack.prompt.text = "Нет места. Положи предмет в слот"
			return
		# Leftover ingredients stay in their grid when the backpack is full.
		if not using_furnace:
			for cell in (workbench_grid if using_bench else craft_input):
				_deposit(cell, [hotbar, inventory])
		else:
			world.save_furnaces()
	is_inventory_open = not is_inventory_open
	using_bench = is_inventory_open and bench
	using_furnace = is_inventory_open and furnace
	if not using_furnace:
		active_furnace = {}
	is_sprint_active = false
	sprint_blocked = false
	last_w_press_time = -1000
	mouse_released = is_inventory_open
	hand_pivot.visible = not is_inventory_open
	selection_box.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if is_inventory_open else Input.MOUSE_MODE_CAPTURED
	pack.show_pack(is_inventory_open, using_bench, using_furnace)
	_update_inventory_ui()

func _input(event: InputEvent) -> void:
	if event.is_action_released("break_block"):
		_cancel_mining()
	if event.is_action_released("place_block"):
		_cancel_eating()
	if is_loading or vitals.dead:
		return
	var escape: bool = event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_ESCAPE or event.keycode == KEY_ESCAPE)
	if escape:
		if is_inventory_open:
			_toggle_inventory()
		else:
			_cancel_mining()
			settings_menu.show_pause()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("inventory") or event.is_action_pressed("inventory_alt"):
		_toggle_inventory()
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if is_loading or is_inventory_open or settings_menu.open or vitals.dead:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		sway = (sway + event.relative * 0.00045).clamp(Vector2(-0.028,-0.025), Vector2(0.028,0.025))
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotate_x(event.relative.y * mouse_sensitivity * (1.0 if settings.values.invert_y else -1.0))
		head.rotation.x = clamp(head.rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))
	if mouse_released and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		mouse_released = false
		return
	if event.is_action_pressed("hotbar_previous"):
		_cancel_eating()
		_reset_mining_progress()
		active_hotbar_slot = (active_hotbar_slot - 1 + 9) % 9
		_update_inventory_ui()
	elif event.is_action_pressed("hotbar_next"):
		_cancel_eating()
		_reset_mining_progress()
		active_hotbar_slot = (active_hotbar_slot + 1) % 9
		_update_inventory_ui()
	elif event.is_action_pressed("break_block") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if not event.is_echo():
			_cancel_eating()
			mining_armed = true
	elif event.is_action_pressed("place_block") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not event.is_echo():
		if _can_eat():
			_cancel_mining()
			eat_armed = true
		else:
			_place_target()
	else:
		for i in range(9):
			if event.is_action_pressed("hotbar_" + str(i + 1)):
				_cancel_eating()
				_reset_mining_progress()
				active_hotbar_slot = i
				_update_inventory_ui()
				break

	if event.is_action_pressed("move_forward") and not mouse_released and settings.values.double_tap_sprint:
		var now := Time.get_ticks_msec()
		if now - last_w_press_time < 250:
			is_sprint_active = true
			sprint_blocked = false
		last_w_press_time = now
	if event.is_action_released("move_forward"):
		is_sprint_active = false
		sprint_blocked = false

func _reset_mining_progress() -> void:
	mining_id = -1
	mining_progress = 0.0
	mining_stage = -1
	mining_swing = 0.0
	if mining_overlay:
		mining_overlay.hide()
	if pack and pack.aim:
		pack.show_mining(0.0, false)

func _cancel_mining() -> void:
	if not mining_armed and mining_id == -1 and mining_cooldown <= 0.0:
		return
	mining_armed = false
	mining_cooldown = 0.0
	_reset_mining_progress()

func _mining_tick(delta: float, hit: Dictionary, pressed: bool) -> void:
	if not pressed or not world:
		_cancel_mining()
		return
	mining_cooldown = maxf(0.0, mining_cooldown - delta)
	if not hit.hit or not Mining.breakable(hit.id) or hit.block_pos.y < 0:
		_reset_mining_progress()
		return
	var pos: Vector3i = hit.block_pos
	var id: int = hit.id
	var item: Dictionary = hotbar[active_hotbar_slot]
	var tool: int = item.id if item.count > 0 else 0
	if mining_id != id or mining_target != pos or mining_slot != active_hotbar_slot or mining_tool != tool:
		_reset_mining_progress()
		mining_target = pos
		mining_id = id
		mining_slot = active_hotbar_slot
		mining_tool = tool
	if mining_cooldown > 0.0:
		return
	# Large frame gaps do not award an instant block after a pause/stall.
	var dt := minf(delta, 0.10)
	mining_progress = minf(1.0, mining_progress + dt / Mining.seconds(id, tool))
	mining_swing -= dt
	if mining_swing <= 0.0:
		swing_hand()
		mining_swing = 0.28
	var stage := mini(Cracks.STAGES - 1, floori(mining_progress * Cracks.STAGES))
	if stage != mining_stage and mining_overlay:
		mining_stage = stage
		mining_overlay.material_override.set_shader_parameter("fractures", Cracks.textures()[stage])
		mining_overlay.show()
	pack.show_mining(mining_progress, not Mining.can_harvest(id, tool))
	if mining_progress >= 1.0:
		_break_mined_block(pos, id, item)
		_reset_mining_progress()
		mining_cooldown = 0.16

func _break_mined_block(pos: Vector3i, id: int, item: Dictionary) -> bool:
	if vitals.dead or respawning:
		return false
	if not world or not Mining.breakable(id) or pos.y < 0 or world.get_block_id(Vector3(pos)) != id:
		return false
	if id == Items.FURNACE and not world.empty_furnace(pos):
		pack.notify("Сначала освободи печь")
		return false
	world.set_block_id(Vector3(pos), -1)
	# Unloaded chunks report stone, but edits cannot change their contents.
	if world.get_block_id(Vector3(pos)) != -1:
		return false
	var tool: int = item.id if item.count > 0 else 0
	var drop_id := Mining.drop_id(id, tool)
	if id in [6,15]:
		leaf_harvests += 1
		if leaf_harvests % 3 == 0:
			drop_id = Items.FRUIT # Replace the leaf drop, preventing an infinite place/break food loop.
	if drop_id >= 0:
		_spawn_resource(pos,drop_id)
	# Wear is applied only after the world confirms removal.
	var wear := Mining.wear_cost(id, tool)
	if wear > 0:
		var left := Items.durability(item) - wear
		if left <= 0:
			item.clear()
			item.merge(_empty())
			_update_inventory_ui()
			pack.notify("Инструмент сломался")
		else:
			item.durability = left
			_update_inventory_ui()
	_play_sfx(sfx_blocks, snd_stone if id in [2,13,16,17,18,Items.BRICKS,Items.FURNACE] else snd_grass)
	return true

func _spawn_resource(pos: Vector3i, drop_id: int) -> void:
	var drop = preload("res://item_drop.gd").new()
	drop.block_id = drop_id
	if "mesh_library" in world:
		drop.mesh_library = world.mesh_library
	var root_node = get_tree().current_scene if get_tree().current_scene else get_parent()
	root_node.add_child(drop)
	drop.global_position = Vector3(pos) + Vector3(0.5, 0.5, 0.5)
	drop.apply_central_impulse(Vector3(randf_range(-2, 2), 3, randf_range(-2, 2)))

func _place_target() -> void:
	if vitals.dead or respawning:
		return
	_cancel_eating()
	_cancel_mining()
	var hit_res = raycast_voxel(5.0)
	if hit_res.hit:
		var target_pos: Vector3i = hit_res.block_pos
		var target_block: int = hit_res.id
		if target_block == BENCH:
			_toggle_inventory(true)
			return

		if target_block == Items.FURNACE and world:
			active_furnace = world.get_furnace(target_pos)
			_toggle_inventory(false, true)
			return

		if active_hotbar_slot >= 0 and active_hotbar_slot < hotbar.size():
			var active_item = hotbar[active_hotbar_slot]
			if active_item.id != 0 and Items.is_block(active_item.id):
				var place_grid_pos: Vector3i = hit_res.place_pos
				if world and world.get_block_id(Vector3(place_grid_pos)) in [-1, 8] and (active_item.id == 7 or not _overlaps_player_aabb(place_grid_pos)):
					if world:
						world.set_block_id(Vector3(place_grid_pos), active_item.id)
					swing_hand()
					_play_sfx(sfx_blocks, snd_grass)
					active_item.count -= 1
					if active_item.count <= 0:
						hotbar[active_hotbar_slot] = {"id": 0, "count": 0}
					_update_inventory_ui()


func apply_settings() -> void:
	var opts: Dictionary = settings.values
	normal_fov = float(opts.fov)
	mouse_sensitivity = 0.003 * float(opts.sensitivity) / 100.0
	if settings_menu.open or is_loading:
		camera.fov = normal_fov
	if not opts.double_tap_sprint:
		is_sprint_active = false
		last_w_press_time = -1000
	Engine.max_fps = int(opts.max_fps)
	var viewport := get_viewport()
	match int(opts.msaa):
		2: viewport.msaa_3d = Viewport.MSAA_2X
		4: viewport.msaa_3d = Viewport.MSAA_4X
		_: viewport.msaa_3d = Viewport.MSAA_DISABLED
	if DisplayServer.get_name() != "headless":
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if opts.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		var current_mode := DisplayServer.window_get_mode()
		if (current_mode in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]) != bool(opts.fullscreen):
			DisplayServer.window_set_mode(mode)
		var sync := DisplayServer.VSYNC_ENABLED if opts.vsync else DisplayServer.VSYNC_DISABLED
		if DisplayServer.window_get_vsync_mode() != sync:
			DisplayServer.window_set_vsync_mode(sync)
	AudioServer.set_bus_mute(0, int(opts.master_volume) == 0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(opts.master_volume) / 100.0, 0.0001)))
	var sfx_db := linear_to_db(maxf(float(opts.effects_volume) / 100.0, 0.0001))
	sfx_footsteps.volume_db = sfx_db
	sfx_blocks.volume_db = sfx_db
	if world and world.has_method("apply_graphics"):
		world.apply_graphics(int(opts.render_distance), bool(opts.shadows), float(opts.brightness) / 100.0)
	if pack and pack.bar:
		pack.apply_preferences()

func swing_hand() -> void:
	if swing_tween and swing_tween.is_valid():
		swing_tween.kill()
	swing_tween = create_tween().set_trans(Tween.TRANS_SINE)
	swing_tween.tween_property(hand_pivot, "position", Vector3(0.17, -0.22, -0.72), 0.095)
	swing_tween.parallel().tween_property(hand_pivot, "rotation_degrees", Vector3(14, 43, -26), 0.095)
	swing_tween.tween_property(hand_pivot, "position", HAND_IDLE_POS, 0.155)
	swing_tween.parallel().tween_property(hand_pivot, "rotation_degrees", HAND_IDLE_ROT, 0.155)

func setup_viewmodel() -> void:
	hand_pivot = Node3D.new()
	hand_pivot.name = "HandPivot"
	camera.add_child(hand_pivot)
	hand_pivot.position = HAND_IDLE_POS
	hand_pivot.rotation_degrees = HAND_IDLE_ROT
	explorer.build_hand(hand_pivot)
	held_mesh = MeshInstance3D.new()
	held_mesh.name = "HeldItem"
	held_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	held_mesh.position = Vector3(-0.025, 0.125, -0.13)
	held_mesh.rotation_degrees = Vector3(-25, 7, 6)
	hand_pivot.add_child(held_mesh)

func _can_fit_height(height: float) -> bool:
	var half_w := PLAYER_WIDTH * 0.5
	var lo := global_position + Vector3(-half_w + 0.0001, 0.0001, -half_w + 0.0001)
	var hi := global_position + Vector3(half_w - 0.0001, height, half_w - 0.0001)
	return get_intersecting_blocks(lo, hi).is_empty()

func _is_sneaking() -> bool:
	return not is_swimming and not is_crawling and current_height < STAND_HEIGHT - 0.01

func _is_sprinting() -> bool:
	return movement_sprinting

func _set_pose(height: float) -> void:
	# Collision changes immediately; only the camera eases between eye levels.
	if is_equal_approx(height, current_height):
		return
	current_height = height
	if collision_shape and collision_shape.shape is BoxShape3D:
		collision_shape.shape.size = Vector3(PLAYER_WIDTH, height, PLAYER_WIDTH)
		collision_shape.position.y = height * 0.5

func _water_at(height: float) -> bool:
	return world != null and world.get_block_id(global_position + Vector3.UP * height) == 8

func _has_support(pos: Vector3, depth := 0.045) -> bool:
	var half_w := PLAYER_WIDTH * 0.5
	return not get_intersecting_blocks(pos + Vector3(-half_w, -depth, -half_w),
		pos + Vector3(half_w, 0, half_w)).is_empty()

func get_intersecting_blocks(aabb_min: Vector3, aabb_max: Vector3) -> Array:
	var result = []
	if world == null or not world.has_method("get_block_id"):
		return result

	var min_bx = int(floor(aabb_min.x))
	var max_bx = int(floor(aabb_max.x - 0.0001))
	var min_by = int(floor(aabb_min.y))
	var max_by = int(floor(aabb_max.y - 0.0001))
	var min_bz = int(floor(aabb_min.z))
	var max_bz = int(floor(aabb_max.z - 0.0001))

	for bx in range(min_bx, max_bx + 1):
		for by in range(min_by, max_by + 1):
			for bz in range(min_bz, max_bz + 1):
				var block_pos = Vector3i(bx, by, bz)
				var id: int = world.get_block_id(Vector3(block_pos))
				if id != -1 and id != 8 and id != 7:
					result.append(block_pos)
	return result

# Clamp a crouched step at the platform edge instead of abruptly cancelling
# the whole step. Both axes use the already-resolved position.
func _edge_motion(pos: Vector3, motion: Vector3) -> Vector3:
	if _has_support(pos + motion, 0.08):
		return motion
	var lo := 0.0
	var hi := 1.0
	for i in range(7):
		var mid := (lo + hi) * 0.5
		if _has_support(pos + motion * mid, 0.08):
			lo = mid
		else:
			hi = mid
	return motion * lo

func move_aabb(motion: Vector3, guard_edge := false) -> bool:
	var pos := global_position
	var half_w := PLAYER_WIDTH * 0.5
	var wall := false
	for axis in [0, 2]:
		var amount: float = motion[axis]
		if absf(amount) < 0.000001:
			continue
		var step := Vector3.ZERO
		step[axis] = amount
		if guard_edge and on_floor:
			step = _edge_motion(pos, step)
			if absf(step[axis] - amount) > 0.0001:
				velocity[axis] = 0.0
		pos += step
		var blocks := get_intersecting_blocks(pos - Vector3(half_w, 0, half_w),
			pos + Vector3(half_w, current_height, half_w))
		if not blocks.is_empty():
			var bound := INF if amount > 0 else -INF
			for b: Vector3i in blocks:
				bound = minf(bound, float(b[axis])) if amount > 0 else maxf(bound, float(b[axis] + 1))
			pos[axis] = bound - half_w if amount > 0 else bound + half_w
			velocity[axis] = 0.0
			wall = true
	global_position = pos
	if on_floor and not _has_support(pos):
		on_floor = false
	return wall

func _move_vertical(distance: float) -> void:
	# Subdivide fast falls so a thin obstacle cannot be skipped.
	var half_w := PLAYER_WIDTH * 0.5
	var steps := maxi(1, ceili(absf(distance) / 0.4))
	var dy := distance / steps
	on_floor = false
	if absf(distance) < 0.000001:
		on_floor = _has_support(global_position)
		return
	for i in range(steps):
		var next := global_position + Vector3.UP * dy
		if world and world.get_block_id(next + Vector3.UP * 0.05) == 8:
			water_crossed = true
		var blocks := get_intersecting_blocks(next - Vector3(half_w, 0, half_w),
			next + Vector3(half_w, current_height, half_w))
		if blocks.is_empty():
			global_position = next
			continue
		if dy > 0.0:
			var ceiling := INF
			for b: Vector3i in blocks:
				ceiling = minf(ceiling, float(b.y))
			global_position.y = ceiling - current_height
		else:
			var floor_y := -INF
			for b: Vector3i in blocks:
				floor_y = maxf(floor_y, float(b.y + 1))
			global_position.y = floor_y
			on_floor = true
		velocity.y = 0.0
		return

func _physics_process(delta: float) -> void:
	if vitals.dead:
		return
	if is_loading:
		velocity = Vector3.ZERO
		return

	if global_position.y < -5.0:
		_hurt(vitals.health,"Падение за пределы мира")
		return

	# Opening a panel disables controls but never stops gravity or inertia.
	var controls := not is_inventory_open and not mouse_released
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back") if controls else Vector2.ZERO
	var wants_sneak := controls and Input.is_action_pressed("sneak")
	var wants_jump := controls and Input.is_action_pressed("jump")
	var sprint_key := controls and Input.is_action_pressed("sprint")
	var forward := input_dir.y < -0.1
	var in_water := _water_at(0.08) or _water_at(0.55)
	var deep_water := in_water and (_water_at(1.1) or (is_swimming and _water_at(0.4)))
	if not forward:
		is_sprint_active = false
		sprint_blocked = false
	if not sprint_key:
		sprint_blocked = false
	var sprint_requested := forward and (sprint_key or is_sprint_active) and not sprint_blocked and vitals.hunger > Survival.SPRINT_MIN
	if wants_sneak and not in_water:
		is_sprint_active = false
		sprint_requested = false

	is_swimming = deep_water and vitals.hunger > Survival.SPRINT_MIN and (sprint_requested or (is_swimming and forward))
	is_crawling = false
	if is_swimming:
		_set_pose(LOW_HEIGHT)
	elif not _can_fit_height(SNEAK_HEIGHT):
		if _can_fit_height(LOW_HEIGHT):
			is_crawling = true
			_set_pose(LOW_HEIGHT)
	elif (wants_sneak and not in_water) or not _can_fit_height(STAND_HEIGHT):
		_set_pose(SNEAK_HEIGHT)
	else:
		_set_pose(STAND_HEIGHT)

	var sneaking := _is_sneaking()
	movement_sprinting = (sprint_requested or is_swimming) and not sneaking and not is_crawling and (not in_water or is_swimming)
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized() * input_dir.length()
	var speed := SPEED_WALK
	if in_water:
		speed = SPEED_FAST_SWIM if is_swimming else (SPEED_SWIM if deep_water else SPEED_WADE)
	elif sneaking or is_crawling:
		speed = SPEED_SNEAK
	elif movement_sprinting:
		speed = SPEED_SPRINT

	var start_pos := global_position
	jump_cooldown = maxf(0.0, jump_cooldown - delta)
	var was_grounded := on_floor and _has_support(global_position)
	var horizontal := Vector2(velocity.x, velocity.z)
	var target := Vector2(direction.x, direction.z) * speed
	# Air steering is weaker than ground steering and never adds unlimited speed.
	var blend := 1.0 - pow(0.546, delta * 20.0) if was_grounded else 1.0 - exp(-2.0 * delta)
	if in_water:
		blend = 1.0 - pow(0.8, delta * 20.0)
	elif not was_grounded and input_dir.is_zero_approx():
		blend = 1.0 - exp(-0.65 * delta)
	horizontal = horizontal.lerp(target, blend)

	var vertical_distance: float
	var jumped := false
	if in_water:
		var target_y := WATER_SINK_SPEED
		if is_swimming and forward:
			var view_forward := -camera.global_transform.basis.z
			target_y = view_forward.y * SPEED_FAST_SWIM
			# Pitch controls diving without making horizontal speed larger.
			horizontal *= lerpf(1.0, sqrt(maxf(0.0, 1.0 - view_forward.y * view_forward.y)), blend)
			horizontal = horizontal.limit_length(SPEED_FAST_SWIM * maxf(0.15, sqrt(maxf(0.0, 1.0 - view_forward.y * view_forward.y))))
		if wants_jump and not wants_sneak:
			target_y = SWIM_UP_VELOCITY
		elif wants_sneak and not wants_jump:
			target_y = SWIM_DOWN_VELOCITY
		velocity.y = lerpf(velocity.y, target_y, 1.0 - exp(-9.0 * delta))
		vertical_distance = velocity.y * delta
	else:
		if wants_jump and was_grounded and jump_cooldown <= 0.0 and not is_crawling:
			velocity.y = JUMP_VELOCITY
			jumped = true
			jump_cooldown = JUMP_REPEAT_DELAY
			if movement_sprinting and forward:
				horizontal += Vector2(direction.x, direction.z).normalized() * 1.6
			on_floor = false
		# Midpoint integration keeps jump height consistent at different tick rates.
		var next_vy := maxf(velocity.y - GRAVITY * delta, TERMINAL_VELOCITY)
		vertical_distance = (velocity.y + next_vy) * 0.5 * delta
		velocity.y = next_vy

	velocity.x = horizontal.x
	velocity.z = horizontal.y
	water_crossed = false
	_move_vertical(vertical_distance)
	var hit_wall := move_aabb(Vector3(velocity.x * delta, 0.0, velocity.z * delta),
		wants_sneak and not in_water and not is_crawling)
	if hit_wall and movement_sprinting and not in_water:
		sprint_blocked = true
		is_sprint_active = false
		movement_sprinting = false

	# Camera bob is driven by distance actually travelled, not attempted motion.
	var moved := Vector2(global_position.x - start_pos.x, global_position.z - start_pos.z).length()
	var fall_damage := vitals.fall_step(start_pos.y,global_position.y,was_grounded,on_floor,in_water or water_crossed or _water_at(0.05))
	if spawn_protected:
		if on_floor or in_water:
			spawn_protected = false
	elif fall_damage > 0.0:
		_hurt(fall_damage,"Падение с высоты")
		if vitals.dead:
			return
	var health_before := vitals.health
	vitals.tick(delta,moved,movement_sprinting,jumped)
	if vitals.health < health_before:
		pack.flash_damage()
	if vitals.dead:
		pack.refresh_vitals()
		_die("Голод")
		return
	pack.refresh_vitals()
	var stepping := on_floor and moved > 0.0001 and not in_water
	if stepping:
		distance_walked += moved
		if distance_walked - last_step_distance >= (0.9 if movement_sprinting else 1.25):
			last_step_distance = distance_walked
			if not sneaking and not is_crawling:
				var block_id: int = world.get_block_id(global_position - Vector3.UP * 0.1) if world else -1
				_play_sfx(sfx_footsteps, snd_stone if block_id == 2 else snd_grass)
	var bob_target := minf(moved / delta / SPEED_WALK, 1.2) if stepping and settings.values.view_bob else 0.0
	bob_strength = lerpf(bob_strength, bob_target, 1.0 - exp(-12.0 * delta))
	var eye_y := LOW_HEAD_Y if is_swimming or is_crawling else (SNEAK_HEAD_Y if sneaking else STAND_HEAD_Y)
	head.position.y = minf(lerpf(head.position.y, eye_y, 1.0 - exp(-14.0 * delta)), current_height - 0.08)
	bob_offset_y = sin(distance_walked * 3.0) * 0.035 * bob_strength
	bob_offset_x = sin(distance_walked * 1.5) * 0.025 * bob_strength
	camera.position.y = lerpf(camera.position.y, bob_offset_y, 1.0 - exp(-14.0 * delta))
	camera.position.x = lerpf(camera.position.x, bob_offset_x, 1.0 - exp(-14.0 * delta))
	var target_fov := minf(normal_fov + 10.0, 120.0) if movement_sprinting and settings.values.dynamic_fov else normal_fov
	camera.fov = lerpf(camera.fov, target_fov, 1.0 - exp(-8.0 * delta))

func _process(delta: float) -> void:
	if is_loading or vitals.dead:
		return
	if is_inventory_open:
		if using_furnace:
			furnace_refresh -= delta
			if furnace_refresh <= 0.0:
				furnace_refresh = 0.12
				_check_recipe()
				pack.refresh()
		pack.animate(delta)
		return
	_eating_tick(delta,eat_armed and Input.is_action_pressed("place_block") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not mouse_released and not settings_menu.open)
	sway = sway.lerp(Vector2.ZERO, 1.0 - exp(-9.0 * delta))
	equip_offset = move_toward(equip_offset, 0, delta * 0.52)
	if not swing_tween or not swing_tween.is_running():
		var speed := minf(Vector2(velocity.x, velocity.z).length() / SPEED_WALK, 1.0)
		var bob := Vector3(cos(distance_walked * 2.2) * 0.014, sin(distance_walked * 4.4) * 0.012, 0) * speed
		var target := HAND_IDLE_POS + bob + Vector3(-sway.x, sway.y - equip_offset, 0)
		hand_pivot.position = hand_pivot.position.lerp(target, 1.0 - exp(-18.0 * delta))

	# Обновление позиции черной рамки SelectionBox по воксельному рейкасту
	if selection_box and selection_box.is_inside_tree():
		var hit_res = raycast_voxel(5.0)
		_mining_tick(delta, hit_res, mining_armed and not eat_armed and Input.is_action_pressed("break_block") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not mouse_released and not settings_menu.open)
		if hit_res.hit:
			var torch: bool = hit_res.id == 7
			selection_box.scale = Vector3(0.16, 0.625, 0.16) if torch else Vector3.ONE
			selection_box.global_position = Vector3(hit_res.block_pos) + Vector3(0.5, 0.3125 if torch else 0.5, 0.5)
			selection_box.show()
		else:
			selection_box.hide()

func raycast_voxel(max_dist: float = 5.0) -> Dictionary:
	if not world or not camera or not world.has_method("get_block_id"):
		return {"hit": false}

	var origin: Vector3 = camera.global_position
	var dir: Vector3 = -camera.global_transform.basis.z.normalized()

	var step_size: float = 0.05
	var steps: int = int(max_dist / step_size)
	var prev_pos := Vector3i(int(floor(origin.x)), int(floor(origin.y)), int(floor(origin.z)))
	var entry_pos := prev_pos
	var block_id: int = world.get_block_id(Vector3(prev_pos))

	for i in range(1, steps + 1):
		var p: Vector3 = origin + dir * (i * step_size)
		var block_pos := Vector3i(int(floor(p.x)), int(floor(p.y)), int(floor(p.z)))
		if block_pos != prev_pos:
			entry_pos = prev_pos
			prev_pos = block_pos
			block_id = world.get_block_id(Vector3(block_pos))
			if block_id != -1 and block_id != 8 and block_id != 7:
				return {"hit": true, "block_pos": block_pos, "place_pos": entry_pos,
					"normal": Vector3(entry_pos - block_pos), "id": block_id}
		if block_id == 7:
			var local := p - Vector3(block_pos)
			if AABB(Vector3(0.42, 0, 0.42), Vector3(0.16, 0.625, 0.16)).has_point(local):
				return {"hit": true, "block_pos": block_pos, "place_pos": entry_pos,
					"normal": Vector3(entry_pos - block_pos), "id": block_id}

	return {"hit": false}

func _is_raycast_hitting_gridmap() -> bool:
	return raycast_voxel(5.0).hit

func _get_raycast_grid_pos(normal_offset: float) -> Vector3i:
	var hit = raycast_voxel(5.0)
	if hit.hit:
		return hit.place_pos if normal_offset > 0.0 else hit.block_pos
	return Vector3i.ZERO

func _overlaps_player_aabb(cell: Vector3i) -> bool:
	var half_w: float = PLAYER_WIDTH / 2.0
	var p_min = Vector3(global_position.x - half_w + 0.001, global_position.y + 0.001, global_position.z - half_w + 0.001)
	var p_max = Vector3(global_position.x + half_w - 0.001, global_position.y + current_height - 0.001, global_position.z + half_w - 0.001)
	var b_min = Vector3(cell)
	var b_max = Vector3(cell) + Vector3.ONE
	return (p_min.x < b_max.x and p_max.x > b_min.x) and \
		(p_min.y < b_max.y and p_max.y > b_min.y) and \
		(p_min.z < b_max.z and p_max.z > b_min.z)

# Raycast логика для взаимодействия с блоками
func get_targeted_collider() -> Object:
	if ray_cast and ray_cast.is_colliding():
		return ray_cast.get_collider()
	return null

func get_targeted_point() -> Vector3:
	if ray_cast and ray_cast.is_colliding():
		return ray_cast.get_collision_point()
	return Vector3.ZERO

func get_targeted_normal() -> Vector3:
	if ray_cast and ray_cast.is_colliding():
		return ray_cast.get_collision_normal()
	return Vector3.ZERO

func get_targeted_block() -> Dictionary:
	if ray_cast and ray_cast.is_colliding():
		return {
			"collider": ray_cast.get_collider(),
			"point": ray_cast.get_collision_point(),
			"normal": ray_cast.get_collision_normal()
		}
	return {}

func _can_eat() -> bool:
	if respawning or is_loading:
		return false
	var item: Dictionary = hotbar[active_hotbar_slot]
	return not vitals.dead and vitals.hunger < Survival.MAX_HUNGER and item.count > 0 and Items.food_value(item.id) > 0.0

func _cancel_eating() -> void:
	if not eat_armed and eat_progress == 0.0:
		return
	eat_armed = false
	eat_progress = 0.0
	eat_slot = -1
	eat_id = -1
	if pack and pack.aim:
		pack.show_eating(0.0)

func _eating_tick(delta: float, pressed: bool) -> void:
	if not pressed or not _can_eat() or is_inventory_open or vitals.dead:
		_cancel_eating()
		return
	var item: Dictionary = hotbar[active_hotbar_slot]
	if eat_slot != active_hotbar_slot or eat_id != item.id:
		eat_slot = active_hotbar_slot
		eat_id = item.id
		eat_progress = 0.0
		swing_hand()
	eat_progress += minf(delta,0.1) / Survival.EAT_SECONDS
	pack.show_eating(minf(eat_progress,1.0))
	if eat_progress >= 1.0:
		if vitals.eat(Items.food_value(item.id)):
			item.count -= 1
			if item.count <= 0:
				hotbar[active_hotbar_slot] = _empty()
			_update_inventory_ui()
			pack.refresh_vitals()
		_cancel_eating()

func _hurt(amount: float, reason: String) -> void:
	if vitals.damage(amount):
		pack.flash_damage()
		pack.refresh_vitals()
		if vitals.dead:
			_die(reason)

func _die(reason: String) -> void:
	_cancel_eating()
	_cancel_mining()
	velocity = Vector3.ZERO
	is_sprint_active = false
	movement_sprinting = false
	mouse_released = true
	if using_furnace and world:
		world.save_furnaces()
	is_inventory_open = false
	using_bench = false
	using_furnace = false
	active_furnace = {}
	hand_pivot.hide()
	selection_box.hide()
	pack.show_pack(false,false)
	pack.show_death(reason)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func respawn() -> void:
	if not vitals.dead or respawning:
		return
	vitals.reset()
	velocity = Vector3.ZERO
	on_floor = false
	jump_cooldown = 0.0
	is_swimming = false
	is_crawling = false
	sprint_blocked = false
	last_w_press_time = -1000
	_set_pose(STAND_HEIGHT)
	head.rotation = Vector3.ZERO
	head.position.y = STAND_HEAD_Y
	rotation = Vector3.ZERO
	spawn_protected = true
	pack.hide_death()
	pack.refresh_vitals()
	if world and world.has_method("request_respawn"):
		respawning = true
		is_loading = true
		pack.show_respawn_loading()
		world.request_respawn()
	else:
		# Standalone test scenes have no chunk streamer.
		global_position = Vector3(0.5, 11, 0.5)
		mouse_released = false
		hand_pivot.show()
		pack.show_pack(false,false)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
