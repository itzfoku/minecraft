@tool
extends SceneTree

const SCRIPT_PATH: String = "res://world.gd"
const SCENE_PATH: String = "res://world.tscn"

const WORLD_SCRIPT_CODE: String = """extends Node3D

@onready var grid_map: GridMap = $GridMap
@onready var player: CharacterBody3D = $Player
var noise = FastNoiseLite.new()

const BLOCK_UVS: Array = [
	Vector2(0, 0),
	Vector2(1, 0),
	Vector2(1, 1),
	Vector2(0, 1)
]

const TOP_FACE: Dictionary = {
	"normal": Vector3(0, 1, 0),
	"verts": [
		Vector3(-0.5, 0.5, -0.5),
		Vector3(0.5, 0.5, -0.5),
		Vector3(0.5, 0.5, 0.5),
		Vector3(-0.5, 0.5, 0.5)
	]
}

const BOTTOM_FACE: Dictionary = {
	"normal": Vector3(0, -1, 0),
	"verts": [
		Vector3(-0.5, -0.5, 0.5),
		Vector3(0.5, -0.5, 0.5),
		Vector3(0.5, -0.5, -0.5),
		Vector3(-0.5, -0.5, -0.5)
	]
}

const SIDE_FACES: Array = [
	{ # Передняя (South, +Z)
		"normal": Vector3(0, 0, 1),
		"verts": [
			Vector3(-0.5, 0.5, 0.5),
			Vector3(0.5, 0.5, 0.5),
			Vector3(0.5, -0.5, 0.5),
			Vector3(-0.5, -0.5, 0.5)
		]
	},
	{ # Задняя (North, -Z)
		"normal": Vector3(0, 0, -1),
		"verts": [
			Vector3(0.5, 0.5, -0.5),
			Vector3(-0.5, 0.5, -0.5),
			Vector3(-0.5, -0.5, -0.5),
			Vector3(0.5, -0.5, -0.5)
		]
	},
	{ # Правая (East, +X)
		"normal": Vector3(1, 0, 0),
		"verts": [
			Vector3(0.5, 0.5, 0.5),
			Vector3(0.5, 0.5, -0.5),
			Vector3(0.5, -0.5, -0.5),
			Vector3(0.5, -0.5, 0.5)
		]
	},
	{ # Левая (West, -X)
		"normal": Vector3(-1, 0, 0),
		"verts": [
			Vector3(-0.5, 0.5, -0.5),
			Vector3(-0.5, 0.5, 0.5),
			Vector3(-0.5, -0.5, 0.5),
			Vector3(-0.5, -0.5, -0.5)
		]
	}
]

func _ready() -> void:
	var mesh_lib := MeshLibrary.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1, 1, 1)

	var block_defs := [
		{"id": 0, "textures": ["res://grass_top.png", "res://dirt.png", "res://grass_side.png"], "transparent": false, "top_tint": Color("59b34c")},
		{"id": 1, "textures": ["res://dirt.png"], "transparent": false},
		{"id": 2, "textures": ["res://stone.png"], "transparent": false},
		{"id": 3, "textures": ["res://oak_planks.png"], "transparent": false},
		{"id": 4, "textures": ["res://glass.png"], "transparent": true}
	]

	for def in block_defs:
		var id: int = def["id"]
		var block_mesh := create_block(def["textures"], def["transparent"], def.get("top_tint", Color.WHITE))
		mesh_lib.create_item(id)
		mesh_lib.set_item_mesh(id, block_mesh)
		mesh_lib.set_item_shapes(id, [shape, Transform3D()])

	# Назначаем эту библиотеку в grid_map.mesh_library
	grid_map.mesh_library = mesh_lib

	# Генерация ландшафта
	noise.seed = randi()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.05

	# Фоновый ландшафт и центральная плоская платформа (от x = -15 до 15, z = -15 до 15)
	for x in range(-30, 31):
		for z in range(-30, 31):
			if abs(x) <= 15 and abs(z) <= 15:
				# Плоская ровная платформа на высоте y = 0
				grid_map.set_cell_item(Vector3i(x, 0, z), 0)
				for down_y in range(-1, -4, -1):
					grid_map.set_cell_item(Vector3i(x, down_y, z), 1)
			else:
				# Фоновый шум
				var y = int(noise.get_noise_2d(x, z) * 6.0)
				grid_map.set_cell_item(Vector3i(x, y, z), 0)
				for down_y in range(y - 1, y - 4, -1):
					grid_map.set_cell_item(Vector3i(x, down_y, z), 1)

	# Постройка тестового полигона на плоской платформе
	_build_test_structures()

func create_block(textures: Array, is_transparent: bool = false, top_tint: Color = Color.WHITE) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if textures.size() >= 3:
		_add_faces_surface(mesh, [TOP_FACE], _create_block_material(textures[0], is_transparent, top_tint))
		_add_faces_surface(mesh, [BOTTOM_FACE], _create_block_material(textures[1], is_transparent))
		_add_faces_surface(mesh, SIDE_FACES, _create_block_material(textures[2], is_transparent))
	elif textures.size() == 1:
		var all_faces: Array = [TOP_FACE, BOTTOM_FACE]
		all_faces.append_array(SIDE_FACES)
		_add_faces_surface(mesh, all_faces, _create_block_material(textures[0], is_transparent, top_tint))
	return mesh

func _add_faces_surface(mesh: ArrayMesh, faces: Array, mat: StandardMaterial3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offset: int = 0
	for face in faces:
		var norm: Vector3 = face["normal"]
		var verts: Array = face["verts"]
		for i in range(4):
			st.set_normal(norm)
			st.set_uv(BLOCK_UVS[i])
			st.add_vertex(verts[i])
		st.add_index(offset + 0)
		st.add_index(offset + 1)
		st.add_index(offset + 2)
		st.add_index(offset + 0)
		st.add_index(offset + 2)
		st.add_index(offset + 3)
		offset += 4
	st.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

func _create_block_material(tex_source: Variant, is_transparent: bool = false, tint: Color = Color.WHITE) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex_source as Texture2D if tex_source is Texture2D else _load_texture(str(tex_source))
	mat.albedo_color = tint
	mat.vertex_color_use_as_albedo = false
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if is_transparent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat

func _build_test_structures() -> void:
	# 1. ТЕСТ ВЫСОТЫ ПРЫЖКА (Z = -6)
	# Стена высотой в 1 блок (y = 1)
	for x in range(-7, -2):
		grid_map.set_cell_item(Vector3i(x, 1, -6), 0)

	# Стена высотой в 2 блока (y = 1, 2)
	for x in range(1, 6):
		grid_map.set_cell_item(Vector3i(x, 1, -6), 0)
		grid_map.set_cell_item(Vector3i(x, 2, -6), 0)

	# 2. ТЕСТ ХИТБОКСА: ТОННЕЛЬ (Z от 4 до 12, X от -6 до -2)
	# Высота пола y = 0, потолок на y = 3 -> ровно 2 пустых блока между полом и потолком (y = 1 и 2)
	for z in range(4, 13):
		for y in range(1, 4):
			grid_map.set_cell_item(Vector3i(-6, y, z), 0)
			grid_map.set_cell_item(Vector3i(-2, y, z), 0)
		for x in range(-5, -2):
			grid_map.set_cell_item(Vector3i(x, 3, z), 0)

	# 3. ТЕСТ ПРИСЕДАНИЯ / ШИФТ: ВЫСОКИЙ МОСТ ШИРИНОЙ В 1 БЛОК (X = -11, y = 4)
	grid_map.set_cell_item(Vector3i(-11, 1, -14), 0)
	grid_map.set_cell_item(Vector3i(-11, 2, -13), 0)
	grid_map.set_cell_item(Vector3i(-11, 3, -12), 0)
	grid_map.set_cell_item(Vector3i(-11, 4, -11), 0)
	for z in range(-11, 11):
		grid_map.set_cell_item(Vector3i(-11, 4, z), 0)
	for z in range(-10, 11):
		for y in range(-3, 1):
			grid_map.set_cell_item(Vector3i(-11, y, z), -1)

	# 4. ТЕСТ СПРИНТ-ПРЫЖКА / ПАРКУР (X от 8 до 10, y = 2)
	for x in range(7, 12):
		for z in range(-14, 10):
			for y in range(-3, 1):
				grid_map.set_cell_item(Vector3i(x, y, z), -1)

	for x in range(8, 11):
		grid_map.set_cell_item(Vector3i(x, 1, -14), 0)

	for x in range(8, 11):
		for z in range(-13, -9):
			grid_map.set_cell_item(Vector3i(x, 1, z), 0)
			grid_map.set_cell_item(Vector3i(x, 2, z), 0)

	# Пропасть 1: ровно 2 пустых блока (z = -9, -8)

	for x in range(8, 11):
		for z in range(-7, -5):
			grid_map.set_cell_item(Vector3i(x, 1, z), 0)
			grid_map.set_cell_item(Vector3i(x, 2, z), 0)

	# Пропасть 2: ровно 3 пустых блока (z = -5, -4, -3)

	for x in range(8, 11):
		for z in range(-2, 0):
			grid_map.set_cell_item(Vector3i(x, 1, z), 0)
			grid_map.set_cell_item(Vector3i(x, 2, z), 0)

	# Пропасть 3: ровно 4 пустых блока (z = 0, 1, 2, 3)

	for x in range(8, 11):
		for z in range(4, 9):
			grid_map.set_cell_item(Vector3i(x, 1, z), 0)
			grid_map.set_cell_item(Vector3i(x, 2, z), 0)

func _load_texture(texture_path: String) -> Texture2D:
	if FileAccess.file_exists(texture_path + ".import") and ResourceLoader.exists(texture_path):
		var tex = load(texture_path) as Texture2D
		if tex != null:
			return tex
	var global_path = ProjectSettings.globalize_path(texture_path)
	var img = Image.load_from_file(global_path)
	if img != null and not img.is_empty():
		return ImageTexture.create_from_image(img)
	return null

func destroy_block() -> void:
	if not player:
		return

	var ray: RayCast3D = null
	if "ray_cast" in player and player.ray_cast != null:
		ray = player.ray_cast
	elif "raycast" in player and player.raycast != null:
		ray = player.raycast
	elif player.has_node("Head/Camera3D/RayCast3D"):
		ray = player.get_node("Head/Camera3D/RayCast3D") as RayCast3D

	if ray and ray.is_colliding():
		var collider = ray.get_collider()
		if collider is GridMap:
			var hit_point: Vector3 = ray.get_collision_point()
			var hit_normal: Vector3 = ray.get_collision_normal()
			var local_pos: Vector3 = collider.to_local(hit_point - hit_normal * 0.1)
			var map_pos: Vector3i = collider.local_to_map(local_pos)
			collider.set_cell_item(map_pos, -1)
		elif collider == grid_map:
			var hit_point: Vector3 = ray.get_collision_point()
			var hit_normal: Vector3 = ray.get_collision_normal()
			var local_pos: Vector3 = grid_map.to_local(hit_point - hit_normal * 0.1)
			var map_pos: Vector3i = grid_map.local_to_map(local_pos)
			grid_map.set_cell_item(map_pos, -1)

func destroy_block_at(hit_point: Vector3, hit_normal: Vector3) -> void:
	var local_pos: Vector3 = grid_map.to_local(hit_point - hit_normal * 0.1)
	var map_pos: Vector3i = grid_map.local_to_map(local_pos)
	grid_map.set_cell_item(map_pos, -1)
"""

func _init() -> void:
	var actions = {
		"move_forward": KEY_W,
		"move_back": KEY_S,
		"move_left": KEY_A,
		"move_right": KEY_D,
		"jump": KEY_SPACE,
		"sneak": KEY_SHIFT,
		"sprint": KEY_CTRL
	}
	for action in actions.keys():
		var event = InputEventKey.new()
		event.physical_keycode = actions[action]
		event.device = -1
		ProjectSettings.set_setting("input/" + action, {"deadzone": 0.5, "events": [event]})
	ProjectSettings.save()

	var file = FileAccess.open(SCRIPT_PATH, FileAccess.WRITE)
	if file:
		file.store_string(WORLD_SCRIPT_CODE)
		file.close()

	var world_script = ResourceLoader.load(SCRIPT_PATH, "Script", ResourceLoader.CACHE_MODE_REUSE)

	var world = Node3D.new()
	world.name = "World"
	world.set_script(world_script)

	var sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-45, 45, 0)
	sun.shadow_enabled = true
	
	var env = WorldEnvironment.new()
	env.name = "WorldEnvironment"
	var env_res = Environment.new()
	env_res.background_mode = Environment.BG_SKY
	var sky = Sky.new()
	sky.sky_material = PhysicalSkyMaterial.new()
	env_res.sky = sky
	env.environment = env_res

	var grid = GridMap.new()
	grid.name = "GridMap"
	grid.cell_size = Vector3(1, 1, 1)

	world.add_child(sun)
	world.add_child(env)
	world.add_child(grid)

	sun.owner = world
	env.owner = world
	grid.owner = world

	var player_scene = ResourceLoader.load("res://player.tscn")
	if player_scene:
		var player_node = player_scene.instantiate()
		player_node.position = Vector3(0, 15, 0)
		world.add_child(player_node)
		player_node.owner = world

	var packed = PackedScene.new()
	packed.pack(world)
	ResourceSaver.save(packed, SCENE_PATH)
	
	print("[УСПЕХ] Сцена мира сгенерирована: res://world.tscn")
	world.free()
	quit()
