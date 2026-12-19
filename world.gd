extends Node3D

const CHUNK_SIZE: int = 16
const CHUNK_HEIGHT: int = 96
const LEGACY_HEIGHT: int = 64
const Items = preload("res://craft_items.gd")
const Furnace = preload("res://furnace.gd")
var furnaces := {}
const Terrain = preload("res://terrain_generator.gd")
const Blocks = preload("res://terrain_blocks.gd")
var chunk_height := CHUNK_HEIGHT
var z_stride := CHUNK_SIZE * CHUNK_HEIGHT
var generator := Terrain.new()
var legacy_world := false
var save_root := "user://saves_v2"
var seed_path := ""
var spawn_origin := Vector2i.ZERO
const RENDER_DISTANCE: int = 3
var render_distance: int = RENDER_DISTANCE
const TORCH_WIDTH := 0.16
const TORCH_HEIGHT := 0.625
const MAX_TORCH_LIGHTS := 12

@onready var player: CharacterBody3D = $Player
var noise = FastNoiseLite.new()
var cave_noise = FastNoiseLite.new()
var world_seed: int = 0

var loaded_chunks: Dictionary = {} # Vector2i -> Array[int]
var chunk_meshes: Dictionary = {}  # Vector2i -> MeshInstance3D
var current_player_chunk: Vector2i = Vector2i(999999, 999999)
var chunk_queue: Array[Vector2i] = []
var unload_queue: Array[Vector2i] = []
var dirty_chunks: Dictionary = {}
var is_generating: bool = false
var mesh_library: MeshLibrary = MeshLibrary.new()

var materials: Dictionary = {}
var chunk_torches: Dictionary = {}
var torch_lights: Array[OmniLight3D] = []
var torch_light_timer := 0.0

func _ready() -> void:
	get_viewport().use_occlusion_culling = true
	get_viewport().use_taa = false
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED

	# Version 2 uses a separate world folder. Legacy terrain keeps its old
	# seed, generator, dimensions and file format; nothing is migrated/deleted.
	legacy_world = OS.get_cmdline_user_args().has("--legacy-world")
	if legacy_world:
		save_root = "user://saves"
		chunk_height = LEGACY_HEIGHT
	z_stride = CHUNK_SIZE * chunk_height
	seed_path = save_root + "/world_seed.dat"
	if not _initialize_world_seed():
		# Do not generate or save chunks if the seed cannot be persisted.
		push_error("Could not load or save the world seed.")
		set_process(false)
		get_tree().quit(1)
		return

	_load_furnaces()
	_init_materials_and_mesh_lib()

	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.seed = world_seed
	noise.frequency = 0.025

	cave_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	cave_noise.seed = world_seed ^ 0x45D9F3B
	cave_noise.frequency = 0.04

	if not legacy_world:
		generator.configure(world_seed)
		spawn_origin = generator.spawn_column()
		var initial := generator.sample_column(spawn_origin.x, spawn_origin.y)
		player.global_position = Vector3(spawn_origin.x + 0.5, initial.height + 2.0, spawn_origin.y + 0.5)
	_setup_environment_and_sun()

func _initialize_world_seed() -> bool:
	if not DirAccess.dir_exists_absolute(save_root) and DirAccess.make_dir_recursive_absolute(save_root) != OK:
		return false

	if FileAccess.file_exists(seed_path):
		var file := FileAccess.open(seed_path, FileAccess.READ)
		if file == null or file.get_length() != 4:
			return false
		world_seed = file.get_32()
		return file.get_error() == OK and world_seed <= 0x7FFFFFFF

	# Older saves lack seed metadata: preserve their chunks, but warn
	# that a new seed cannot undo terrain seams already present.
	var saves_dir := DirAccess.open(save_root)
	if saves_dir == null:
		return false
	for name in saves_dir.get_files():
		if name.begins_with("chunk_") and name.ends_with(".dat"):
			push_warning("Legacy chunks have no recorded seed. Existing chunks are preserved; newly generated terrain may differ at their edges.")
			break

	world_seed = randi() & 0x7FFFFFFF
	var temp_path := seed_path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_32(world_seed)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		return false
	return DirAccess.rename_absolute(temp_path, seed_path) == OK

func _init_materials_and_mesh_lib() -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(1, 1, 1)

	materials["grass_top"] = _create_material("res://grass_top.png", false, Color("59b34c"))
	materials["grass_side"] = _create_material("res://grass_side.png", false)
	materials["dirt"] = _create_material("res://dirt.png", false)
	materials["stone"] = _create_material("res://stone.png", false)
	materials["oak_planks"] = _create_material("res://oak_planks.png", false)
	materials["glass"] = _create_material("res://glass.png", true, Color.WHITE, true)
	materials["oak_log"] = _create_material("res://oak_log.png", false)
	materials["oak_leaves"] = _create_material("res://oak_leaves.png", true, Color("78ab58"), true)
	materials["water"] = _create_water_material()

	materials["workbench"] = _create_material("res://icon_workbench.png", false)
	materials["torch_wood"] = _create_material("res://oak_log.png", false, Color("e8c99a"))
	materials["torch_flame"] = _flame_material(Color("ff8c24"))
	materials["torch_core"] = _flame_material(Color("ffe071"))
	for id in range(Blocks.SAND, Blocks.BEDROCK + 1):
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = Blocks.texture(id)
		mat.albedo_color = Color(0.70, 0.70, 0.70)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		if id == Blocks.PINE_LEAVES:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			mat.alpha_scissor_threshold = 0.5
		materials["natural_%d" % id] = mat
	var pine_top := StandardMaterial3D.new()
	pine_top.albedo_texture = Blocks.texture(Blocks.PINE_LOG, 0)
	pine_top.albedo_color = Color(0.70, 0.70, 0.70)
	pine_top.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	materials["pine_top"] = pine_top
	for id in range(Blocks.BEDROCK + 1):
		mesh_library.create_item(id)
		if id == 7:
			var surfaces := {}
			var counts := {}
			_add_torch(surfaces, counts, Vector3(-0.5, -TORCH_HEIGHT * 0.5, -0.5))
			mesh_library.set_item_mesh(id, _commit_surfaces(surfaces))
			# Torches are traversable, unlike full blocks.
			continue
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
			9: mat = materials["workbench"]
			8: mat = materials["water"]
			_: mat = materials.get("natural_%d" % id, materials["stone"])
		box_mesh.material = mat
		mesh_library.set_item_mesh(id, box_mesh)
		mesh_library.set_item_shapes(id, [shape, Transform3D()])

	for id in range(Items.STICK, Items.LAST_ID + 1):
		mesh_library.create_item(id)
		mesh_library.set_item_mesh(id, Items.mesh_for(id))
		if Items.is_block(id):
			mesh_library.set_item_shapes(id, [shape, Transform3D()])
			materials["natural_%d" % id] = Items.mesh_for(id).material

func _setup_environment_and_sun() -> void:
	var existing_sun := get_node_or_null("Sun")
	if existing_sun:
		remove_child(existing_sun)
		existing_sun.queue_free()

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-60, -45, 0)
	sun.shadow_enabled = true
	sun.light_energy = 0.50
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
	sky_mat.ground_horizon_color = Color("c1d6ff")
	sky_mat.ground_bottom_color = Color("91a9bf")

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ssao_enabled = false
	env.sdfgi_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d4dfeb")
	env.ambient_light_energy = 0.32
	env.ambient_light_sky_contribution = 0.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color("b0c5df")
	env.fog_sky_affect = 0.0
	env.fog_depth_begin = float(render_distance * CHUNK_SIZE) * 0.65
	env.fog_depth_end = float(render_distance * CHUNK_SIZE) * 1.25
	env.fog_density = 0.72

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

func _process(delta: float) -> void:
	if player == null:
		return

	var p_chunk = Vector2i(
		int(floor(player.global_position.x / CHUNK_SIZE)),
		int(floor(player.global_position.z / CHUNK_SIZE))
	)
	if p_chunk != current_player_chunk:
		current_player_chunk = p_chunk
		update_chunks(p_chunk)

	if not unload_queue.is_empty():
		var old := unload_queue.pop_back() as Vector2i
		if dirty_chunks.has(old):
			_save_chunk(old)
		if not dirty_chunks.has(old):
			unload_chunk(old)

	if not is_generating and not chunk_queue.is_empty():
		generate_chunk(chunk_queue.pop_back())

	if chunk_queue.is_empty() and not is_generating and player.is_loading and loaded_chunks.size() > 0:
		if not legacy_world or player.respawning:
			_place_initial_player()
		player.finish_loading()

	for pos in furnaces:
		if loaded_chunks.has(Vector2i(floori(pos.x / 16.0), floori(pos.z / 16.0))) and get_block_id(Vector3(pos)) == Items.FURNACE:
			Furnace.tick(furnaces[pos], delta)
	torch_light_timer -= delta
	if torch_light_timer <= 0.0:
		torch_light_timer = 0.35
		_refresh_torch_lights()

func request_respawn() -> void:
	# Resume only once the spawn-area chunks have been generated/loaded.
	player.global_position = Vector3(spawn_origin.x + 0.5,chunk_height+2.0,spawn_origin.y+0.5)
	current_player_chunk = Vector2i(999999,999999)

func _place_initial_player() -> void:
	# Read actual terrain, including persisted edits, before allowing movement.
	# Avoid forest canopies and place the player on dry ground with clear headroom.
	for radius in range(0, 13):
		for dx in range(-radius, radius + 1):
			for dz in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dz)) != radius:
					continue
				var x := spawn_origin.x + dx
				var z := spawn_origin.y + dz
				if not loaded_chunks.has(Vector2i(floori(x/16.0),floori(z/16.0))):
					continue
				for y in range(chunk_height - 3, 0, -1):
					var id := get_block_id(Vector3(x, y, z))
					if id == -1:
						continue
					if id in [0, 1, 2, Blocks.SAND, Blocks.SNOW, Blocks.GRAVEL, Blocks.SANDSTONE] and get_block_id(Vector3(x, y + 1, z)) == -1 and get_block_id(Vector3(x, y + 2, z)) == -1:
						player.global_position = Vector3(x + 0.5, y + 1.0, z + 0.5)
						player.velocity = Vector3.ZERO
						return
					break
	# If old edits block every nearby dry cell, fall from above the terrain.
	player.global_position.y = float(chunk_height + 2)
	player.spawn_protected = true
	player.velocity = Vector3.ZERO

func update_chunks(p_chunk: Vector2i) -> void:
	# Rebuild queues only on crossing a chunk boundary, dropping stale requests.
	chunk_queue.clear()
	unload_queue.clear()
	for pos in loaded_chunks:
		if maxi(absi(p_chunk.x - pos.x), absi(p_chunk.y - pos.y)) > render_distance + 1:
			unload_queue.append(pos)
	for x in range(-render_distance, render_distance + 1):
		for z in range(-render_distance, render_distance + 1):
			var pos := p_chunk + Vector2i(x, z)
			if not loaded_chunks.has(pos):
				chunk_queue.append(pos)
	chunk_queue.sort_custom(func(a: Vector2i, b: Vector2i):
		return a.distance_squared_to(p_chunk) > b.distance_squared_to(p_chunk))

func apply_graphics(distance: int, shadows: bool, brightness: float) -> void:
	var next_distance := clampi(distance, 2, 5)
	if render_distance != next_distance:
		render_distance = next_distance
		if current_player_chunk != Vector2i(999999, 999999):
			update_chunks(current_player_chunk)
			# Explicit decreases should also remove the old margin.
			for pos: Vector2i in loaded_chunks:
				if maxi(absi(current_player_chunk.x - pos.x), absi(current_player_chunk.y - pos.y)) > render_distance and not unload_queue.has(pos):
					unload_queue.append(pos)
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		sun.shadow_enabled = shadows
		sun.directional_shadow_max_distance = minf(60.0, float(render_distance * CHUNK_SIZE))
	var environment_node := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if environment_node and environment_node.environment:
		environment_node.environment.adjustment_enabled = not is_equal_approx(brightness, 1.0)
		environment_node.environment.adjustment_brightness = brightness
		environment_node.environment.fog_depth_begin = float(render_distance * CHUNK_SIZE) * 0.65
		environment_node.environment.fog_depth_end = float(render_distance * CHUNK_SIZE) * 1.25

func get_block_id(global_pos: Vector3) -> int:
	# Если проверяем коллизию ниже нулевого уровня мира - считаем, что там твердый блок (Бедрок)
	if global_pos.y < 0.0:
		return 2 # Возвращаем ID камня или бедрока, чтобы физика остановила игрока

	var gx: int = int(floor(global_pos.x))
	var gy: int = int(floor(global_pos.y))
	var gz: int = int(floor(global_pos.z))

	if gy < 0 or gy >= chunk_height:
		return -1

	var cx: int = int(floor(float(gx) / CHUNK_SIZE))
	var cz: int = int(floor(float(gz) / CHUNK_SIZE))
	var chunk_pos := Vector2i(cx, cz)

	if not loaded_chunks.has(chunk_pos):
		return 2

	var chunk_data: Array = loaded_chunks[chunk_pos]
	var lx: int = gx - cx * CHUNK_SIZE
	var lz: int = gz - cz * CHUNK_SIZE

	var idx: int = lx + gy * CHUNK_SIZE + lz * CHUNK_SIZE * chunk_height
	return chunk_data[idx]

func set_block_id(global_pos: Vector3, block_id: int) -> void:
	if block_id != -1 and not Items.is_block(block_id):
		return
	var gx: int = int(floor(global_pos.x))
	var gy: int = int(floor(global_pos.y))
	var gz: int = int(floor(global_pos.z))

	if gy < 0 or gy >= chunk_height:
		return

	var cx: int = int(floor(float(gx) / CHUNK_SIZE))
	var cz: int = int(floor(float(gz) / CHUNK_SIZE))
	var chunk_pos := Vector2i(cx, cz)

	if not loaded_chunks.has(chunk_pos):
		return

	var chunk_data: Array = loaded_chunks[chunk_pos]
	var lx: int = gx - cx * CHUNK_SIZE
	var lz: int = gz - cz * CHUNK_SIZE

	var idx: int = lx + gy * CHUNK_SIZE + lz * CHUNK_SIZE * chunk_height
	if chunk_data[idx] == block_id:
		return
	chunk_data[idx] = block_id
	dirty_chunks[chunk_pos] = true
	# Solid chunks retain their own boundary faces. Only water at a shared edge
	# depends on the adjacent cell and may need a neighbor rebuild.
	build_chunk_mesh(chunk_pos)
	if lx == 0:
		_rebuild_water_edge(chunk_pos + Vector2i(-1, 0), Vector3(gx - 1, gy, gz))
	if lx == CHUNK_SIZE - 1:
		_rebuild_water_edge(chunk_pos + Vector2i(1, 0), Vector3(gx + 1, gy, gz))
	if lz == 0:
		_rebuild_water_edge(chunk_pos + Vector2i(0, -1), Vector3(gx, gy, gz - 1))
	if lz == CHUNK_SIZE - 1:
		_rebuild_water_edge(chunk_pos + Vector2i(0, 1), Vector3(gx, gy, gz + 1))

func _rebuild_water_edge(pos: Vector2i, cell: Vector3) -> void:
	if loaded_chunks.has(pos) and get_block_id(cell) == 8:
		build_chunk_mesh(pos)

const FACE_NORMALS = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
const FACE_OFFSETS = [
	[Vector3(1,1,1), Vector3(1,1,0), Vector3(1,0,0), Vector3(1,0,1)],
	[Vector3(0,1,0), Vector3(0,1,1), Vector3(0,0,1), Vector3(0,0,0)],
	[Vector3(0,1,0), Vector3(1,1,0), Vector3(1,1,1), Vector3(0,1,1)],
	[Vector3(0,0,1), Vector3(1,0,1), Vector3(1,0,0), Vector3(0,0,0)],
	[Vector3(0,1,1), Vector3(1,1,1), Vector3(1,0,1), Vector3(0,0,1)],
	[Vector3(1,1,0), Vector3(0,1,0), Vector3(0,0,0), Vector3(1,0,0)]
]
# IDs are shifted by one to represent air (-1) as bit zero.
# Keep faces behind cutouts; retain leaf interior faces and suppress shared
# glass/water faces. Full solid neighbors still hide faces.
const CUTOUT_NEIGHBORS := (1 << 0) | (1 << 5) | (1 << 7) | (1 << 8) | (1 << 9) | (1 << (Blocks.PINE_LEAVES + 1))

func build_chunk_mesh(chunk_pos: Vector2i) -> void:
	if not loaded_chunks.has(chunk_pos):
		return
	var cells: Array = loaded_chunks[chunk_pos]
	var surfaces := {}
	var counts := {}
	var torches: Array[Vector3] = []
	for z in range(CHUNK_SIZE):
		for y in range(chunk_height):
			var row := y * CHUNK_SIZE + z * z_stride
			for x in range(CHUNK_SIZE):
				var i := row + x
				var id: int = cells[i]
				if id == -1:
					continue
				if id == 7:
					var torch_origin := Vector3(x, y, z)
					_add_torch(surfaces, counts, torch_origin)
					torches.append(torch_origin + Vector3(chunk_pos.x * CHUNK_SIZE + 0.5, TORCH_HEIGHT, chunk_pos.y * CHUNK_SIZE + 0.5))
					continue
				# Flat-index tests avoid vector arithmetic and allocations in solid terrain.
				var faces := 0
				var mask := CUTOUT_NEIGHBORS
				if id == 4: mask ^= 1 << 5
				if id == 8: mask ^= 1 << 9
				if x == CHUNK_SIZE - 1 or (mask & (1 << (cells[i + 1] + 1))) != 0: faces |= 1
				if x == 0 or (mask & (1 << (cells[i - 1] + 1))) != 0: faces |= 2
				if y == chunk_height - 1 or (mask & (1 << (cells[i + CHUNK_SIZE] + 1))) != 0: faces |= 4
				if y == 0 or (mask & (1 << (cells[i - CHUNK_SIZE] + 1))) != 0: faces |= 8
				if z == CHUNK_SIZE - 1 or (mask & (1 << (cells[i + z_stride] + 1))) != 0: faces |= 16
				if z == 0 or (mask & (1 << (cells[i - z_stride] + 1))) != 0: faces |= 32
				# Water is a connected surface rather than an opaque chunk shell.
				# Predict the neighboring natural column when it is not loaded.
				if id == 8:
					var gx := chunk_pos.x * CHUNK_SIZE + x
					var gz := chunk_pos.y * CHUNK_SIZE + z
					if x == CHUNK_SIZE - 1 and not _water_side_visible(gx + 1, y, gz): faces &= ~1
					if x == 0 and not _water_side_visible(gx - 1, y, gz): faces &= ~2
					if z == CHUNK_SIZE - 1 and not _water_side_visible(gx, y, gz + 1): faces &= ~16
					if z == 0 and not _water_side_visible(gx, y, gz - 1): faces &= ~32
				if faces == 0:
					continue
				var origin := Vector3(x, y, z)
				for face in range(6):
					if faces & (1 << face):
						var side := 0 if face == 2 else (1 if face == 3 else 2)
						_add_quad(surfaces, counts, _get_face_material(id, side), origin, face)

	if torches.is_empty():
		if chunk_torches.erase(chunk_pos):
			torch_light_timer = 0.0
	else:
		chunk_torches[chunk_pos] = torches
		torch_light_timer = 0.0
	var instance := chunk_meshes.get(chunk_pos) as MeshInstance3D
	if surfaces.is_empty():
		if instance:
			instance.queue_free()
			chunk_meshes.erase(chunk_pos)
		return
	var mesh := _commit_surfaces(surfaces)
	if not instance:
		instance = MeshInstance3D.new()
		instance.position = Vector3(chunk_pos.x * CHUNK_SIZE, 0, chunk_pos.y * CHUNK_SIZE)
		add_child(instance)
		chunk_meshes[chunk_pos] = instance
	instance.mesh = mesh

func _water_side_visible(x: int, y: int, z: int) -> bool:
	var cx := floori(float(x) / CHUNK_SIZE)
	var cz := floori(float(z) / CHUNK_SIZE)
	if loaded_chunks.has(Vector2i(cx, cz)):
		var id := get_block_id(Vector3(x, y, z))
		return id in [-1, 4, 6, 7, Blocks.PINE_LEAVES]
	var top: int
	var water_level := Terrain.SEA
	if legacy_world:
		top = clampi(28 + int(noise.get_noise_2d(x, z) * 12.0), 4, chunk_height - 10)
		water_level = 24
	else:
		top = generator.sample_column(x, z).height
	# Predicted terrain or water hides the boundary face.
	return y > maxi(top, water_level)

func _commit_surfaces(surfaces: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for mat in surfaces:
		var surface: SurfaceTool = surfaces[mat]
		surface.set_material(mat)
		surface.commit(mesh)
	return mesh

func _add_torch(surfaces: Dictionary, counts: Dictionary, origin: Vector3) -> void:
	_add_box(surfaces, counts, materials["torch_wood"], origin + Vector3(0.45, 0, 0.45), Vector3(0.10, 0.48, 0.10))
	_add_box(surfaces, counts, materials["torch_flame"], origin + Vector3(0.42, 0.48, 0.42), Vector3(TORCH_WIDTH, 0.09, TORCH_WIDTH))
	_add_box(surfaces, counts, materials["torch_core"], origin + Vector3(0.45, 0.57, 0.45), Vector3(0.10, TORCH_HEIGHT - 0.57, 0.10))

func _add_box(surfaces: Dictionary, counts: Dictionary, mat: Material, origin: Vector3, size: Vector3) -> void:
	for face in range(6):
		_add_quad(surfaces, counts, mat, origin, face, size)

func _flame_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	# Unshaded flame keeps its warm pixel colors in bright sunlight as well
	# as darkness. The nearby OmniLight3D provides actual illumination.
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat

func _refresh_torch_lights() -> void:
	var nearest: Array[Vector3] = []
	var p := player.global_position
	for torches in chunk_torches.values():
		for pos: Vector3 in torches:
			if pos.distance_squared_to(p) < 22.0 * 22.0:
				nearest.append(pos)
	nearest.sort_custom(func(a: Vector3, b: Vector3): return a.distance_squared_to(p) < b.distance_squared_to(p))
	var count := mini(MAX_TORCH_LIGHTS, nearest.size())
	while torch_lights.size() < count:
		var light := OmniLight3D.new()
		light.light_color = Color("ffc477")
		light.light_energy = 0.85
		light.omni_range = 7.0
		light.omni_attenuation = 1.3
		light.shadow_enabled = false
		add_child(light)
		torch_lights.append(light)
	for i in range(torch_lights.size()):
		torch_lights[i].visible = i < count
		if i < count:
			torch_lights[i].global_position = nearest[i] + Vector3.UP * 0.07

func _add_quad(st_dict: Dictionary, vert_count_dict: Dictionary, mat: Material, origin: Vector3, face: int, size := Vector3.ONE) -> void:
	if not st_dict.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st_dict[mat] = st
		vert_count_dict[mat] = 0

	var st: SurfaceTool = st_dict[mat]
	var vc: int = vert_count_dict[mat]

	var verts: Array = FACE_OFFSETS[face]
	st.set_normal(FACE_NORMALS[face])
	st.set_uv(Vector2(0, 0)); st.add_vertex(origin + verts[0] * size)
	st.set_uv(Vector2(1, 0)); st.add_vertex(origin + verts[1] * size)
	st.set_uv(Vector2(1, 1)); st.add_vertex(origin + verts[2] * size)
	st.set_uv(Vector2(0, 1)); st.add_vertex(origin + verts[3] * size)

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
		9:
			return materials["workbench"]
		8:
			return materials["water"]
		Blocks.PINE_LOG:
			return materials["pine_top"] if face_idx in [0, 1] else materials["natural_%d" % block_id]
		_:
			return materials.get("natural_%d" % block_id, materials["stone"])

func _calculate_chunk_data(chunk_pos: Vector2i) -> Array[int]:
	if not legacy_world:
		return generator.generate_chunk(chunk_pos)
	return _calculate_legacy_chunk_data(chunk_pos)

func _calculate_legacy_chunk_data(chunk_pos: Vector2i) -> Array[int]:
	var chunk_data: Array[int] = []
	chunk_data.resize(CHUNK_SIZE * chunk_height * CHUNK_SIZE)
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
			var surface_y = clampi(base_height + int(noise.get_noise_2d(gx, gz) * 12.0), 4, chunk_height - 10)

			if surface_y < sea_level:
				for y in range(surface_y + 1, sea_level + 1):
					var widx = lx + y * CHUNK_SIZE + lz * CHUNK_SIZE * chunk_height
					chunk_data[widx] = 8

			var top_idx = lx + surface_y * CHUNK_SIZE + lz * CHUNK_SIZE * chunk_height
			chunk_data[top_idx] = 0

			if surface_y >= sea_level and rng.randf() < 0.015:
				_build_tree_in_chunk(chunk_data, lx, surface_y + 1, lz, rng)

			for y in range(maxi(0, surface_y - 2), surface_y):
				var didx = lx + y * CHUNK_SIZE + lz * CHUNK_SIZE * chunk_height
				chunk_data[didx] = 1

			for y in range(0, maxi(0, surface_y - 2)):
				var sidx = lx + y * CHUNK_SIZE + lz * CHUNK_SIZE * chunk_height
				chunk_data[sidx] = 2

	return chunk_data

func _build_tree_in_chunk(chunk_data: Array[int], tx: int, ty: int, tz: int, rng: RandomNumberGenerator) -> void:
	var height = rng.randi_range(4, 5)

	for y in range(height):
		var cy = ty + y
		if cy < chunk_height:
			var idx = tx + cy * CHUNK_SIZE + tz * CHUNK_SIZE * chunk_height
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
				if lx >= 0 and lx < CHUNK_SIZE and lz >= 0 and lz < CHUNK_SIZE and ly >= 0 and ly < chunk_height:
					var idx = lx + ly * CHUNK_SIZE + lz * CHUNK_SIZE * chunk_height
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
	dirty_chunks[chunk_pos] = true
	_save_chunk(chunk_pos)

	is_generating = false

func unload_chunk(chunk_pos: Vector2i) -> void:
	if chunk_queue.has(chunk_pos):
		chunk_queue.erase(chunk_pos)

	if chunk_meshes.has(chunk_pos):
		chunk_meshes[chunk_pos].queue_free()
		chunk_meshes.erase(chunk_pos)

	loaded_chunks.erase(chunk_pos)
	chunk_torches.erase(chunk_pos)
	torch_light_timer = 0.0

func _get_chunk_path(chunk_pos: Vector2) -> String:
	return save_root + "/chunk_%d_%d.dat" % [chunk_pos.x, chunk_pos.y]

func _save_chunk(chunk_pos: Vector2) -> void:
	var c_pos := Vector2i(int(chunk_pos.x), int(chunk_pos.y))
	if not loaded_chunks.has(c_pos):
		return
	var file := FileAccess.open(_get_chunk_path(chunk_pos), FileAccess.WRITE)
	if file:
		file.store_var(loaded_chunks[c_pos])
		file.flush()
		if file.get_error() == OK:
			dirty_chunks.erase(c_pos)
			return
	push_error("Unable to save chunk %s" % c_pos)

func _load_chunk(chunk_pos: Vector2) -> bool:
	var path := _get_chunk_path(chunk_pos)
	if not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return false
	var data = file.get_var()
	if not (data is Array) or data.size() != CHUNK_SIZE * chunk_height * CHUNK_SIZE:
		return false
	var c_pos := Vector2i(int(chunk_pos.x), int(chunk_pos.y))
	loaded_chunks[c_pos] = data
	build_chunk_mesh(c_pos)
	return true

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_furnaces()
		for chunk_pos in dirty_chunks.keys():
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
	mat.albedo_color = Color(0.10, 0.30, 0.62, 0.68)
	mat.roughness = 0.45
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	return mat

func get_furnace(pos: Vector3i) -> Dictionary:
	if not furnaces.has(pos):
		furnaces[pos] = Furnace.create()
	return furnaces[pos]

func empty_furnace(pos: Vector3i) -> bool:
	if not furnaces.has(pos):
		return true
	for group in ["input", "fuel", "output"]:
		if furnaces[pos][group][0].count > 0:
			return false
	furnaces.erase(pos)
	return true

func save_furnaces() -> void:
	var file := FileAccess.open(save_root + "/furnaces.tmp", FileAccess.WRITE)
	if file == null:
		return
	file.store_var(furnaces)
	file.close()
	DirAccess.rename_absolute(save_root + "/furnaces.tmp", save_root + "/furnaces.dat")

func _load_furnaces() -> void:
	var file := FileAccess.open(save_root + "/furnaces.dat", FileAccess.READ)
	if file:
		var data = file.get_var()
		if data is Dictionary:
			for pos in data:
				if pos is Vector3i and Furnace.valid(data[pos]):
					furnaces[pos] = data[pos]
