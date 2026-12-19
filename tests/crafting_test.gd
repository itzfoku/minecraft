extends SceneTree

const Crafting = preload("res://crafting.gd")
const Items = preload("res://craft_items.gd")
const Furnace = preload("res://furnace.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)

func grid(width: int) -> Array:
	var cells := []
	for i in range(width * width):
		cells.append({"id":0, "count":0})
	return cells

func run() -> void:
	var recipes := Crafting.recipes()
	check(recipes.size() == 27, "27 distinct recipes")
	for recipe in recipes:
		var pattern: Array = recipe.pattern
		var cells := grid(3)
		var x_off: int = 3 - pattern[0].size()
		var y_off: int = 3 - pattern.size()
		for y in range(pattern.size()):
			for x in range(pattern[y].size()):
				var id: int = pattern[y][pattern[y].size()-x-1]
				if id != 0:
					cells[(y+y_off)*3+x+x_off] = {"id":14 if id == -2 else (Items.CHARCOAL if id == -3 else id),"count":2}
		var match_result := Crafting.match_recipe(cells, 3)
		check(match_result.id == recipe.id and match_result.count == recipe.count, "translated/mirrored recipe %d" % recipe.id)
	var cells := grid(2)
	cells[0] = {"id":5,"count":1}
	cells[1] = {"id":1,"count":1}
	check(Crafting.match_recipe(cells, 2).count == 0, "extra item rejected")
	var w = load("res://world.tscn").instantiate()
	w.save_root = "user://craft_test_%d" % Time.get_ticks_usec()
	root.add_child(w)
	current_scene = w
	w.set_process(false)
	var p = w.player
	p.set_process(false)
	p.set_physics_process(false)
	p.finish_loading()
	p._toggle_inventory()
	p.craft_input[0] = {"id":5,"count":3}
	p._take_result()
	check(p.held_item.count == 4 and p.craft_input[0].count == 2, "normal craft consumes exactly one batch")
	p.held_item = {"id":3,"count":63}
	p._take_result()
	check(p.craft_input[0].count == 2 and p.held_item.count == 63, "cursor overflow rejected")
	p.held_item = p._empty()
	p._take_result(true)
	check(p.craft_input[0].count == 0 and p.hotbar[3].id == 3 and p.hotbar[3].count == 8, "shift crafts all batches")
	check(not p.fill_recipe(0), "missing ingredients rejected")
	p.hotbar[4] = {"id":14,"count":2}
	check(p.fill_recipe(0) and p.craft_input[0].id == 14 and p.hotbar[4].count == 1, "recipe guide auto-fill")
	p._take_result(true)
	p.pack._toggle_recipe_guide()
	check(p.pack.recipe_choice.item_count == 6 and p.pack.recipe_overlay.visible, "2x2 recipe guide filters recipes")
	p._toggle_inventory()
	p._toggle_inventory(true)
	p.pack._toggle_recipe_guide()
	check(p.pack.recipe_choice.item_count == 27, "bench guide displays all recipes")
	p.workbench_grid[0] = {"id":3,"count":2}
	p.workbench_grid[1] = {"id":3,"count":2}
	p.workbench_grid[2] = {"id":3,"count":2}
	p.workbench_grid[4] = {"id":Items.STICK,"count":2}
	p.workbench_grid[7] = {"id":Items.STICK,"count":2}
	p._take_result()
	check(p.held_item.id == Items.FIRST_TOOL and p.held_item.count == 1, "wooden tool crafted")
	p._take_result()
	check(p.workbench_grid[0].count == 1 and p.held_item.count == 1, "tools cannot stack")
	p.held_item = p._empty()
	for group in [p.inventory,p.hotbar]:
		for cell in group:
			cell.id = 1
			cell.count = 64
	p._take_result(true)
	check(p.workbench_grid[0].count == 1, "full inventory does not consume ingredients")
	var models := true
	for id in range(Items.STICK, Items.LAST_ID + 1):
		models = models and w.mesh_library.get_item_mesh(id) != null and p.pack._item_icon(id) != null
	check(models, "all new items have icons and meshes")
	w.generate_chunk(Vector2i.ZERO)
	var pos := Vector3i(2,80,2)
	w.set_block_id(Vector3(pos), Items.FURNACE)
	check(w.get_block_id(Vector3(pos)) == Items.FURNACE, "furnace placed")
	w.set_block_id(Vector3(pos), Items.STICK)
	check(w.get_block_id(Vector3(pos)) == Items.FURNACE, "item-only IDs cannot enter world")
	var f: Dictionary = w.get_furnace(pos)
	f.input[0] = {"id":17,"count":2}
	f.fuel[0] = {"id":Items.COAL,"count":1}
	Furnace.tick(f, 4.0)
	check(f.output[0].id == Items.IRON and f.output[0].count == 1 and f.input[0].count == 1 and f.fuel[0].count == 0, "iron smelts and consumes fuel")
	Furnace.tick(f, 4.0)
	check(f.output[0].count == 2 and f.input[0].count == 0, "remaining burn smelts second ore")
	check(not w.empty_furnace(pos), "nonempty furnace protected from breaking")
	w.save_furnaces()
	w.furnaces.clear()
	w._load_furnaces()
	check(w.get_furnace(pos).output[0].count == 2, "furnace storage persists")
	f.output[0] = {"id":4,"count":64}
	f.input[0] = {"id":17,"count":1}
	Furnace.tick(f, 4.0)
	check(f.input[0].count == 1, "blocked furnace output does not consume input")
	print("RESULT: %d/%d passed" % [checks-failures, checks])
	quit(0 if failures == 0 else 1)
