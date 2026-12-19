extends SceneTree
## Run: godot --headless --path . --script res://tests/movement_test.gd
## A synthetic voxel fixture avoids touching the user's saved world.

class TestWorld extends Node3D:
	var blocks := {}
	var mesh_library := MeshLibrary.new()
	var platform_end := INF
	func _init():
		for id in range(1, 10):
			mesh_library.create_item(id)
			mesh_library.set_item_mesh(id, BoxMesh.new())
	func get_block_id(pos: Vector3) -> int:
		var cell := Vector3i(pos.floor())
		if blocks.has(cell):
			return blocks[cell]
		if cell.y == 10 and cell.x < platform_end:
			return 2
		if cell.y < 0:
			return 2
		return -1

const DT := 1.0 / 60.0
const ACTIONS := ["move_forward", "move_back", "move_left", "move_right", "sprint", "sneak", "jump"]
var world: TestWorld
var player
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + description)
	else:
		print("PASS: ", description)

func keys(pressed: Array = []) -> void:
	for action in ACTIONS:
		Input.action_release(action)
	for action in pressed:
		Input.action_press(action)

func reset(pos := Vector3(0.5, 11, 0.5)) -> void:
	player.vitals.reset()
	player.pack.hide_death()
	player.spawn_protected = false
	keys()
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player._set_pose(1.8)
	player.head.position.y = 1.62
	player.head.rotation = Vector3.ZERO
	player.camera.position = Vector3.ZERO
	player.rotation = Vector3.ZERO
	player.on_floor = is_equal_approx(pos.y, 11.0)
	player.is_swimming = false
	player.is_crawling = false
	player.sprint_blocked = false
	player.is_sprint_active = false
	player.last_w_press_time = -1000
	player.movement_sprinting = false
	player.mouse_released = false
	player.is_inventory_open = false
	player.jump_cooldown = 0.0
	player.distance_walked = 0.0
	player.last_step_distance = 0.0
	player.bob_strength = 0.0

func simulate(frames: int, delta := DT) -> void:
	for i in range(frames):
		player._physics_process(delta)

func speed() -> float:
	return Vector2(player.velocity.x, player.velocity.z).length()

func fill_water(top: int) -> void:
	for x in range(-10, 11):
		for z in range(-10, 11):
			for y in range(11, top + 1):
				world.blocks[Vector3i(x, y, z)] = 8

func jump_height(delta: float) -> float:
	reset()
	keys(["jump"])
	simulate(1, delta)
	keys()
	var peak: float = player.global_position.y
	for i in range(120):
		simulate(1, delta)
		peak = maxf(peak, player.global_position.y)
		if player.on_floor:
			break
	return peak - 11.0

func run() -> void:
	world = TestWorld.new()
	root.add_child(world)
	current_scene = world
	player = load("res://player.tscn").instantiate()
	player.settings.path = ""
	world.add_child(player)
	player.set_physics_process(false)
	player.set_process(false)
	player.is_loading = false
	await process_frame

	reset()
	keys(["move_forward"])
	simulate(120)
	check(absf(speed() - 4.3) < 0.02, "walking reaches 4.3 blocks/s")
	keys()
	var stop_pos: Vector3 = player.global_position
	simulate(60)
	check(stop_pos.distance_to(player.global_position) < 0.4 and speed() < 0.01, "ground braking")

	reset()
	keys(["move_forward", "sprint"])
	simulate(120)
	check(absf(speed() - 5.6) < 0.02 and player._is_sprinting(), "forward sprint")
	for action in ["move_back", "move_right"]:
		reset()
		keys([action, "sprint"])
		simulate(120)
		check(absf(speed() - 4.3) < 0.02 and not player._is_sprinting(), "sprint rejected: " + action)
	reset()
	keys(["move_forward", "move_right"])
	simulate(120)
	check(absf(speed() - 4.3) < 0.02, "diagonal speed is normalized")

	var height_60 := jump_height(DT)
	var height_30 := jump_height(1.0 / 30.0)
	check(absf(height_60 - 1.25) < 0.025, "jump height: %.3f" % height_60)
	check(absf(height_60 - height_30) < 0.025, "jump height insensitive to tick rate")
	reset()
	keys(["jump"])
	var jumps := 0
	var was_floor := true
	for i in range(150):
		simulate(1)
		if was_floor and not player.on_floor:
			jumps += 1
		was_floor = player.on_floor
	check(jumps >= 3, "held jump repeats (count %d)" % jumps)
	reset()
	keys(["move_forward", "sprint"])
	simulate(120)
	keys(["move_forward", "sprint", "jump"])
	simulate(1)
	check(speed() > 6.9 and not player.on_floor, "sprint jump boosts horizontal speed")

	reset()
	keys(["sneak"])
	simulate(120)
	check(absf(player.head.position.y + player.camera.position.y - 1.27) < 0.02 and is_equal_approx(player.current_height, 1.5), "crouch eye height and hitbox")
	keys()
	simulate(90)
	check(absf(player.head.position.y - 1.62) < 0.02 and is_equal_approx(player.current_height, 1.8), "standing eye height and hitbox")
	world.platform_end = 1
	reset()
	keys(["sneak", "move_right"])
	simulate(180)
	check(player.on_floor and player.position.x > 1.0 and player.position.x < 1.3, "crouch protects platform edge")
	reset()
	keys(["move_right"])
	simulate(90)
	check(player.position.y < 11, "normal movement falls from platform")
	world.platform_end = INF

	for x in range(-3, 4):
		for y in range(11, 13):
			world.blocks[Vector3i(x, y, -3)] = 2
	reset()
	keys(["move_forward", "sprint"])
	simulate(120)
	check(absf(player.position.z - (-1.7)) < 0.01 and speed() < 0.01, "wall collision")
	check(not player._is_sprinting() and absf(player.camera.fov - 75.0) < 0.1, "wall cancels sprint and FOV")
	world.blocks.clear()
	world.blocks[Vector3i(0, 13, 0)] = 2
	check(jump_height(DT) <= 0.201, "jump cannot penetrate ceiling")
	world.blocks.clear()
	world.blocks[Vector3i(0, 11, 1)] = 7
	reset()
	keys(["move_back"])
	simulate(45)
	check(player.position.z > 2.0, "torch remains traversable")

	world.blocks.clear()
	fill_water(11)
	reset()
	keys(["move_forward"])
	simulate(60)
	check(absf(speed() - 1.95) < 0.1, "shallow water slows walking")
	fill_water(15)
	reset(Vector3(0.5, 13.5, 0.5))
	keys(["move_forward", "sprint"])
	simulate(60)
	check(player.is_swimming and speed() > 3.7 and player.current_height < 0.7, "fast swim and low pose")
	keys(["move_forward"])
	simulate(30)
	check(player.is_swimming, "swim persists while moving forward")
	reset(Vector3(0.5, 13.5, 0.5))
	simulate(45)
	var passive_sink: float = player.position.y
	reset(Vector3(0.5, 13.5, 0.5))
	keys(["sneak"])
	simulate(45)
	check(player.position.y < passive_sink - 0.7, "sneak accelerates descent")
	reset(Vector3(0.5, 13.5, 0.5))
	keys(["jump"])
	simulate(45)
	check(player.position.y > 15.0, "jump raises player in water")
	reset(Vector3(0.5, 13.5, 0.5))
	player.head.rotation.x = -0.50
	keys(["move_forward", "sprint"])
	simulate(30)
	check(player.position.y < 13.0 and player.is_swimming, "swim direction follows pitch")

	# A low passage can be exited on dry terrain without inflating into its roof.
	world.blocks.clear()
	reset()
	player._set_pose(0.62)
	world.blocks[Vector3i(0, 12, 0)] = 2
	keys(["move_back"])
	simulate(120)
	check(player.position.z > 2.0 and not player.is_crawling and is_equal_approx(player.current_height, 1.8), "crawl exits and stands after clearing low ceiling")
	world.blocks.clear()
	reset(Vector3(0.5, 20, 0.5))
	player.velocity.y = -5.0
	player.is_inventory_open = true
	keys(["move_forward"])
	simulate(60)
	check(is_equal_approx(player.position.y, 11.0) and is_equal_approx(player.position.z, 0.5), "inventory disables input but not falling")
	reset()
	var w_press := InputEventKey.new()
	w_press.physical_keycode = KEY_W
	w_press.pressed = true
	var w_release := InputEventKey.new()
	w_release.physical_keycode = KEY_W
	w_release.pressed = false
	player._unhandled_input(w_press)
	player._unhandled_input(w_release)
	player._unhandled_input(w_press)
	keys(["move_forward"])
	simulate(60)
	check(player._is_sprinting() and speed() > 5.5, "double tap W starts sprint")
	reset()
	player.mouse_released = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var recapture := InputEventMouseButton.new()
	recapture.button_index = MOUSE_BUTTON_LEFT
	recapture.pressed = true
	player._unhandled_input(recapture)
	check(not player.mouse_released, "click restores controls after releasing mouse")

	world.blocks.clear()
	for x in range(-3, 1):
		for z in range(-3, 4):
			for y in range(11, 13):
				world.blocks[Vector3i(x, y, z)] = 8
	for x in range(1, 5):
		for z in range(-3, 4):
			for y in range(11, 13):
				world.blocks[Vector3i(x, y, z)] = 2
	reset(Vector3(0.5, 11, 0.5))
	keys(["move_right", "jump"])
	simulate(120)
	check(player.position.x > 1.5 and player.position.y >= 13.0, "swimming jump exits onto shore")
	world.blocks.clear()
	reset(Vector3(0.5, 40, 0.5))
	player.velocity.y = -78.4
	simulate(60)
	check(is_equal_approx(player.position.y, 11.0) and player.on_floor, "fast fall cannot tunnel through floor")
	keys()
	print("RESULT: %d/%d passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
