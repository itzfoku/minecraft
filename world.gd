extends Node3D

const CHUNK_SIZE: int = 16
const CHUNK_HEIGHT: int = 64
const RENDER_DISTANCE: int = 3
const WORLD_SEED_PATH: String = "user://saves/world_seed.dat"

@onready var player: CharacterBody3D = $Player
var noise = FastNoiseLite.new()
var cave_noise = FastNoiseLite.new()
var world_seed: int = 0

var loaded_chunks: Dictionary = {} # Vector2i -> Array[int]
var active_chunks: Dictionary = loaded_chunks
var chunk_meshes: Dictionary = {}  # Vector2i -> MeshInstance3D
var current_player_chunk: Vector2i = Vector2i(999999, 999999)
var chunk_queue: Array = []
var is_generating: bool = false
var mesh_library: MeshLibrary = MeshLibrary.new()

var materials: Dictionary = {}

func _ready() -> void:
	get_viewport().use_occlusion_culling = true
	get_viewport().use_taa = false
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED

	if not _initialize_world_seed():
		# Do not generate or save chunks if the seed cannot be persisted.
		push_error("Could not load or save the world seed.")
		set_process(false)
		get_tree().quit(1)
		return

	_init_materials_and_mesh_lib()

	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.seed = world_seed
	noise.frequency = 0.025

	cave_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	cave_noise.seed = world_seed ^ 0x45D9F3B
	cave_noise.frequency = 0.04

	_setup_environment_and_sun()

func _initialize_world_seed() -> bool:
	var dir := DirAccess.open("user://")
	if dir == null:
		return false
	if not dir.dir_exists("saves") and dir.make_dir("saves") != OK:
		return false

	if FileAccess.file_exists(WORLD_SEED_PATH):
		var file := FileAccess.open(WORLD_SEED_PATH, FileAccess.READ)
		if file == null or file.get_length() != 4:
			return false
		world_seed = file.get_32()
		return file.get_error() == OK and world_seed <= 0x7FFFFFFF

	# Older saves lack seed metadata: preserve their chunks, but warn
	# that a new seed cannot undo terrain seams already present.
	var saves_dir := DirAccess.open("user://saves")
	if saves_dir == null:
		return false
	for name in saves_dir.get_files():
		if name.begins_with("chunk_") and name.ends_with(".dat"):
			push_warning("Legacy chunks have no recorded seed. Existing chunks are preserved; newly generated terrain may differ at their edges.")
			break

	world_seed = randi() & 0x7FFFFFFF
	var temp_path := WORLD_SEED_PATH + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_32(world_seed)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		return false
	return DirAccess.rename_absolute(temp_path, WORLD_SEED_PATH) == OK

func _init_materials_and_mesh_lib() -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(1, 1, 1)

	materials["grass_top"] = _create_material("res://grass_top.png", false, Color("59b34c"))
	materials["grass_side"] = _create_material("res://grass_side.png", false)
	materials["dirt"] = _create_material("res://dirt.png", false)
	materials["stone"] = _create_material("res://stone.png", false)
	materials["oak_planks"] = _create_material("res://oak_planks.png", false)
	materials["glass"] = _create_material("res://glass.png", true)
	materials["oak_log"] = _create_material("res://oak_log.png", false)
	materials["oak_leaves"] = _create_material("res://oak_leaves.png", true, Color("4da839"), true)
	materials["water"] = _create_water_material()

	for id in [0, 1, 2, 3, 4, 5, 6, 8]:
		mesh_library.create_item(id)
		var box_mesh := BoxMesh.new()
		box_mesh.size = Vector3(1, 1, 1)
		var mat: Material = materials["dirt"]
		match id:
			0: mat = materials["grass_top"]
			1: mat = materials["dirt"]
			2: mat = materials["stone"]
			3: mat = materials["oak_planks"]
			4: mat = materials["glass"]
			5: mat = materials["oak_log"]
			6: mat = materials["oak_leaves"]
			7: mat = materials["oak_planks"]
			8: mat = materials["water"]
		box_mesh.material = mat
		mesh_library.set_item_mesh(id, box_mesh)
		mesh_library.set_item_shapes(id, [shape, Transform3D()])

func _setup_environment_and_sun() -> void:
	var existing_sun := get_node_or_null("Sun")
	if existing_sun:
		remove_child(existing_sun)
		existing_sun.queue_free()

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-60, -45, 0)
	sun.shadow_enabled = true
	sun.light_angular_distance = 0.5
	sun.directional_shadow_max_distance = 60.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)

	var existing_env := get_node_or_null("WorldEnvironment")
	if existing_env:
		remove_child(existing_env)
		existing_env.queue_free()

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("78a7ff")
	sky_mat.sky_horizon_color = Color("c1d6ff")

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ssao_enabled = false
	env.sdfgi_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.ambient_light_source = Environment.AMBIENT_SOURCE_BG

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

func _process(_delta: float) -> void:
	if player == null:
		return

	var p_chunk = Vector2i(
		int(floor(player.global_position.x / CHUNK_SIZE)),
		int(floor(player.global_position.z / CHUNK_SIZE))
	)
	if p_chunk != current_player_chunk:
		current_player_chunk = p_chunk
		update_chunks(p_chunk)

	var player_chunk = Vector2(floor(player.global_position.x / CHUNK_SIZE), floor(player.global_position.z / CHUNK_SIZE))
	for chunk_pos in loaded_chunks.keys():
		if player_chunk.distance_to(Vector2(chunk_pos)) > RENDER_DISTANCE + 2:
			_save_chunk(chunk_pos)
			unload_chunk(chunk_pos)
			break

	if not is_generating and chunk_queue.size() > 0:
		chunk_queue.sort_custom(func(a, b): return Vector2(a).distance_squared_to(Vector2(current_player_chunk)) < Vector2(b).distance_squared_to(Vector2(current_player_chunk)))
		var next_chunk = chunk_queue.pop_front()
		generate_chunk(next_chunk)

	if chunk_queue.is_empty() and not is_generating and player.is_loading and loaded_chunks.size() > 0:
		player.finish_loading()

func update_chunks(p_chunk: Vector2i) -> void:
	for x in range(-RENDER_DISTANCE, RENDER_DISTANCE + 1):
		for y in range(-RENDER_DISTANCE, RENDER_DISTANCE + 1):
			var chunk_pos = p_chunk + Vector2i(x, y)
			if not loaded_chunks.has(chunk_pos) and not chunk_queue.has(chunk_pos):
				chunk_queue.append(chunk_pos)

func get_block_id(global_pos: Vector3) -> int:
	# Если проверяем коллизию ниже нулевого уровня мира - считаем, что там твердый блок (Бедрок)
	if global_pos.y < 0.0:
		return 2 # Возвращаем ID камня или бедрока, чтобы физика остановила игрока

	var gx: int = int(floor(global_pos.x))
	var gy: int = int(floor(global_pos.y))
	var gz: int = int(floor(global_pos.z))

	if gy < 0 or gy >= CHUNK_HEIGHT:
		return -1

	var cx: int = int(floor(float(gx) / CHUNK_SIZE))
	var cz: int = int(floor(float(gz) / CHUNK_SIZE))
	var chunk_pos := Vector2i(cx, cz)

	if not loaded_chunks.has(chunk_pos):
		return 2

	var chunk_data: Array = loaded_chunks[chunk_pos]
	var lx: int = gx - cx * CHUNK_SIZE
	var lz: int = gz - cz * CHUNK_SIZE

	var idx: int = lx + gy * CHUNK_SIZE + lz * CHUNK_SIZE * CHUNK_HEIGHT
	return chunk_data[idx]

func set_block_id(global_pos: Vector3, block_id: int) -> void:
	var gx: int = int(floor(global_pos.x))
	var gy: int = int(floor(global_pos.y))
	var gz: int = int(floor(global_pos.z))

	if gy < 0 or gy >= CHUNK_HEIGHT:
		return

	var cx: int = int(floor(float(gx) / CHUNK_SIZE))
	var cz: int = int(floor(float(gz) / CHUNK_SIZE))
	var chunk_pos := Vector2i(cx, cz)

	if not loaded_chunks.has(chunk_pos):
		return

	var chunk_data: Array = loaded_chunks[chunk_pos]
	var lx: int = gx - cx * CHUNK_SIZE
	var lz: int = gz - cz * CHUNK_SIZE

	var idx: int = lx + gy * CHUNK_SIZE + lz * CHUNK_SIZE * CHUNK_HEIGHT
	chunk_data[idx] = block_id

	build_chunk_mesh(chunk_pos)

	if lx == 0 and loaded_chunks.has(chunk_pos + Vector2i(-1, 0)):
		build_chunk_mesh(chunk_pos + Vector2i(-1, 0))
	elif lx == CHUNK_SIZE - 1 and loaded_chunks.has(chunk_pos + Vector2i(1, 0)):
		build_chunk_mesh(chunk_pos + Vector2i(1, 0))
	if lz == 0 and loaded_chunks.has(chunk_pos + Vector2i(0, -1)):
		build_chunk_mesh(chunk_pos + Vector2i(0, -1))
	elif lz == CHUNK_SIZE - 1 and loaded_chunks.has(chunk_pos + Vector2i(0, 1)):
		build_chunk_mesh(chunk_pos + Vector2i(0, 1))

const DIRS = [
	Vector3i(1, 0, 0),
	Vector3i(-1, 0, 0),
	Vector3i(0, 1, 0),
	Vector3i(0, -1, 0),
	Vector3i(0, 0, 1),
	Vector3i(0, 0, -1)
]

func build_chunk_mesh(chunk_pos: Vector2i) -> void:
	if not loaded_chunks.has(chunk_pos):
		return

	var chunk_data: Array = loaded_chunks[chunk_pos]

	if chunk_meshes.has(chunk_pos):
		chunk_meshes[chunk_pos].queue_free()
		chunk_meshes.erase(chunk_pos)

	var st_dict: Dictionary = {}
	var vert_count_dict: Dictionary = {}

	for z in range(CHUNK_SIZE):
		for y in range(CHUNK_HEIGHT):
			for x in range(CHUNK_SIZE):
				var idx: int = x + y * CHUNK_SIZE + z * CHUNK_SIZE * CHUNK_HEIGHT
				var block_id: int = chunk_data[idx]
				if block_id == -1:
					continue

				var fx: float = float(x)
				var fy: float = float(y)
				var fz: float = float(z)

				for dir in DIRS:
					var nx: int = x + dir.x
					var ny: int = y + dir.y
					var nz: int = z + dir.z

					var is_empty: bool = (
						nx < 0 or nx >= CHUNK_SIZE or
						ny < 0 or ny >= CHUNK_HEIGHT or
						nz < 0 or nz >= CHUNK_SIZE or
						chunk_data[nx + ny * CHUNK_SIZE + nz * CHUNK_SIZE * CHUNK_HEIGHT] == -1
					)

					if not is_empty:
						continue

					var normal := Vector3(dir)
					var verts: Array = []
					var face_type: int = 2

					if dir == Vector3i(1, 0, 0): # +X
						verts = [
							Vector3(fx + 1.0, fy + 1.0, fz + 1.0),
							Vector3(fx + 1.0, fy + 1.0, fz),
							Vector3(fx + 1.0, fy, fz),
							Vector3(fx + 1.0, fy, fz + 1.0)
						]
					elif dir == Vector3i(-1, 0, 0): # -X
						verts = [
							Vector3(fx, fy + 1.0, fz),
							Vector3(fx, fy + 1.0, fz + 1.0),
							Vector3(fx, fy, fz + 1.0),
							Vector3(fx, fy, fz)
						]
					elif dir == Vector3i(0, 1, 0): # +Y
						face_type = 0
						verts = [
							Vector3(fx, fy + 1.0, fz),
							Vector3(fx + 1.0, fy + 1.0, fz),
							Vector3(fx + 1.0, fy + 1.0, fz + 1.0),
							Vector3(fx, fy + 1.0, fz + 1.0)
						]
					elif dir == Vector3i(0, -1, 0): # -Y
						face_type = 1
						verts = [
							Vector3(fx, fy, fz + 1.0),
							Vector3(fx + 1.0, fy, fz + 1.0),
							Vector3(fx + 1.0, fy, fz),
							Vector3(fx, fy, fz)
						]
					elif dir == Vector3i(0, 0, 1): # +Z
						verts = [
							Vector3(fx, fy + 1.0, fz + 1.0),
							Vector3(fx + 1.0, fy + 1.0, fz + 1.0),
							Vector3(fx + 1.0, fy, fz + 1.0),
							Vector3(fx, fy, fz + 1.0)
						]
					elif dir == Vector3i(0, 0, -1): # -Z
						verts = [
							Vector3(fx + 1.0, fy + 1.0, fz),
							Vector3(fx, fy + 1.0, fz),
							Vector3(fx, fy, fz),
							Vector3(fx + 1.0, fy, fz)
						]

					var mat: Material = _get_face_material(block_id, face_type)
					_add_quad(st_dict, vert_count_dict, mat, normal, verts)

	if st_dict.is_empty():
		return

	var mesh := ArrayMesh.new()
	for mat in st_dict:
		var st: SurfaceTool = st_dict[mat]
		st.set_material(mat)
		st.commit(mesh)

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = mesh
	mesh_inst.position = Vector3(chunk_pos.x * CHUNK_SIZE, 0, chunk_pos.y * CHUNK_SIZE)
	add_child(mesh_inst)
	chunk_meshes[chunk_pos] = mesh_inst

func _add_quad(st_dict: Dictionary, vert_count_dict: Dictionary, mat: Material, normal: Vector3, verts: Array) -> void:
	if not st_dict.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st_dict[mat] = st
		vert_count_dict[mat] = 0

	var st: SurfaceTool = st_dict[mat]
	var vc: int = vert_count_dict[mat]

	st.set_normal(normal)
	st.set_uv(Vector2(0, 0)); st.add_vertex(verts[0])
	st.set_uv(Vector2(1, 0)); st.add_vertex(verts[1])
	st.set_uv(Vector2(1, 1)); st.add_vertex(verts[2])
	st.set_uv(Vector2(0, 1)); st.add_vertex(verts[3])

	st.add_index(vc + 0); st.add_index(vc + 1); st.add_index(vc + 2)
	st.add_index(vc + 0); st.add_index(vc + 2); st.add_index(vc + 3)
	vert_count_dict[mat] = vc + 4

func _get_face_material(block_id: int, face_idx: int) -> Material:
	match block_id:
		0:
			if face_idx == 0:
				return materials["grass_top"]
			elif face_idx == 1:
				return materials["dirt"]
			else:
				return materials["grass_side"]
		1:
			return materials["dirt"]
		2:
			return materials["stone"]
		3:
			return materials["oak_planks"]
		4:
			return materials["glass"]
		5:
			return materials["oak_log"]
		6:
			return materials["oak_leaves"]
		8:
			return materials["water"]
		_:
			return materials["stone"]

func _calculate_chunk_data(chunk_pos: Vector2i) -> Array[int]:
	var chunk_data: Array[int] = []
	chunk_data.resize(CHUNK_SIZE * CHUNK_HEIGHT * CHUNK_SIZE)
	chunk_data.fill(-1)

	# Use a local RNG so the same chunk has the same trees regardless
	# of when it is explored or which other chunks were generated first.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(chunk_pos.x, world_seed, chunk_pos.y))

	var sea_level: int = 24
	var base_height: int = 28

	for lx in range(CHUNK_SIZE):
		for lz in range(CHUNK_SIZE):
			var gx = chunk_pos.x * CHUNK_SIZE + lx
			var gz = chunk_pos.y * CHUNK_SIZE + lz
			var surface_y = clampi(base_height + int(noise.get_noise_2d(gx, gz) * 12.0), 4, CHUNK_HEIGHT - 10)

			if surface_y < sea_level:
				for y in range(surface_y + 1, sea_level + 1):
					var widx = lx + y * CHUNK_SIZE + lz * CHUNK_SIZE * CHUNK_HEIGHT
					chunk_data[widx] = 8

			var top_idx = lx + surface_y * CHUNK_SIZE + lz * CHUNK_SIZE * CHUNK_HEIGHT
			chunk_data[top_idx] = 0

			if surface_y >= sea_level and rng.randf() < 0.015:
				_build_tree_in_chunk(chunk_data, lx, surface_y + 1, lz, rng)

			for y in range(maxi(0, surface_y - 2), surface_y):
				var didx = lx + y * CHUNK_SIZE + lz * CHUNK_SIZE * CHUNK_HEIGHT
				chunk_data[didx] = 1

			for y in range(0, maxi(0, surface_y - 2)):
				var sidx = lx + y * CHUNK_SIZE + lz * CHUNK_SIZE * CHUNK_HEIGHT
				chunk_data[sidx] = 2

	return chunk_data

func _build_tree_in_chunk(chunk_data: Array[int], tx: int, ty: int, tz: int, rng: RandomNumberGenerator) -> void:
	var height = rng.randi_range(4, 5)

	for y in range(height):
		var cy = ty + y
		if cy < CHUNK_HEIGHT:
			var idx = tx + cy * CHUNK_SIZE + tz * CHUNK_SIZE * CHUNK_HEIGHT
			chunk_data[idx] = 5

	for dx in range(-2, 3):
		for dy in range(height - 2, height + 1):
			for dz in range(-2, 3):
				if abs(dx) == 2 and abs(dz) == 2 and (dy == height or rng.randf() < 0.5):
					continue
				if dx == 0 and dz == 0 and dy < height:
					continue
				var lx = tx + dx
				var ly = ty + dy
				var lz = tz + dz
				if lx >= 0 and lx < CHUNK_SIZE and lz >= 0 and lz < CHUNK_SIZE and ly >= 0 and ly < CHUNK_HEIGHT:
					var idx = lx + ly * CHUNK_SIZE + lz * CHUNK_SIZE * CHUNK_HEIGHT
					if chunk_data[idx] == -1:
						chunk_data[idx] = 6

func generate_chunk(chunk_pos: Vector2i) -> void:
	is_generating = true

	if _load_chunk(chunk_pos):
		is_generating = false
		return

	var chunk_data: Array[int] = _calculate_chunk_data(chunk_pos)
	loaded_chunks[chunk_pos] = chunk_data
	build_chunk_mesh(chunk_pos)
	_save_chunk(chunk_pos)

	is_generating = false

func unload_chunk(chunk_pos: Vector2i) -> void:
	if chunk_queue.has(chunk_pos):
		chunk_queue.erase(chunk_pos)

	if chunk_meshes.has(chunk_pos):
		chunk_meshes[chunk_pos].queue_free()
		chunk_meshes.erase(chunk_pos)

	loaded_chunks.erase(chunk_pos)

func _get_chunk_path(chunk_pos: Vector2) -> String:
	return "user://saves/chunk_%d_%d.dat" % [chunk_pos.x, chunk_pos.y]

func _save_chunk(chunk_pos: Vector2) -> void:
	var c_pos := Vector2i(int(chunk_pos.x), int(chunk_pos.y))
	if not loaded_chunks.has(c_pos):
		return
	var file := FileAccess.open(_get_chunk_path(chunk_pos), FileAccess.WRITE)
	if file:
		file.store_var(loaded_chunks[c_pos])

func _load_chunk(chunk_pos: Vector2) -> bool:
	var path := _get_chunk_path(chunk_pos)
	if not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return false
	var data = file.get_var()
	if not (data is Array) or data.size() != CHUNK_SIZE * CHUNK_HEIGHT * CHUNK_SIZE:
		return false
	var c_pos := Vector2i(int(chunk_pos.x), int(chunk_pos.y))
	loaded_chunks[c_pos] = data
	build_chunk_mesh(c_pos)
	return true

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		for chunk_pos in active_chunks.keys():
			_save_chunk(chunk_pos)
		get_tree().quit()

func _create_material(tex_path: String, transparent: bool = false, tint: Color = Color.WHITE, alpha_scissor: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var tex = load(tex_path) as Texture2D
	mat.albedo_texture = tex
	mat.albedo_color = tint
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	if alpha_scissor:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = 0.5
	elif transparent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat

func _create_water_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	mat.albedo_color = Color(0.15, 0.45, 0.85, 0.5)
	mat.roughness = 0.1
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	return mat
