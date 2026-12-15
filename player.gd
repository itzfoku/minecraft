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
var hand_mesh: MeshInstance3D = null
const HAND_IDLE_POS = Vector3(0.56, -0.54, -0.46)
const HAND_IDLE_ROT = Vector3(-48.0, 32.0, -22.0)
var is_loading: bool = true
var is_inventory_open: bool = false
var inventory: Array = []
var craft_input: Array = []
var craft_grid: Array = []
var craft_result: Dictionary = {"id": 0, "count": 0}
var held_item = {"id": 0, "count": 0}
var InventoryUI: Panel = null
var craft_input_grid: GridContainer = null
var workbench_input_grid: GridContainer = null
var workbench_grid: Array = []
var held_item_label: Label = null
var current_block_id: int = 0
var hotbar_slots: Array = []
var hotbar: Array = []
var active_hotbar_slot: int = 0
var hotbar_ui: HBoxContainer = null
var block_textures = [
	preload("res://grass_side.png"),
	preload("res://dirt.png"),
	preload("res://stone.png"),
	preload("res://oak_planks.png"),
	preload("res://glass.png"),
	preload("res://torch.png")
]
const HOTBAR_BLOCK_IDS: Array[int] = [0, 1, 2, 3, 4, 7]
var torch_lights: Dictionary = {}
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

	# Программное создание графического Хотбара (CanvasLayer + HBoxContainer)
	var ui_layer := CanvasLayer.new()
	ui_layer.name = "HotbarUI"
	add_child(ui_layer)

	hotbar_ui = HBoxContainer.new()
	hotbar_ui.name = "hotbar_ui"
	hotbar_ui.alignment = BoxContainer.ALIGNMENT_CENTER
	hotbar_ui.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hotbar_ui.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hotbar_ui.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hotbar_ui.offset_bottom = -20
	hotbar_ui.add_theme_constant_override("separation", 5)
	ui_layer.add_child(hotbar_ui)

	for i in range(9):
		var slot := _create_slot_panel(Vector2(48, 48))
		slot.name = "HotbarSlot_%d" % i
		slot.set_meta("type", "hotbar")
		slot.set_meta("slot_index", i)
		slot.gui_input.connect(_on_slot_gui_input.bind(slot))
		hotbar_ui.add_child(slot)

	# Прицел (Crosshair) по центру экрана
	var crosshair := ColorRect.new()
	crosshair.name = "Crosshair"
	crosshair.size = Vector2(4, 4)
	crosshair.custom_minimum_size = Vector2(4, 4)
	crosshair.color = Color.WHITE
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	ui_layer.add_child(crosshair)

	# Хотбар: 9 слотов данных со стартовым лутом
	hotbar.clear()
	for i in range(9):
		hotbar.append({"id": 0, "count": 0})
	hotbar[0] = {"id": 1, "count": 64} # Земля
	hotbar[1] = {"id": 2, "count": 32} # Камень
	hotbar[2] = {"id": 7, "count": 16} # Факелы

	# Инвентарь: 27 пустых слотов данных и интерфейс (Panel + GridContainer 9x3)
	inventory.clear()
	for i in range(27):
		inventory.append({"id": 0, "count": 0})

	craft_input.clear()
	for i in range(4):
		craft_input.append({"id": 0, "count": 0})
	craft_grid = craft_input
	craft_result = {"id": 0, "count": 0}

	workbench_grid.clear()
	for i in range(9):
		workbench_grid.append({"id": 0, "count": 0})

	InventoryUI = Panel.new()
	InventoryUI.name = "InventoryUI"
	InventoryUI.custom_minimum_size = Vector2(530, 400)
	InventoryUI.size = Vector2(530, 400)
	var inv_style := StyleBoxFlat.new()
	inv_style.bg_color = Color("#C6C6C6")
	inv_style.border_width_left = 4
	inv_style.border_width_top = 4
	inv_style.border_width_right = 4
	inv_style.border_width_bottom = 4
	inv_style.border_color = Color("#373737")
	InventoryUI.add_theme_stylebox_override("panel", inv_style)
	ui_layer.add_child(InventoryUI)
	InventoryUI.set_anchors_preset(Control.PRESET_CENTER)
	InventoryUI.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	InventoryUI.grow_horizontal = Control.GROW_DIRECTION_BOTH
	InventoryUI.grow_vertical = Control.GROW_DIRECTION_BOTH
	InventoryUI.visible = false

	# Живой 3D-рендер персонажа (SubViewportContainer + SubViewport 120x160)
	var viewport_container := SubViewportContainer.new()
	viewport_container.name = "SkinViewportContainer"
	viewport_container.custom_minimum_size = Vector2(120, 160)
	viewport_container.size = Vector2(120, 160)
	viewport_container.position = Vector2(35, 25)
	InventoryUI.add_child(viewport_container)

	var viewport := SubViewport.new()
	viewport.name = "SkinViewport"
	viewport.size = Vector2i(120, 160)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport_container.add_child(viewport)

	var cam := Camera3D.new()
	cam.name = "Camera3D"
	cam.position = Vector3(0, 1, 3)
	viewport.add_child(cam)

	var light := DirectionalLight3D.new()
	light.name = "DirectionalLight3D"
	light.rotation_degrees = Vector3(-45, 45, 0)
	viewport.add_child(light)

	var body_inst := MeshInstance3D.new()
	body_inst.name = "Body"
	var capsule := CapsuleMesh.new()
	body_inst.mesh = capsule
	body_inst.position = Vector3(0, 0.8, 0)
	viewport.add_child(body_inst)

	var head_inst := MeshInstance3D.new()
	head_inst.name = "Head"
	var head_box := BoxMesh.new()
	head_box.size = Vector3(0.5, 0.5, 0.5)
	head_inst.mesh = head_box
	head_inst.position = Vector3(0, 0.8, 0)
	body_inst.add_child(head_inst)

	# Сетка крафта 2x2 в верхней правой части
	craft_input_grid = GridContainer.new()
	craft_input_grid.name = "craft_input_grid"
	craft_input_grid.columns = 2
	craft_input_grid.add_theme_constant_override("h_separation", 8)
	craft_input_grid.add_theme_constant_override("v_separation", 8)
	craft_input_grid.position = Vector2(280, 53)
	InventoryUI.add_child(craft_input_grid)

	for i in range(4):
		var slot := _create_slot_panel(Vector2(48, 48))
		slot.name = "CraftSlot_%d" % i
		slot.set_meta("craft_index", i)
		slot.gui_input.connect(_on_craft_slot_gui_input.bind(slot))
		craft_input_grid.add_child(slot)

	# Сетка 3x3 для верстака
	workbench_input_grid = GridContainer.new()
	workbench_input_grid.name = "workbench_input_grid"
	workbench_input_grid.columns = 3
	workbench_input_grid.add_theme_constant_override("h_separation", 8)
	workbench_input_grid.add_theme_constant_override("v_separation", 8)
	workbench_input_grid.position = Vector2(245, 35)
	workbench_input_grid.visible = false
	InventoryUI.add_child(workbench_input_grid)

	for i in range(9):
		var slot := _create_slot_panel(Vector2(48, 48))
		slot.name = "WorkbenchSlot_%d" % i
		slot.set_meta("type", "workbench_craft")
		slot.set_meta("slot_index", i)
		slot.gui_input.connect(_on_slot_gui_input.bind(slot))
		workbench_input_grid.add_child(slot)

	# Слот результата крафта (64x64 правее сетки 2x2)
	var craft_result_slot := _create_slot_panel(Vector2(64, 64))
	craft_result_slot.name = "craft_result_slot"
	craft_result_slot.position = Vector2(420, 73)
	craft_result_slot.gui_input.connect(_on_craft_result_gui_input.bind(craft_result_slot))
	InventoryUI.add_child(craft_result_slot)

	# Основной GridContainer (27 слотов) в нижней половине окна
	var inv_grid := GridContainer.new()
	inv_grid.name = "InventoryGrid"
	inv_grid.columns = 9
	inv_grid.add_theme_constant_override("h_separation", 8)
	inv_grid.add_theme_constant_override("v_separation", 8)
	inv_grid.position = Vector2(17, 215)
	InventoryUI.add_child(inv_grid)

	for i in range(27):
		var slot := _create_slot_panel(Vector2(48, 48))
		slot.name = "InvSlot_%d" % i
		slot.set_meta("type", "inventory")
		slot.set_meta("slot_index", i)
		slot.gui_input.connect(_on_slot_gui_input.bind(slot))
		inv_grid.add_child(slot)

	held_item_label = Label.new()
	held_item_label.name = "held_item_label"
	held_item_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	held_item_label.add_theme_font_size_override("font_size", 12)
	held_item_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
	held_item_label.add_theme_constant_override("shadow_offset_x", 1)
	held_item_label.add_theme_constant_override("shadow_offset_y", 1)
	InventoryUI.add_child(held_item_label)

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

	_update_inventory_ui()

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

func _spawn_torch_light(place_pos: Vector3i) -> void:
	if torch_lights.has(place_pos):
		return
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.85, 0.4)
	light.light_energy = 2.0
	light.omni_range = 12.0
	light.shadow_enabled = false
	var world_root: Node = get_parent() if get_parent() else get_tree().current_scene
	if world_root:
		world_root.add_child(light)
		light.global_position = grid_map.to_global(grid_map.map_to_local(place_pos))
		torch_lights[place_pos] = light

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

func _create_slot_panel(slot_size: Vector2 = Vector2(48, 48)) -> Panel:
	var slot := Panel.new()
	slot.custom_minimum_size = slot_size
	slot.size = slot_size

	var style := StyleBoxFlat.new()
	style.bg_color = Color("#8B8B8B")
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.border_color = Color("#373737")
	slot.add_theme_stylebox_override("panel", style)

	# Нижняя и правая рамки (свет): #FFFFFF (белый) для эффекта вдавленности
	var b_white := ColorRect.new()
	b_white.color = Color("#FFFFFF")
	b_white.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	b_white.offset_top = -3
	b_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(b_white)

	var r_white := ColorRect.new()
	r_white.color = Color("#FFFFFF")
	r_white.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	r_white.offset_left = -3
	r_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(r_white)

	var icon_size: Vector2 = Vector2(40, 40) if slot_size.x > 50 else Vector2(32, 32)
	var item_icon := TextureRect.new()
	item_icon.name = "item_icon"
	item_icon.custom_minimum_size = icon_size
	item_icon.size = icon_size
	item_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	item_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	item_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	item_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(item_icon)
	item_icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	slot.set_meta("item_icon", item_icon)

	var label := Label.new()
	label.name = "Label"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.offset_right = -4
	label.offset_bottom = -2
	label.add_theme_font_size_override("font_size", 12)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	slot.add_child(label)
	slot.set_meta("label", label)

	return slot

func _on_slot_gui_input(event: InputEvent, slot: Control) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var slot_type = slot.get_meta("type") if slot.has_meta("type") else "inventory"
		var idx: int = slot.get_meta("slot_index")
		if slot_type == "hotbar":
			var temp = hotbar[idx]
			hotbar[idx] = held_item
			held_item = temp
		elif slot_type == "workbench_craft":
			var temp = workbench_grid[idx]
			workbench_grid[idx] = held_item
			held_item = temp
			_check_workbench_recipe()
		else:
			var temp = inventory[idx]
			inventory[idx] = held_item
			held_item = temp
		_update_inventory_ui()

func _on_craft_slot_gui_input(event: InputEvent, slot: Control) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var idx: int = slot.get_meta("craft_index")
		var temp = craft_input[idx]
		craft_input[idx] = held_item
		held_item = temp
		_check_recipe()
		_update_inventory_ui()

func _check_recipe() -> void:
	var all_planks := true
	for i in range(craft_grid.size()):
		if craft_grid[i].id != 4 or craft_grid[i].count < 1:
			all_planks = false
			break
	if all_planks and craft_grid.size() == 4:
		craft_result = {"id": 5, "count": 1}
	else:
		craft_result = {"id": 0, "count": 0}

func _check_workbench_recipe() -> void:
	pass

func _on_craft_result_gui_input(event: InputEvent, _slot: Control) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if craft_result.id != 0:
			var can_take := false
			if held_item.id == 0:
				held_item = craft_result.duplicate()
				can_take = true
			elif held_item.id == craft_result.id and held_item.count + craft_result.count <= 64:
				held_item.count += craft_result.count
				can_take = true
			if can_take:
				craft_result = {"id": 0, "count": 0}
				var active_craft = workbench_grid if (workbench_input_grid and workbench_input_grid.visible) else craft_grid
				for i in range(active_craft.size()):
					if active_craft[i].count > 0:
						active_craft[i].count -= 1
						if active_craft[i].count <= 0:
							active_craft[i] = {"id": 0, "count": 0}
				if workbench_input_grid and workbench_input_grid.visible:
					_check_workbench_recipe()
				else:
					_check_recipe()
				_update_inventory_ui()

func _set_slot_view(slot: Control, item_id: int, item_count: int) -> void:
	var icon_tex: Texture2D = null
	if item_id == 1:
		icon_tex = preload("res://icon_dirt.png")
	elif item_id == 2:
		icon_tex = preload("res://icon_stone.png")
	elif item_id == 7:
		icon_tex = preload("res://icon_torch.png")
	elif item_id == 3:
		icon_tex = preload("res://oak_planks.png")
	elif item_id == 4:
		icon_tex = preload("res://icon_planks.png")
	elif item_id == 5:
		icon_tex = preload("res://icon_workbench.png")
	elif item_id == 6:
		icon_tex = preload("res://oak_leaves.png")

	if slot.has_meta("item_icon"):
		var icon = slot.get_meta("item_icon") as TextureRect
		if icon:
			icon.texture = icon_tex

	if slot.has_meta("label"):
		var lbl = slot.get_meta("label") as Label
		if lbl:
			if item_id != 0 and item_count > 1:
				lbl.text = str(item_count)
			else:
				lbl.text = ""

func _update_inventory_ui() -> void:
	if InventoryUI:
		var inv_grid := InventoryUI.get_node_or_null("InventoryGrid") as GridContainer
		if inv_grid:
			for i in range(mini(inventory.size(), inv_grid.get_child_count())):
				var slot := inv_grid.get_child(i)
				_set_slot_view(slot, inventory[i].id, inventory[i].count)

		var craft_grid_node := InventoryUI.get_node_or_null("craft_input_grid") as GridContainer
		if craft_grid_node:
			for i in range(mini(craft_input.size(), craft_grid_node.get_child_count())):
				var slot := craft_grid_node.get_child(i)
				_set_slot_view(slot, craft_input[i].id, craft_input[i].count)

		var wb_grid_node := workbench_input_grid
		if wb_grid_node == null:
			wb_grid_node = InventoryUI.get_node_or_null("workbench_input_grid") as GridContainer
		if wb_grid_node:
			for i in range(mini(workbench_grid.size(), wb_grid_node.get_child_count())):
				var slot := wb_grid_node.get_child(i)
				_set_slot_view(slot, workbench_grid[i].id, workbench_grid[i].count)

		var res_slot := InventoryUI.get_node_or_null("craft_result_slot") as Panel
		if res_slot:
			_set_slot_view(res_slot, craft_result.id, craft_result.count)

	var hotbar_container: HBoxContainer = hotbar_ui
	if hotbar_container == null and has_node("HotbarUI/hotbar_ui"):
		hotbar_container = get_node("HotbarUI/hotbar_ui") as HBoxContainer
	if hotbar_container:
		for i in range(mini(hotbar.size(), hotbar_container.get_child_count())):
			var slot := hotbar_container.get_child(i) as Control
			_set_slot_view(slot, hotbar[i].id, hotbar[i].count)
			if i == active_hotbar_slot:
				slot.modulate = Color(1.5, 1.5, 1.5)
			else:
				slot.modulate = Color(1.0, 1.0, 1.0)

func add_to_inventory(id: int) -> bool:
	var item_id: int = 1 if id == 0 else id

	for arr in [hotbar, inventory]:
		for i in range(arr.size()):
			if arr[i].id == item_id and arr[i].count < 64:
				arr[i].count += 1
				_update_inventory_ui()
				return true

	for arr in [hotbar, inventory]:
		for i in range(arr.size()):
			if arr[i].id == 0:
				arr[i] = {"id": item_id, "count": 1}
				_update_inventory_ui()
				return true

	return false

func _pickup_item(item_id: int) -> void:
	add_to_inventory(item_id)

func _toggle_inventory() -> void:
	is_inventory_open = !is_inventory_open
	is_sprint_active = false
	if InventoryUI:
		InventoryUI.visible = is_inventory_open
	if craft_input_grid:
		craft_input_grid.visible = true
	if workbench_input_grid:
		workbench_input_grid.visible = false

	var skin_vp: SubViewport = null
	if InventoryUI:
		skin_vp = InventoryUI.get_node_or_null("SkinViewportContainer/SkinViewport") as SubViewport

	if is_inventory_open:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		if held_item_label:
			held_item_label.global_position = get_viewport().get_mouse_position() + Vector2(15, 15)
		if skin_vp:
			skin_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		if skin_vp:
			skin_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _input(event: InputEvent) -> void:
	if is_loading:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key_code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if key_code == KEY_E or key_code == KEY_TAB or (is_inventory_open and key_code == KEY_ESCAPE):
			if not is_inventory_open:
				if craft_input_grid:
					craft_input_grid.visible = true
				if workbench_input_grid:
					workbench_input_grid.visible = false
			_toggle_inventory()
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not is_inventory_open:
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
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
				current_block_id = active_hotbar_slot
				_update_inventory_ui()
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				active_hotbar_slot = (active_hotbar_slot + 1) % 9
				current_block_id = active_hotbar_slot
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
						if target_block == 5: # Кликнули по верстаку
							is_inventory_open = true
							if InventoryUI:
								InventoryUI.visible = true
							if craft_input_grid:
								craft_input_grid.visible = false
							if workbench_input_grid:
								workbench_input_grid.visible = true
							var skin_vp = InventoryUI.get_node_or_null("SkinViewportContainer/SkinViewport") as SubViewport if InventoryUI else null
							if skin_vp:
								skin_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
							Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
							_update_inventory_ui()
							return

						if active_hotbar_slot >= 0 and active_hotbar_slot < hotbar.size():
							var active_item = hotbar[active_hotbar_slot]
							if active_item.id != 0:
								var place_grid_pos: Vector3i = hit_res.place_pos
								if not _overlaps_player_aabb(place_grid_pos):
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
				current_block_id = active_hotbar_slot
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
	if not is_instance_valid(hand_pivot):
		return
	if swing_tween and swing_tween.is_valid():
		swing_tween.kill()

	hand_pivot.position = HAND_IDLE_POS
	hand_pivot.rotation_degrees = HAND_IDLE_ROT

	swing_tween = create_tween().set_parallel(false)
	# Резкий выпад — рука уходит вниз-вперед
	swing_tween.tween_property(hand_pivot, "rotation_degrees", Vector3(-75.0, -10.0, 10.0), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# Плавный возврат в исходное положение
	swing_tween.tween_property(hand_pivot, "rotation_degrees", HAND_IDLE_ROT, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func setup_viewmodel() -> void:
	if camera == null:
		return
	if camera.has_node("HandPivot"):
		camera.get_node("HandPivot").queue_free()

	hand_pivot = Node3D.new()
	hand_pivot.name = "HandPivot"
	camera.add_child(hand_pivot)
	hand_pivot.position = HAND_IDLE_POS
	hand_pivot.rotation_degrees = HAND_IDLE_ROT

	hand_mesh = MeshInstance3D.new()
	hand_mesh.name = "HandMesh"
	hand_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hand_mesh.mesh = _build_steve_arm_mesh()
	hand_mesh.material_override = _build_steve_arm_material()
	hand_mesh.position = Vector3(0.0, 0.20, 0.0)
	hand_pivot.add_child(hand_mesh)

func _build_steve_arm_material() -> StandardMaterial3D:
	var img = Image.create(16, 16, false, Image.FORMAT_RGBA8)

	var p = {
		"0": Color("b9855c"),
		"1": Color("c69268"),
		"2": Color("a8754c"),
		"3": Color("96633c"),
		"s": Color("238988"),
		"l": Color("2ea1a0"),
		"d": Color("1b6d6c")
	}

	var skin_map = [
		"3322112333223323",
		"3221111232223223",
		"2200110022222202",
		"2200010022222202",
		"2001100002222002",
		"2011000000222002",
		"2011000000022002",
		"2000000000022002",
		"dsslsslsddssddsd",
		"dssllsslddssddsd",
		"dsssssslddssssdd",
		"ddssssddddssssdd",
		"3212000000000000",
		"2112000000000000",
		"3223000000000000",
		"3333000000000000"
	]

	for y in range(16):
		var row: String = skin_map[y]
		for x in range(16):
			var key = row.substr(x, 1)
			img.set_pixel(x, y, p.get(key, p["0"]))

	var tex = ImageTexture.create_from_image(img)
	var mat = StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	return mat

func _build_steve_arm_mesh() -> ArrayMesh:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w = 0.125
	var h = 0.375

	var add_quad = func(tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3, n: Vector3, uv_rect: Rect2, shade: float):
		var eps = 0.001
		var uv_tl = uv_rect.position + Vector2(eps, eps)
		var uv_tr = Vector2(uv_rect.end.x - eps, uv_rect.position.y + eps)
		var uv_br = uv_rect.end - Vector2(eps, eps)
		var uv_bl = Vector2(uv_rect.position.x + eps, uv_rect.end.y - eps)
		var col = Color(shade, shade, shade, 1.0)
		st.set_color(col); st.set_normal(n); st.set_uv(uv_tl); st.add_vertex(tl)
		st.set_color(col); st.set_normal(n); st.set_uv(uv_tr); st.add_vertex(tr)
		st.set_color(col); st.set_normal(n); st.set_uv(uv_br); st.add_vertex(br)
		st.set_color(col); st.set_normal(n); st.set_uv(uv_tl); st.add_vertex(tl)
		st.set_color(col); st.set_normal(n); st.set_uv(uv_br); st.add_vertex(br)
		st.set_color(col); st.set_normal(n); st.set_uv(uv_bl); st.add_vertex(bl)

	var uv_right = Rect2(0.0 / 16.0,  0.0, 4.0 / 16.0, 12.0 / 16.0)
	var uv_front = Rect2(4.0 / 16.0,  0.0, 4.0 / 16.0, 12.0 / 16.0)
	var uv_left  = Rect2(8.0 / 16.0,  0.0, 4.0 / 16.0, 12.0 / 16.0)
	var uv_back  = Rect2(12.0 / 16.0, 0.0, 4.0 / 16.0, 12.0 / 16.0)
	var uv_fist  = Rect2(0.0 / 16.0, 12.0 / 16.0, 4.0 / 16.0, 4.0 / 16.0)

	add_quad.call(Vector3(-w, h, w),  Vector3(w, h, w),   Vector3(w, -h, w),   Vector3(-w, -h, w),  Vector3(0, 0, 1),  uv_front, 0.92)
	add_quad.call(Vector3(w, h, -w),  Vector3(-w, h, -w), Vector3(-w, -h, -w), Vector3(w, -h, -w),  Vector3(0, 0, -1), uv_back,  0.85)
	add_quad.call(Vector3(-w, h, -w), Vector3(-w, h, w),  Vector3(-w, -h, w),  Vector3(-w, -h, -w), Vector3(-1, 0, 0), uv_left,  0.88)
	add_quad.call(Vector3(w, h, w),   Vector3(w, h, -w),  Vector3(w, -h, -w),  Vector3(w, -h, w),   Vector3(1, 0, 0),  uv_right, 0.95)
	add_quad.call(Vector3(-w, h, -w), Vector3(w, h, -w),  Vector3(w, h, w),    Vector3(-w, h, w),   Vector3(0, 1, 0),  uv_fist,  1.00)
	add_quad.call(Vector3(-w, -h, w), Vector3(w, -h, w),  Vector3(w, -h, -w),  Vector3(-w, -h, -w), Vector3(0, -1, 0), uv_fist,  0.75)

	return st.commit()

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
				if id != -1 and id != 8:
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
	if is_inventory_open and held_item_label:
		held_item_label.global_position = get_viewport().get_mouse_position() + Vector2(15, 15)
		if held_item.id != 0:
			held_item_label.text = str(held_item.id) + "\nx" + str(held_item.count)
		else:
			held_item_label.text = ""

	# Обновление позиции черной рамки SelectionBox по воксельному рейкасту
	if selection_box and selection_box.is_inside_tree():
		var hit_res = raycast_voxel(5.0)
		if hit_res.hit:
			selection_box.global_position = Vector3(hit_res.block_pos) + Vector3(0.5, 0.5, 0.5)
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

	for i in range(1, steps + 1):
		var p: Vector3 = origin + dir * (i * step_size)
		var block_pos := Vector3i(int(floor(p.x)), int(floor(p.y)), int(floor(p.z)))
		if block_pos != prev_pos:
			var block_id: int = world.get_block_id(Vector3(block_pos))
			if block_id != -1 and block_id != 8:
				return {
					"hit": true,
					"block_pos": block_pos,
					"place_pos": prev_pos,
					"normal": Vector3(prev_pos - block_pos),
					"id": block_id
				}
			prev_pos = block_pos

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
