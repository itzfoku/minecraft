extends SceneTree
## Run: godot --headless --path . --script res://tests/terrain_test.gd
## Tests use a unique temporary save directory, never the playable worlds.
const Terrain = preload("res://terrain_generator.gd")
const Blocks = preload("res://terrain_blocks.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok:
		print("PASS: ", description)
	else:
		failures += 1
		push_error("FAIL: " + description)

func run() -> void:
	var g := Terrain.new()
	g.configure(42)
	var seen := {}
	var minimum := 100
	var maximum := 0
	var max_step := 0
	for x in range(-768, 769, 8):
		for z in range(-768, 769, 8):
			var column := g.sample_column(x, z)
			seen[column.biome] = true
			minimum = mini(minimum, column.height)
			maximum = maxi(maximum, column.height)
			max_step = maxi(max_step, absi(column.height - g.sample_column(x + 1, z).height))
	check(seen.size() == Terrain.BIOME_NAMES.size(), "all nine biome types appear")
	check(minimum < Terrain.SEA - 5 and maximum > 65 and maximum < Terrain.HEIGHT - 8, "ocean depth and mountains fit world height")
	check(max_step <= 10, "smooth neighboring relief (maximum step %d)" % max_step)
	var first := g.generate_chunk(Vector2i(0, 0))
	var neighbor := g.generate_chunk(Vector2i(1, 0))
	check(first.size() == 16 * 96 * 16 and neighbor.size() == first.size(), "chunk dimensions 16 × 96 × 16")
	check(first == g.generate_chunk(Vector2i(0, 0)) and neighbor == g.generate_chunk(Vector2i(1, 0)), "generation independent of exploration order")
	var second_seed := Terrain.new()
	second_seed.configure(43)
	check(first != second_seed.generate_chunk(Vector2i.ZERO), "different seeds produce different terrain")
	var counts := {}
	var caves := 0
	var all_floor := true
	for pos in [Vector2i.ZERO, Vector2i(-4, 12), Vector2i(3, -2), Vector2i(0, 5), Vector2i(11, -25), Vector2i(-3, 14)]:
		var cells := g.generate_chunk(pos)
		for z in range(16):
			for x in range(16):
				var column := g.sample_column(pos.x * 16 + x, pos.y * 16 + z)
				all_floor = all_floor and cells[x + z * 16 * 96] == Blocks.BEDROCK
				for y in range(96):
					var id: int = cells[x + y * 16 + z * 16 * 96]
					counts[id] = counts.get(id, 0) + 1
					if id == -1 and y > 2 and y < column.height - 4:
						caves += 1
	check(all_floor, "continuous bedrock layer")
	check(caves > 100, "underground noise creates caves (%d air cells)" % caves)
	check(counts.has(Blocks.COAL_ORE) and counts.has(Blocks.IRON_ORE) and counts.has(Blocks.COPPER_ORE), "three ore types occur")
	check(counts.has(Blocks.SAND) and counts.has(Blocks.SNOW) and counts.has(8), "sand, snow and water occur")
	check(counts.has(5) and counts.has(Blocks.PINE_LOG), "deciduous and conifer trunks occur")
	var a: Array[int] = []
	var b: Array[int] = []
	a.resize(16 * 96 * 16); a.fill(-1)
	b.resize(16 * 96 * 16); b.fill(-1)
	g._write_tree(a, Vector2i.ZERO, 15, 40, 7, true)
	g._write_tree(b, Vector2i(1, 0), 15, 40, 7, true)
	check(a.has(Blocks.PINE_LOG) and b.has(Blocks.PINE_LEAVES) and not b.has(Blocks.PINE_LOG), "tree canopy extends across chunk boundary")
	var spawn := g.spawn_column()
	var column := g.sample_column(spawn.x, spawn.y)
	check(column.height > Terrain.SEA and column.height < 58, "spawn seeks dry lowland")

	var folder := "user://terrain_test_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var seed_file := FileAccess.open(folder + "/world_seed.dat", FileAccess.WRITE)
	seed_file.store_32(42)
	seed_file.close()
	var w = load("res://world.tscn").instantiate()
	w.save_root = folder
	root.add_child(w)
	current_scene = w
	w.set_process(false)
	w.player.set_process(false)
	w.player.set_physics_process(false)
	check(w.world_seed == 42 and w.chunk_height == 96, "version 2 world loads persisted seed and height")
	for x in range(-2, 2):
		for z in range(-2, 2):
			w.generate_chunk(Vector2i(x, z))
	w._place_initial_player()
	var feet: Vector3 = w.player.global_position
	check(w.get_block_id(feet) == -1 and w.get_block_id(feet + Vector3.UP) == -1 and w.get_block_id(feet - Vector3.UP) != -1, "spawn has actual headroom over terrain")
	var cell := Vector3(2, 81, 2)
	w.set_block_id(cell, Blocks.SAND)
	check(w.get_block_id(cell) == Blocks.SAND, "editing above legacy ceiling works")
	w._save_chunk(Vector2i.ZERO)
	w.unload_chunk(Vector2i.ZERO)
	check(w._load_chunk(Vector2i.ZERO) and w.get_block_id(cell) == Blocks.SAND, "96-height chunk edit saves and reloads")
	check(w.mesh_library.get_item_mesh(Blocks.PINE_LOG) != null and w.mesh_library.get_item_mesh(Blocks.IRON_ORE) != null, "new blocks have held/drop meshes")
	check(w.player.pack._item_icon(Blocks.SNOW) != null and w.player.pack._item_name(Blocks.COPPER_ORE) != "?", "new blocks have inventory icons and names")
	w.player.craft_input[0] = {"id": Blocks.PINE_LOG, "count": 1}
	w.player._check_recipe()
	check(w.player.craft_result.id == 3 and w.player.craft_result.count == 4, "pine logs craft planks")
	w.set_block_id(Vector3(15, 82, 1), 8)
	w.set_block_id(Vector3(16, 82, 1), 8)
	check(not w._water_side_visible(16, 82, 1), "shared water boundary hides internal face")
	w.set_block_id(Vector3(16, 82, 1), -1)
	check(w._water_side_visible(16, 82, 1), "water boundary updates when neighboring block is removed")
	w.legacy_world = true
	w.chunk_height = 64
	w.z_stride = 16 * 64
	check(w._calculate_chunk_data(Vector2i.ZERO).size() == 16 * 64 * 16, "legacy generator retains original dimensions")
	# Remove only the generated fixture files.
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + "/" + file)
	DirAccess.remove_absolute(folder)
	print("RESULT: %d/%d passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
