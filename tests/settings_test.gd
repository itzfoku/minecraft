extends SceneTree
## Run: godot --headless --path . --script res://tests/settings_test.gd
const Settings = preload("res://game_settings.gd")
class Fixture extends Node3D:
	var mesh_library := MeshLibrary.new()
	var graphics := []
	func _init():
		for id in range(1, 10):
			mesh_library.create_item(id)
			mesh_library.set_item_mesh(id, BoxMesh.new())
	func get_block_id(_pos: Vector3) -> int:
		return -1
	func apply_graphics(distance: int, shadows: bool, brightness: float) -> void:
		graphics = [distance, shadows, brightness]

var checks := 0
var failures := 0
func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)

func key_event(code: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event

func run() -> void:
	var prefs = Settings.new()
	prefs.path = "user://settings_test_%d.cfg" % Time.get_ticks_usec()
	prefs.load_settings()
	check(prefs.values.fov == 75 and prefs.keys.move_forward == KEY_W, "default settings")
	prefs.set_option("fov", 200)
	check(prefs.values.fov == 110, "FOV is clamped")
	prefs.set_option("fov", 95)
	prefs.set_option("sensitivity", 175)
	prefs.set_option("msaa", 3)
	check(prefs.values.msaa == 0, "unsupported AA value falls back")
	check(prefs.bind_action("move_forward", KEY_I), "rebind forward")
	check(key_event(KEY_I).is_action_pressed("move_forward") and not key_event(KEY_W).is_action_pressed("move_forward"), "InputMap uses new key")
	check(prefs.bind_action("jump", KEY_I) and prefs.keys.move_forward == KEY_SPACE, "conflicting keys swap")
	check(not prefs.bind_action("jump", KEY_ESCAPE), "Escape is reserved")
	check(not prefs.bind_action("move_left", -MOUSE_BUTTON_WHEEL_UP), "wheel cannot hold movement")
	check(prefs.bind_action("break_block", KEY_F), "mouse action can be assigned a key")
	check(prefs.save_settings() == OK, "writes preferences")
	var copy = Settings.new()
	copy.path = prefs.path
	copy.load_settings()
	check(copy.values.fov == 95 and copy.values.sensitivity == 175 and copy.keys.jump == KEY_I and copy.keys.break_block == KEY_F, "settings persist after reload")
	DirAccess.remove_absolute(prefs.path)
	copy.reset_bindings()
	check(copy.keys.move_forward == KEY_W and key_event(KEY_W).is_action_pressed("move_forward"), "reset keys")

	var world := Fixture.new()
	root.add_child(world)
	current_scene = world
	var p = load("res://player.tscn").instantiate()
	p.settings.path = ""
	world.add_child(p)
	p.set_process(false)
	p.set_physics_process(false)
	p.is_loading = false
	await process_frame
	p.settings_menu.show_options()
	check(paused and p.settings_menu.open, "settings pause the world")
	p.settings_menu._change("fov", 95)
	p.settings_menu._change("sensitivity", 175)
	check(is_equal_approx(p.camera.fov, 95) and is_equal_approx(p.mouse_sensitivity, 0.00525), "FOV and sensitivity apply live")
	p.settings_menu._change("crosshair", false)
	p.settings_menu._change("show_hotbar", false)
	check(not p.pack.aim.visible and not p.pack.bar.visible, "HUD visibility controls")
	p.settings_menu._change("render_distance", 5)
	p.settings_menu._change("shadows", false)
	p.settings_menu._change("brightness", 125)
	check(world.graphics == [5, false, 1.25], "graphics preferences reach world")
	p.settings_menu._change("master_volume", 0)
	check(AudioServer.is_bus_mute(0), "master mute")
	p.settings_menu._change("effects_volume", 50)
	check(absf(p.sfx_blocks.volume_db - linear_to_db(0.5)) < 0.01, "effects volume")
	p.settings_menu._change("max_fps", 144)
	check(Engine.max_fps == 144, "FPS cap")
	p.settings_menu._select(2)
	p.settings_menu._capture("hotbar_3")
	p.settings_menu._input(key_event(KEY_H))
	check(p.settings.keys.hotbar_3 == KEY_H and p.settings_menu.binding.is_empty(), "capture updates hotbar key")
	p.settings_menu._capture("jump")
	p.settings_menu._input(key_event(KEY_ESCAPE))
	check(p.settings.keys.jump == KEY_SPACE and p.settings_menu.binding.is_empty(), "Escape cancels capture")
	p.settings_menu.resume()
	check(not paused and not p.settings_menu.open, "resume restores game processing")
	p._unhandled_input(key_event(KEY_H))
	check(p.active_hotbar_slot == 2, "remapped hotbar key selects slot")
	p.settings.bind_action("inventory", KEY_K)
	p._input(key_event(KEY_K))
	check(p.is_inventory_open, "remapped inventory opens")
	p._input(key_event(KEY_ESCAPE))
	check(not p.is_inventory_open, "Escape closes inventory")
	p.settings.reset_options()
	p.settings.reset_bindings()
	p.apply_settings()
	check(p.pack.bar.visible and p.pack.aim.visible and not AudioServer.is_bus_mute(0), "reset restores HUD and sound")
	print("RESULT: %d/%d passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
