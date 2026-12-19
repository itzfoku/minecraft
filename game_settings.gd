extends RefCounted
## User preferences are separate from saved worlds.

const DEFAULTS := {
	"fov": 75, "sensitivity": 100, "invert_y": false, "view_bob": true,
	"dynamic_fov": true, "double_tap_sprint": true, "crosshair": true,
	"show_hotbar": true, "show_fps": false, "render_distance": 3,
	"brightness": 100, "shadows": true, "msaa": 0, "max_fps": 0,
	"vsync": true, "fullscreen": false, "master_volume": 100, "effects_volume": 100
}
const RANGES := {
	"fov": Vector2i(45, 110), "sensitivity": Vector2i(10, 250),
	"render_distance": Vector2i(2, 5), "brightness": Vector2i(60, 150),
	"master_volume": Vector2i(0, 100), "effects_volume": Vector2i(0, 100)
}
# Positive values represent physical keyboard keys; negative values are mouse buttons.
const DEFAULT_KEYS := {
	"move_forward": KEY_W, "move_back": KEY_S, "move_left": KEY_A, "move_right": KEY_D,
	"jump": KEY_SPACE, "sneak": KEY_SHIFT, "sprint": KEY_CTRL, "inventory": KEY_E,
	"inventory_alt": KEY_TAB, "break_block": -MOUSE_BUTTON_LEFT, "place_block": -MOUSE_BUTTON_RIGHT,
	"hotbar_previous": -MOUSE_BUTTON_WHEEL_UP, "hotbar_next": -MOUSE_BUTTON_WHEEL_DOWN,
	"hotbar_1": KEY_1, "hotbar_2": KEY_2, "hotbar_3": KEY_3, "hotbar_4": KEY_4,
	"hotbar_5": KEY_5, "hotbar_6": KEY_6, "hotbar_7": KEY_7, "hotbar_8": KEY_8, "hotbar_9": KEY_9
}
const HELD_ACTIONS := ["move_forward", "move_back", "move_left", "move_right", "jump", "sneak", "sprint"]
var values := DEFAULTS.duplicate()
var keys := DEFAULT_KEYS.duplicate()
var path := "user://settings.cfg"

func load_settings() -> void:
	values = DEFAULTS.duplicate()
	keys = DEFAULT_KEYS.duplicate()
	var config := ConfigFile.new()
	if not path.is_empty() and config.load(path) == OK:
		for key in DEFAULTS:
			values[key] = sanitize(key, config.get_value("options", key, DEFAULTS[key]))
		var loaded := {}
		var used := {}
		for action in DEFAULT_KEYS:
			var code = config.get_value("controls", action, DEFAULT_KEYS[action])
			if typeof(code) != TYPE_INT or not valid_binding(action, code) or used.has(code):
				loaded.clear()
				break
			loaded[action] = code
			used[code] = true
		if loaded.size() == DEFAULT_KEYS.size():
			keys = loaded
	apply_bindings()

func sanitize(key: String, value: Variant) -> Variant:
	if not DEFAULTS.has(key):
		return null
	if typeof(DEFAULTS[key]) == TYPE_BOOL:
		return value if typeof(value) == TYPE_BOOL else DEFAULTS[key]
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
		return DEFAULTS[key]
	if not is_finite(float(value)):
		return DEFAULTS[key]
	var number := int(value)
	if RANGES.has(key):
		return clampi(number, RANGES[key].x, RANGES[key].y)
	if key == "msaa":
		return number if number in [0, 2, 4] else DEFAULTS[key]
	if key == "max_fps":
		return number if number in [0, 30, 60, 90, 120, 144, 165, 240] else DEFAULTS[key]
	return number

func set_option(key: String, value: Variant) -> void:
	if DEFAULTS.has(key):
		values[key] = sanitize(key, value)

func save_settings() -> Error:
	if path.is_empty():
		return OK
	var config := ConfigFile.new()
	for key in values:
		config.set_value("options", key, values[key])
	for action in keys:
		config.set_value("controls", action, keys[action])
	return config.save(path)

func reset_options() -> void:
	values = DEFAULTS.duplicate()

func reset_bindings() -> void:
	keys = DEFAULT_KEYS.duplicate()
	apply_bindings()

func code_from_event(event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and not event.echo:
		return event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if event is InputEventMouseButton and event.pressed:
		return -int(event.button_index)
	return 0

func valid_binding(action: String, code: int) -> bool:
	if code == 0 or code == KEY_ESCAPE or code < -MOUSE_BUTTON_XBUTTON2:
		return false
	if action in HELD_ACTIONS and code in [-MOUSE_BUTTON_WHEEL_UP, -MOUSE_BUTTON_WHEEL_DOWN, -MOUSE_BUTTON_WHEEL_LEFT, -MOUSE_BUTTON_WHEEL_RIGHT]:
		return false
	if code > 0 and OS.get_keycode_string(code).is_empty():
		return false
	return true

func bind_action(action: String, code: int) -> bool:
	if not keys.has(action) or not valid_binding(action, code):
		return false
	var old: int = keys[action]
	for other in keys:
		if other != action and keys[other] == code:
			if not valid_binding(other, old):
				return false
			keys[other] = old
			break
	keys[action] = code
	apply_bindings()
	return true

func apply_bindings() -> void:
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		Input.action_release(action)
		InputMap.action_erase_events(action)
		var code: int = keys[action]
		var event: InputEvent
		if code > 0:
			var key := InputEventKey.new()
			key.physical_keycode = code
			event = key
		else:
			var mouse := InputEventMouseButton.new()
			mouse.button_index = -code
			event = mouse
		InputMap.action_add_event(action, event)

func binding_text(action: String) -> String:
	var code: int = keys.get(action, 0)
	if code > 0:
		return OS.get_keycode_string(code)
	match -code:
		MOUSE_BUTTON_LEFT: return "ЛКМ"
		MOUSE_BUTTON_RIGHT: return "ПКМ"
		MOUSE_BUTTON_MIDDLE: return "СКМ"
		MOUSE_BUTTON_WHEEL_UP: return "Колесо ↑"
		MOUSE_BUTTON_WHEEL_DOWN: return "Колесо ↓"
		MOUSE_BUTTON_WHEEL_LEFT: return "Колесо ←"
		MOUSE_BUTTON_WHEEL_RIGHT: return "Колесо →"
		MOUSE_BUTTON_XBUTTON1: return "Мышь 4"
		MOUSE_BUTTON_XBUTTON2: return "Мышь 5"
	return "—"
