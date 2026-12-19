extends SceneTree
const Items = preload("res://craft_items.gd")
const Mining = preload("res://mining.gd")
const Cracks = preload("res://mining_cracks.gd")
const WOOD := Items.FIRST_TOOL
const STONE := WOOD + 5
const IRON := WOOD + 10
const COPPER := WOOD + 15
var checks := 0
var failures := 0
var w
var p

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok:
		print("PASS: ",description)
	else:
		failures += 1
		push_error("FAIL: " + description)

func hit(pos: Vector3i, id: int) -> Dictionary:
	return {"hit":true,"block_pos":pos,"id":id}

func drops() -> Array:
	return w.get_children().filter(func(n): return n.get_script() == preload("res://item_drop.gd"))

func select(id: int, left := -1) -> void:
	p.hotbar[0] = {"id":id,"count":1}
	if left >= 0:
		p.hotbar[0].durability = left
	p.active_hotbar_slot = 0
	p._cancel_mining()
	p._update_inventory_ui()

func mine(pos: Vector3i, id: int, seconds: float) -> void:
	var steps := ceili(seconds * 60)
	for i in range(steps):
		p._mining_tick(1.0/60.0,hit(pos,id),true)

func run() -> void:
	check(not Mining.breakable(-1) and not Mining.breakable(8) and not Mining.breakable(19),"air, water, bedrock unbreakable")
	check(Mining.seconds(2,IRON) < Mining.seconds(2,STONE) and Mining.seconds(2,STONE) < Mining.seconds(2,WOOD),"tier speed increases")
	check(Mining.seconds(2,WOOD) < Mining.seconds(2,0),"pick faster than hand")
	check(Mining.seconds(5,WOOD+1) < Mining.seconds(5,WOOD),"axe speeds wood")
	check(Mining.seconds(1,WOOD+2) < Mining.seconds(1,WOOD),"shovel speeds dirt")
	check(Mining.seconds(6,WOOD+4) < Mining.seconds(6,0),"hoe speeds leaves")
	check(Mining.can_harvest(16,WOOD) and not Mining.can_harvest(17,WOOD),"wood harvests coal but not iron")
	check(Mining.can_harvest(17,STONE) and Mining.can_harvest(18,STONE) and Mining.can_harvest(17,COPPER),"stone and copper harvest metals")
	check(Mining.drop_id(2,0) == -1 and Mining.drop_id(2,WOOD+1) == -1,"hand and axe cannot harvest stone")
	check(Mining.drop_id(16,WOOD) == Items.COAL and Mining.drop_id(0,0) == 1,"resource drops")
	check(Items.max_durability(WOOD) < Items.max_durability(STONE) and Items.max_durability(COPPER) < Items.max_durability(IRON),"durability tiers")
	check(Cracks.textures().size() == Cracks.STAGES,"six cached fracture stages")
	w = load("res://world.tscn").instantiate()
	w.save_root = "user://mining_test_%d" % Time.get_ticks_usec()
	root.add_child(w)
	current_scene = w
	w.set_process(false)
	p = w.player
	p.set_process(false)
	p.set_physics_process(false)
	p.finish_loading()
	w.generate_chunk(Vector2i.ZERO)
	var a := Vector3i(2,80,2)
	var b := Vector3i(3,80,2)
	w.set_block_id(Vector3(a),2)
	w.set_block_id(Vector3(b),2)
	select(WOOD,4)
	mine(a,2,0.3)
	check(p.mining_progress > 0.0 and p.mining_progress < 1.0 and w.get_block_id(Vector3(a)) == 2,"no instant mining")
	check(p.mining_overlay.visible and p.pack.mining_meter.visible,"cracks and progress visible")
	p._mining_tick(0.016,hit(b,2),true)
	check(p.mining_progress < 0.05 and p.mining_target == b,"changing target resets progress")
	p._mining_tick(0.016,hit(b,2),false)
	check(p.mining_progress == 0.0 and not p.mining_overlay.visible and not p.pack.mining_meter.visible,"release clears overlay")
	mine(a,2,0.4)
	p.hotbar[1] = {"id":IRON,"count":1}
	p.active_hotbar_slot = 1
	p._mining_tick(0.016,hit(a,2),true)
	check(p.mining_progress < 0.05,"switching tool resets progress")
	select(WOOD,4)
	mine(a,2,Mining.seconds(2,WOOD)+0.02)
	check(w.get_block_id(Vector3(a)) == -1 and drops().size() == 1,"completed mining changes world and creates exactly one drop")
	check(p.hotbar[0].durability == 3,"successful mining costs one durability")
	check(is_equal_approx(p.pack.bar.get_child(0).get_meta("gauge_fill").size.x,32.0*3.0/Items.max_durability(WOOD)),"hotbar durability bar matches remaining uses")
	p._toggle_inventory()
	p.slot_click("hotbar",0,false,false)
	check(p.held_item.durability == 3 and p.hotbar[0].count == 0,"picking up tool preserves condition")
	p.slot_click("inventory",0,false,false)
	check(p.inventory[0].durability == 3,"placing tool preserves condition")
	p.slot_click("inventory",0,false,true)
	check(p.hotbar[0].durability == 3,"quick transfer preserves condition")
	p.inventory[1] = {"id":WOOD,"count":1,"durability":11}
	p.slot_click("inventory",1,false,false)
	p.slot_click("hotbar",0,false,false)
	check(p.hotbar[0].durability == 11 and p.held_item.durability == 3,"same type tools swap without repair")
	p._toggle_inventory()
	check(p.hotbar.any(func(c): return c.id == WOOD and Items.durability(c) == 3),"closing inventory preserves tool durability")
	select(WOOD,1)
	mine(b,2,Mining.seconds(2,WOOD)+0.02)
	check(p.hotbar[0].count == 0 and w.get_block_id(Vector3(b)) == -1,"last use breaks tool after successful harvest")
	w.set_block_id(Vector3(a),17)
	select(WOOD,5)
	var before := drops().size()
	check(p._break_mined_block(a,17,p.hotbar[0]),"under-tier tool can destroy ore")
	check(drops().size() == before,"under-tier ore produces no drop")
	w.set_block_id(Vector3(a),16)
	select(STONE,5)
	p._break_mined_block(a,16,p.hotbar[0])
	check(drops().back().block_id == Items.COAL,"coal pickup is item not ore")
	w.set_block_id(Vector3(a),Items.FURNACE)
	var f: Dictionary = w.get_furnace(a)
	f.input[0] = {"id":17,"count":1}
	before = drops().size()
	check(not p._break_mined_block(a,Items.FURNACE,p.hotbar[0]) and drops().size() == before and p.hotbar[0].durability == 4,"occupied furnace cannot be broken or consume tool")
	check(not p._break_mined_block(Vector3i(3000,80,3000),2,p.hotbar[0]) and drops().size() == before,"unloaded chunks cannot give phantom drops")
	w.set_block_id(Vector3(b),2)
	mine(b,2,0.3)
	p._toggle_inventory()
	check(p.mining_progress == 0.0 and not p.mining_overlay.visible,"inventory interrupts mining")
	p._toggle_inventory()
	mine(b,2,0.3)
	p.settings_menu.show_pause()
	check(p.mining_progress == 0.0 and not p.mining_overlay.visible,"pause interrupts mining")
	p.settings_menu.resume()
	print("RESULT: %d/%d passed" % [checks-failures,checks])
	quit(0 if failures == 0 else 1)
