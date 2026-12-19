extends SceneTree
const Survival = preload("res://survival.gd")
const Items = preload("res://craft_items.gd")
const Furnace = preload("res://furnace.gd")
var checks := 0
var failures := 0
var w
var p

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok:
		print("PASS: ",message)
	else:
		failures += 1
		push_error("FAIL: "+message)

func reset(pos: Vector3) -> void:
	p.vitals.reset()
	p.spawn_protected = false
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.on_floor = false
	p.is_swimming = false
	p.is_crawling = false
	p.mouse_released = false
	p._set_pose(1.8)
	p.pack.hide_death()
	p.pack.show_pack(false,false)
	p.pack.refresh_vitals()

func advance(frames: int) -> void:
	for i in range(frames):
		p._physics_process(1.0/60.0)

func run() -> void:
	var v := Survival.new()
	check(v.health == 20 and v.hunger == 20,"full starting vitals")
	v.tick(10.0,0.0,false,false)
	check(v.hunger < 20 and v.health == 20,"idle hunger")
	v.reset()
	v.tick(1.0,10.0,false,false)
	var walking := v.hunger
	v.reset()
	v.tick(1.0,10.0,true,true)
	check(v.hunger < walking,"sprint and jump drain additional hunger")
	v.health = 10.0
	v.hunger = 19.0
	v.tick(3.0,0.0,false,false)
	check(v.health == 11 and v.hunger < 19,"regeneration costs hunger")
	v.health = 10
	v.hunger = 12
	v.tick(9.0,0.0,false,false)
	check(v.health == 10,"no healing at low hunger")
	v.hunger = 0
	v.tick(3.9,0.0,false,false)
	check(v.health == 10,"starvation delay")
	v.tick(0.1,0.0,false,false)
	check(v.health == 9,"starvation damages after interval")
	check(v.eat(5.0) and v.hunger == 5 and v.starvation_clock == 0,"food restores hunger and resets starvation")
	v.hunger = 19
	check(v.eat(5.0) and v.hunger == 20 and not v.eat(5.0),"food clamps at maximum")
	v.reset()
	check(v.fall_step(14,11,false,true,false) == 0,"three block safe fall")
	check(v.fall_step(16,11,false,true,false) == 4,"five block fall damage")
	v.fall_step(40,25,false,false,false)
	check(v.fall_step(25,11,false,true,true) == 0,"water cancels fall damage")
	check(v.fall_step(11,11,true,true,false) == 0,"no residual fall damage")
	v.damage(100.0)
	check(v.dead and v.health == 0 and not v.eat(5.0),"death clamps health and prevents eating")
	v.reset()
	check(not v.dead and v.health == 20,"reset restores vitals")

	w = load("res://world.tscn").instantiate()
	w.save_root = "user://survival_test_%d" % Time.get_ticks_usec()
	root.add_child(w)
	current_scene = w
	w.set_process(false)
	p = w.player
	p.set_process(false)
	p.set_physics_process(false)
	p.finish_loading()
	w.generate_chunk(Vector2i.ZERO)
	# Flat platform high above generated terrain.
	var cells: Array = w.loaded_chunks[Vector2i.ZERO]
	for x in range(1,9):
		for z in range(1,9):
			for y in range(70,96):
				cells[x+y*16+z*16*w.chunk_height] = 2 if y == 70 else -1
	w.build_chunk_mesh(Vector2i.ZERO)
	reset(Vector3(4.5,75,4.5))
	advance(60)
	check(p.on_floor and is_equal_approx(p.global_position.y,71) and p.vitals.health == 18,"actual four-block fall damages once")
	advance(30)
	check(p.vitals.health == 18,"standing does not repeat damage")
	w.set_block_id(Vector3(4,71,4),8)
	reset(Vector3(4.5,85,4.5))
	advance(100)
	check(p.vitals.health == 20,"actual high fall into water is safe")
	w.set_block_id(Vector3(4,71,4),-1)
	reset(Vector3(4.5,71,4.5))
	p.vitals.hunger = 3.5
	Input.action_press("move_forward")
	Input.action_press("sprint")
	advance(15)
	check(not p.movement_sprinting,"low hunger prevents sprint")
	Input.action_release("move_forward")
	Input.action_release("sprint")
	reset(Vector3(4.5,71,4.5))
	p.hotbar[0] = {"id":Items.FRUIT,"count":2}
	p.active_hotbar_slot = 0
	p.vitals.hunger = 10.0
	p._update_inventory_ui()
	for i in range(20):
		p._eating_tick(1.0/60.0,true)
	check(p.hotbar[0].count == 2 and p.vitals.hunger == 10,"partial eating does not consume food")
	p._eating_tick(0.016,false)
	check(p.eat_progress == 0.0 and not p.pack.eating_meter.visible,"release cancels eating")
	for i in range(52):
		p._eating_tick(1.0/60.0,true)
	check(p.hotbar[0].count == 1 and p.vitals.hunger == 12.5,"completed eating consumes one food")
	p.vitals.hunger = 20.0
	check(not p._can_eat(),"cannot consume food while full")
	var oven := Furnace.create()
	oven.input[0] = {"id":Items.FRUIT,"count":1}
	oven.fuel[0] = {"id":Items.COAL,"count":1}
	Furnace.tick(oven,4.0)
	check(oven.output[0].id == Items.ROASTED_FRUIT and Items.food_value(Items.ROASTED_FRUIT) > Items.food_value(Items.FRUIT),"roasting fruit improves food")
	check(not Items.is_block(Items.FRUIT) and w.mesh_library.get_item_mesh(Items.FRUIT) != null,"food is non-placeable and has held/drop model")
	for i in range(3):
		var pos := Vector3i(2+i,74,2)
		w.set_block_id(Vector3(pos),6)
		p._break_mined_block(pos,6,p.hotbar[0])
	var fruit_drops: int = w.get_children().filter(func(n): return n.get_script() == preload("res://item_drop.gd") and n.block_id == Items.FRUIT).size()
	check(fruit_drops == 1,"every third leaf harvest drops fruit")
	var leaf_drops: int = w.get_children().filter(func(n): return n.get_script() == preload("res://item_drop.gd") and n.block_id == 6).size()
	check(leaf_drops == 2,"fruit replaces leaf drop to prevent infinite food from re-placement")
	p._toggle_inventory()
	p.held_item = {"id":Items.FRUIT,"count":1}
	p._hurt(100,"Тест")
	check(p.vitals.dead and not p.is_inventory_open and p.pack.death_overlay.visible,"death closes inventory and shows screen")
	check(p.held_item.count == 1 and p.hotbar[0].count == 1 and not p.add_to_inventory(Items.FRUIT),"death preserves items and blocks pickup")
	p.respawn()
	check(p.respawning and p.is_loading and not p.vitals.dead,"respawn waits for world loading")
	# Simulate completion of spawn chunk streamer with a loaded safe spawn column.
	w.spawn_origin = Vector2i(4,4)
	w._place_initial_player()
	p.finish_loading()
	check(not p.respawning and not p.is_loading and not p.pack.death_overlay.visible and p.vitals.health == 20 and p.vitals.hunger == 20,"respawn restores health, hunger, controls and HUD")
	check(p.held_item.count == 1 and p.hotbar[0].count == 1,"respawn retains inventory")
	check(p.pack.health_bar.value == 20 and p.pack.hunger_bar.value == 20,"HUD refreshes values")
	print("RESULT: %d/%d passed" % [checks-failures,checks])
	quit(0 if failures == 0 else 1)
