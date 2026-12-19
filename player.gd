extends CharacterBody3D

@export var mouse_sensitivity: float = 0.003

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var ray_cast: RayCast3D = $Head/Camera3D/RayCast3D if has_node("Head/Camera3D/RayCast3D") else null
@onready var raycast: RayCast3D = ray_cast
@onready var collision_shape: CollisionShape3D = $CollisionShape3D if has_node("CollisionShape3D") else null

# Ссылка на World и GridMap
var world: Node3D = null
var grid_map: GridMap = null

# Габариты игрока (AABB)
const PLAYER_WIDTH: float = 0.6
const PLAYER_HEIGHT: float = 1.8
const STAND_HEIGHT: float = 1.8
const SNEAK_HEIGHT: float = 1.5
var current_height: float = STAND_HEIGHT

const STAND_HEAD_Y: float = 1.6
const SNEAK_HEAD_Y: float = 1.27

# Скорости (м/с)
const SPEED_WALK: float = 4.3
const SPEED_SPRINT: float = 5.6
const SPEED_SNEAK: float = 1.3
const SPEED_SWIM: float = 2.8

# Физика
const GRAVITY: float = 32.0
const TERMINAL_VELOCITY: float = -78.4
const JUMP_VELOCITY: float = 8.4
const WATER_GRAVITY_SCALE: float = 0.25
const SWIM_UP_VELOCITY: float = 2.5
const WATER_MAX_FALL_SPEED: float = -3.0

# Кастомный флаг нахождения на полу
var on_floor: bool = false

# Спринт на двойное W
var last_w_press_time: int = 0
var is_sprint_active: bool = false

# Покачивание камеры (View Bobbing)
var distance_walked: float = 0.0
var bob_offset_y: float = 0.0
var bob_offset_x: float = 0.0

# FOV
const NORMAL_FOV: float = 75.0
const SPRINT_FOV: float = 85.0

# Целевая высота камеры (для lerp при приседании)
const STAND_CAM_Y: float = 0.0  # camera.position.y относительно Head
const CROUCH_CAM_Y: float = -0.33
var target_cam_y: float = STAND_CAM_Y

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
var craft_result: Dictionary = {"id": 0, "count": 0}
var held_item: Dictionary = {"id": 0, "count": 0}
var hotbar: Array = []
var active_hotbar_slot := 0
var selection_box: MeshInstance3D = null

# Звуки шагов и блоков
var sfx_footsteps = AudioStreamPlayer.new()
var sfx_blocks = AudioStreamPlayer.new()
var snd_grass: AudioStream = null
var snd_stone: AudioStream = null
var last_step_distance: float = 0.0

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	snd_grass = _load_audio_stream("res://grass_step.ogg")
	snd_stone = _load_audio_stream("res://stone_step.ogg")
	add_child(sfx_footsteps)
	add_child(sfx_blocks)
	
	# Отключаем физическую коллизию с телами, но оставляем слой для Area3D (дропы)
	collision_mask = 0
	if collision_shape:
		collision_shape.disabled = false
	
	# Поиск World в сцене
	if get_parent() and get_parent().has_method("get_block_id"):
		world = get_parent()
	elif get_tree() and get_tree().current_scene and get_tree().current_scene.has_method("get_block_id"):
		world = get_tree().current_scene
	if get_parent() and get_parent().has_node("GridMap"):
		grid_map = get_parent().get_node("GridMap") as GridMap
	elif get_tree():
		grid_map = get_tree().get_first_node_in_group("grid_map") as GridMap
		if grid_map == null:
			var root = get_tree().current_scene
			if root and root.has_node("GridMap"):
				grid_map = root.get_node("GridMap") as GridMap

	if camera != null:
		camera.fov = NORMAL_FOV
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
	pack.name = "PackUI"
	add_child(pack)
	pack.setup(self)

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

const STACK_LIMIT := 64
const LOG := 5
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
				var amount := mini(stack.count, STACK_LIMIT - cell.count)
				cell.id = stack.id
				cell.count += amount
				stack.count -= amount
				if stack.count == 0:
					stack.id = 0
					return

func slot_click(group: String, index: int, right: bool, quick: bool) -> void:
	if not is_inventory_open:
		return
	if group == "result":
		_take_result()
	else:
		var cells := slots(group)
		if index < 0 or index >= cells.size():
			return
		var cell: Dictionary = cells[index]
		if quick and not right and held_item.count == 0:
			var targets := [inventory] if group == "hotbar" else [hotbar]
			if group in ["craft", "bench"]:
				targets = [hotbar, inventory]
			_deposit(cell, targets)
		elif held_item.count == 0:
			if cell.count > 0:
				var amount := ceili(cell.count / 2.0) if right else int(cell.count)
				held_item = {"id": cell.id, "count": amount}
				cell.count -= amount
				if cell.count == 0:
					cells[index] = _empty()
		elif cell.count == 0 or cell.id == held_item.id:
			var amount := mini(1 if right else held_item.count, STACK_LIMIT - cell.count)
			cell.id = held_item.id
			cell.count += amount
			held_item.count -= amount
			if held_item.count == 0:
				held_item = _empty()
		elif not right:
			cells[index] = held_item
			held_item = cell
	_update_inventory_ui()

func _check_recipe() -> void:
	craft_result = _empty()
	var cells := workbench_grid if using_bench else craft_input
	var width := 3 if using_bench else 2
	var used: Array[int] = []
	for i in range(cells.size()):
		if cells[i].count > 0:
			used.append(i)
	if used.size() == 1 and cells[used[0]].id == LOG:
		craft_result = {"id": PLANKS, "count": 4}
	elif used.size() == 4:
		var first := used[0]
		if first % width == width - 1 or used != [first, first+1, first+width, first+width+1]:
			return
		for i in used:
			if cells[i].id != PLANKS:
				return
		craft_result = {"id": BENCH, "count": 1}

func _take_result() -> void:
	_check_recipe()
	if craft_result.count == 0 or held_item.count + craft_result.count > STACK_LIMIT:
		return
	if held_item.count > 0 and held_item.id != craft_result.id:
		return
	held_item.id = craft_result.id
	held_item.count += craft_result.count
	var cells := workbench_grid if using_bench else craft_input
	for cell in cells:
		if cell.count > 0:
			cell.count -= 1
			if cell.count == 0:
				cell.id = 0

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
		if selected == 7:
			held_mesh.scale = Vector3.ONE * 0.26
		equip_offset = 0.075

func add_to_inventory(id: int) -> bool:
	var stack := {"id": 1 if id == 0 else id, "count": 1}
	_deposit(stack, [hotbar, inventory])
	if stack.count > 0:
		return false
	_update_inventory_ui()
	return true

func _pickup_item(item_id: int) -> void:
	add_to_inventory(item_id)

func _toggle_inventory(bench := false) -> void:
	if is_inventory_open:
		_deposit(held_item, [hotbar, inventory])
		if held_item.count > 0:
			_update_inventory_ui()
			pack.prompt.text = "Нет места. Положи предмет в слот"
			return
		# Leftover ingredients stay in their grid when the backpack is full.
		for cell in (workbench_grid if using_bench else craft_input):
			_deposit(cell, [hotbar, inventory])
	is_inventory_open = not is_inventory_open
	using_bench = is_inventory_open and bench
	is_sprint_active = false
	hand_pivot.visible = not is_inventory_open
	selection_box.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if is_inventory_open else Input.MOUSE_MODE_CAPTURED
	pack.show_pack(is_inventory_open, using_bench)
	_update_inventory_ui()

func _input(event: InputEvent) -> void:
	if is_loading:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key_code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if key_code == KEY_E or key_code == KEY_TAB or (is_inventory_open and key_code == KEY_ESCAPE):
			_toggle_inventory()
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if is_loading:
		return
	if not is_inventory_open:
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			sway = (sway + event.relative * 0.00045).clamp(Vector2(-0.028,-0.025), Vector2(0.028,0.025))
			rotate_y(-event.relative.x * mouse_sensitivity)
			head.rotate_x(-event.relative.y * mouse_sensitivity)
			head.rotation.x = clamp(head.rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))
		
		if event.is_action_pressed("ui_cancel"):
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				active_hotbar_slot = (active_hotbar_slot - 1 + 9) % 9
				_update_inventory_ui()
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				active_hotbar_slot = (active_hotbar_slot + 1) % 9
				_update_inventory_ui()
			elif event.button_index == MOUSE_BUTTON_LEFT:
				if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				else:
					var hit_res = raycast_voxel(5.0)
					if hit_res.hit:
						var target_pos: Vector3i = hit_res.block_pos
						if target_pos.y < 0:
							return # Запрещаем ломать хардкодный пол
						var broken_id: int = hit_res.id
						if broken_id != -1 and broken_id != 8:
							if world:
								world.set_block_id(Vector3(target_pos), -1)
							swing_hand()

							var drop_script = preload("res://item_drop.gd")
							var drop = drop_script.new()
							drop.block_id = broken_id
							if world and "mesh_library" in world:
								drop.mesh_library = world.mesh_library
							var root_node = get_tree().current_scene if get_tree().current_scene else get_parent()
							root_node.add_child(drop)
							drop.global_position = Vector3(target_pos) + Vector3(0.5, 0.5, 0.5)
							drop.apply_central_impulse(Vector3(randf_range(-2, 2), 3, randf_range(-2, 2)))

							_play_sfx(sfx_blocks, snd_grass)
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					var hit_res = raycast_voxel(5.0)
					if hit_res.hit:
						var target_pos: Vector3i = hit_res.block_pos
						var target_block: int = hit_res.id
						if target_block == BENCH:
							_toggle_inventory(true)
							return

						if active_hotbar_slot >= 0 and active_hotbar_slot < hotbar.size():
							var active_item = hotbar[active_hotbar_slot]
							if active_item.id != 0:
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

		if event is InputEventKey and event.pressed and not event.echo:
			var key_code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
			if (key_code >= KEY_1 and key_code <= KEY_9) or (event.keycode >= KEY_1 and event.keycode <= KEY_9):
				var num = key_code - KEY_1 if (key_code >= KEY_1 and key_code <= KEY_9) else (event.keycode - KEY_1)
				active_hotbar_slot = num
				_update_inventory_ui()

		# Спринт на двойное W
		var is_w_pressed = event.is_action_pressed("move_forward") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_W)
		if is_w_pressed:
			var current_time = Time.get_ticks_msec()
			if current_time - last_w_press_time < 250:
				is_sprint_active = true
			last_w_press_time = current_time

		var is_w_released = event.is_action_released("move_forward") or (event is InputEventKey and not event.pressed and event.physical_keycode == KEY_W)
		if is_w_released:
			is_sprint_active = false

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

func _is_sneaking() -> bool:
	if Input.is_physical_key_pressed(KEY_SHIFT) or (InputMap.has_action("sneak") and Input.is_action_pressed("sneak")):
		return true

	# Если шифт отпущен, но над головой блок — запрещаем вставать
	var half_w: float = PLAYER_WIDTH / 2.0
	var head_min = Vector3(global_position.x - half_w, global_position.y + SNEAK_HEIGHT, global_position.z - half_w)
	var head_max = Vector3(global_position.x + half_w, global_position.y + STAND_HEIGHT, global_position.z + half_w)
	if not get_intersecting_blocks(head_min, head_max).is_empty():
		return true

	return false

func _is_sprinting() -> bool:
	return is_sprint_active or Input.is_physical_key_pressed(KEY_CTRL) or (InputMap.has_action("sprint") and Input.is_action_pressed("sprint"))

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

func move_aabb(motion: Vector3) -> void:
	var half_w: float = PLAYER_WIDTH / 2.0
	var pos: Vector3 = global_position
	var is_sneaking: bool = _is_sneaking()

	# 1. ОСЬ X
	if on_floor and is_sneaking and motion.x != 0.0:
		var sneak_min_x = Vector3(pos.x + motion.x - half_w, pos.y - 0.1, pos.z - half_w)
		var sneak_max_x = Vector3(pos.x + motion.x + half_w, pos.y, pos.z + half_w)
		if get_intersecting_blocks(sneak_min_x, sneak_max_x).is_empty():
			motion.x = 0.0
			velocity.x = 0.0

	if motion.x != 0.0:
		pos.x += motion.x
		var aabb_min_x = Vector3(pos.x - half_w, pos.y, pos.z - half_w)
		var aabb_max_x = Vector3(pos.x + half_w, pos.y + current_height, pos.z + half_w)
		var blocks_x = get_intersecting_blocks(aabb_min_x, aabb_max_x)
		if not blocks_x.is_empty():
			if motion.x > 0.0:
				var min_x: float = INF
				for b in blocks_x:
					var bx = float(b.x)
					if bx < min_x:
						min_x = bx
				pos.x = min_x - half_w
			elif motion.x < 0.0:
				var max_x: float = -INF
				for b in blocks_x:
					var bx = float(b.x + 1)
					if bx > max_x:
						max_x = bx
				pos.x = max_x + half_w
			velocity.x = 0.0

	# 2. ОСЬ Z
	if on_floor and is_sneaking and motion.z != 0.0:
		var sneak_min_z = Vector3(pos.x - half_w, pos.y - 0.1, pos.z + motion.z - half_w)
		var sneak_max_z = Vector3(pos.x + half_w, pos.y, pos.z + motion.z + half_w)
		if get_intersecting_blocks(sneak_min_z, sneak_max_z).is_empty():
			motion.z = 0.0
			velocity.z = 0.0

	if motion.z != 0.0:
		pos.z += motion.z
		var aabb_min_z = Vector3(pos.x - half_w, pos.y, pos.z - half_w)
		var aabb_max_z = Vector3(pos.x + half_w, pos.y + current_height, pos.z + half_w)
		var blocks_z = get_intersecting_blocks(aabb_min_z, aabb_max_z)
		if not blocks_z.is_empty():
			if motion.z > 0.0:
				var min_z: float = INF
				for b in blocks_z:
					var bz = float(b.z)
					if bz < min_z:
						min_z = bz
				pos.z = min_z - half_w
			elif motion.z < 0.0:
				var max_z: float = -INF
				for b in blocks_z:
					var bz = float(b.z + 1)
					if bz > max_z:
						max_z = bz
				pos.z = max_z + half_w
			velocity.z = 0.0

	# Проверка пола после горизонтального шага
	var floor_test_min = Vector3(pos.x - half_w, pos.y - 0.05, pos.z - half_w)
	var floor_test_max = Vector3(pos.x + half_w, pos.y, pos.z + half_w)
	if get_intersecting_blocks(floor_test_min, floor_test_max).is_empty():
		on_floor = false

	global_position = pos

func _physics_process(delta: float) -> void:
	if global_position.y < -5.0:
		global_position = Vector3(0, 100, 0) # Кидаем высоко в небо, чтобы чанки успели прогрузиться
		velocity = Vector3.ZERO
		return

	if is_loading:
		velocity = Vector3.ZERO
		return

	if not is_inventory_open:
		var is_sneaking = _is_sneaking()

		# Плавное изменение высоты хитбокса и позиции головы (приседание)
		var target_height: float = SNEAK_HEIGHT if is_sneaking else STAND_HEIGHT
		var target_head_y: float = SNEAK_HEAD_Y if is_sneaking else STAND_HEAD_Y
		current_height = lerpf(current_height, target_height, 14.0 * delta)

		if head:
			head.position.y = lerpf(head.position.y, target_head_y, 14.0 * delta)

		# Плавное опускание/подъём камеры при приседании (внутри head)
		target_cam_y = CROUCH_CAM_Y if is_sneaking else STAND_CAM_Y

		var is_in_water: bool = world.get_block_id(global_position + Vector3(0, 1.0, 0)) == 8 if world else false

		# Ввод направления
		var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if input_dir.y >= 0.0 or not (Input.is_action_pressed("move_forward") or Input.is_physical_key_pressed(KEY_W)):
			is_sprint_active = false

		var is_sprinting = _is_sprinting() and not is_sneaking and not is_in_water
		var dir: Vector3 = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

		# Гравитация и прыжок
		if is_in_water:
			if Input.is_action_pressed("jump") or Input.is_action_pressed("ui_accept"):
				velocity.y = SWIM_UP_VELOCITY
				on_floor = false
			else:
				velocity.y -= GRAVITY * WATER_GRAVITY_SCALE * delta
				velocity.y *= pow(0.8, delta * 20.0)
				if velocity.y < WATER_MAX_FALL_SPEED:
					velocity.y = WATER_MAX_FALL_SPEED
		else:
			if Input.is_action_just_pressed("jump") and on_floor:
				velocity.y = JUMP_VELOCITY
				if is_sprinting and dir != Vector3.ZERO:
					velocity.x += dir.x * 2.5
					velocity.z += dir.z * 2.5
				on_floor = false

			velocity.y -= GRAVITY * delta
			if velocity.y < TERMINAL_VELOCITY:
				velocity.y = TERMINAL_VELOCITY

		# Жесткое разрешение коллизий по оси Y
		var next_y: float = global_position.y + velocity.y * delta
		var half_w: float = PLAYER_WIDTH / 2.0
		var aabb_min_y = Vector3(global_position.x - half_w, next_y, global_position.z - half_w)
		var aabb_max_y = Vector3(global_position.x + half_w, next_y + current_height, global_position.z + half_w)
		var blocks_y = get_intersecting_blocks(aabb_min_y, aabb_max_y)

		if not blocks_y.is_empty():
			if velocity.y > 0.0:
				var min_ceil: float = INF
				for b in blocks_y:
					if float(b.y) < min_ceil:
						min_ceil = float(b.y)
				if min_ceil == INF:
					min_ceil = floor(next_y + current_height)
				global_position.y = min_ceil - current_height
				velocity.y = 0.0
			elif velocity.y < 0.0:
				var max_floor: float = -INF
				for b in blocks_y:
					if float(b.y + 1) > max_floor:
						max_floor = float(b.y + 1)
				if max_floor == -INF:
					max_floor = ceil(next_y)
				global_position.y = max_floor
				velocity.y = 0.0
				on_floor = true
		else:
			global_position.y = next_y
			on_floor = false

		# 1. Трение (Friction) без Lerp
		var base_friction: float = 0.8 if is_in_water else (0.546 if on_floor else 0.91)
		var friction: float = pow(base_friction, delta * 20.0)
		velocity.x *= friction
		velocity.z *= friction

		# 2. Ускорение (Acceleration) на основе ввода
		var target_speed: float = SPEED_WALK
		if is_in_water:
			target_speed = SPEED_SNEAK if is_sneaking else SPEED_SWIM
		elif is_sneaking:
			target_speed = SPEED_SNEAK
		elif is_sprinting:
			target_speed = SPEED_SPRINT

		var accel: float
		if on_floor or is_in_water:
			accel = (1.0 - friction) * target_speed
		else:
			accel = 0.5 * (target_speed / SPEED_WALK) * (delta * 20.0)

		if dir != Vector3.ZERO:
			velocity.x += dir.x * accel
			velocity.z += dir.z * accel

		# Удержание на краю (Minecraft Sneak): остановка при шаге в пустоту
		if on_floor and is_sneaking and grid_map != null:
			var pos: Vector3 = global_position
			var step: float = 0.05  # мини-зазор под ногами
			# Проверка по X: есть ли пол после шага?
			if velocity.x != 0.0:
				var nx = pos.x + velocity.x * delta
				var floor_min_x = Vector3(nx - half_w, pos.y - step, pos.z - half_w)
				var floor_max_x = Vector3(nx + half_w, pos.y,        pos.z + half_w)
				if get_intersecting_blocks(floor_min_x, floor_max_x).is_empty():
					velocity.x = 0.0
			# Проверка по Z: есть ли пол после шага?
			if velocity.z != 0.0:
				var nz = pos.z + velocity.z * delta
				var floor_min_z = Vector3(pos.x - half_w, pos.y - step, nz - half_w)
				var floor_max_z = Vector3(pos.x + half_w, pos.y,        nz + half_w)
				if get_intersecting_blocks(floor_min_z, floor_max_z).is_empty():
					velocity.z = 0.0

		# Поосевое движение кастомного AABB (по горизонтали)
		move_aabb(Vector3(velocity.x * delta, 0.0, velocity.z * delta))

		# 3. View Bobbing: накопление пройденной дистанции, обновление камеры и шаги
		var h_velocity: Vector2 = Vector2(velocity.x, velocity.z)
		if on_floor and h_velocity.length() > 0.05:
			distance_walked += h_velocity.length() * delta
			if distance_walked < last_step_distance:
				last_step_distance = distance_walked
			# Шаг каждые 1.5 метра пройденного пути
			if distance_walked - last_step_distance > 1.5:
				last_step_distance = distance_walked
				var sound_to_play: AudioStream = snd_grass
				var world_grid := grid_map if grid_map else get_parent().get_node_or_null("GridMap") as GridMap
				if world_grid:
					var feet_pos := world_grid.local_to_map(world_grid.to_local(global_position + Vector3(0, -0.1, 0)))
					var block_id := world_grid.get_cell_item(feet_pos)
					if block_id == 2: # Камень
						sound_to_play = snd_stone
				_play_sfx(sfx_footsteps, sound_to_play)
		else:
			var step_cycle: float = 2.0 * PI / 3.0
			var target_dist: float = round(distance_walked / step_cycle) * step_cycle
			distance_walked = lerpf(distance_walked, target_dist, 10.0 * delta)

		# Обновление позиции камеры и FOV строго в physics_process (нет джиттера)
		if camera:
			bob_offset_y = sin(distance_walked * 3.0) * 0.1
			bob_offset_x = sin(distance_walked * 1.5) * 0.1
			var smooth_cam_y: float = lerpf(camera.position.y, target_cam_y + bob_offset_y, 10.0 * delta)
			camera.position.y = smooth_cam_y
			camera.position.x = lerpf(camera.position.x, bob_offset_x, 10.0 * delta)
			var target_fov: float = SPRINT_FOV if (is_sprinting and not is_in_water) else NORMAL_FOV
			camera.fov = lerpf(camera.fov, target_fov, 8.0 * delta)
	else:
		velocity = Vector3.ZERO

func _process(delta: float) -> void:
	if is_loading:
		return
	if is_inventory_open:
		pack.animate(delta)
		return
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
