extends CanvasLayer
## Original explorer-themed pause and settings interface.
const PANEL_SIZE := Vector2(830, 548)
const BG := Color("202820")
const SIDE := Color("30392e")
const CARD := Color("343f34")
const LINE := Color("4c5949")
const TEXT := Color("e9e6d6")
const MUTED := Color("a9b2a0")
const GOLD := Color("e4c784")
const CATEGORIES := ["Камера", "Мышь и ввод", "Клавиши", "Графика", "Звук"]
const ACTION_LABELS := {
	"move_forward": "Вперёд", "move_back": "Назад", "move_left": "Влево", "move_right": "Вправо",
	"jump": "Прыжок / всплытие", "sneak": "Приседание / погружение", "sprint": "Спринт",
	"inventory": "Инвентарь", "inventory_alt": "Инвентарь (доп.)",
	"break_block": "Ломать блок", "place_block": "Поставить / использовать",
	"hotbar_previous": "Предыдущий слот", "hotbar_next": "Следующий слот"
}
var player
var settings
var overlay: Control
var shell: Panel
var nav: VBoxContainer
var scroll: ScrollContainer
var content: VBoxContainer
var headline: Label
var subtitle: Label
var status: Label
var fps_label: Label
var resume_button: Button
var footer: HBoxContainer
var tabs := []
var key_buttons := {}
var selected := 0
var binding := ""
var open := false
var on_settings := false
var fps_timer := 0.0
var save_timer := -1.0

func _style(color: Color, border: Color = LINE, radius := 7) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

func _label(parent: Node, value: String, size := 16, color := TEXT) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", size)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _button(parent: Node, text: String, callback: Callable, width := 0.0, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 40)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", Color("263021") if primary else TEXT)
	b.add_theme_color_override("font_hover_color", Color("263021") if primary else TEXT)
	b.add_theme_color_override("font_pressed_color", Color("222a20") if primary else GOLD)
	b.add_theme_stylebox_override("normal", _style(GOLD if primary else SIDE))
	b.add_theme_stylebox_override("hover", _style(Color("f2d99b") if primary else Color("414e3d"), GOLD))
	b.add_theme_stylebox_override("pressed", _style(Color("c3a96c") if primary else BG, GOLD))
	b.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, GOLD))
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func setup(owner_player, model) -> void:
	player = owner_player
	settings = model
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	overlay = Control.new()
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color("11180fd9")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shell = Panel.new()
	shell.size = PANEL_SIZE
	var panel_style := _style(BG, Color("697761"), 14)
	panel_style.shadow_color = Color("00000090")
	panel_style.shadow_size = 14
	panel_style.shadow_offset = Vector2(0, 8)
	shell.add_theme_stylebox_override("panel", panel_style)
	overlay.add_child(shell)
	var inner := VBoxContainer.new()
	inner.position = Vector2(24, 20)
	inner.size = PANEL_SIZE - Vector2(48, 40)
	inner.add_theme_constant_override("separation", 12)
	shell.add_child(inner)
	var head_row := HBoxContainer.new()
	inner.add_child(head_row)
	var labels := VBoxContainer.new()
	labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	labels.add_theme_constant_override("separation", 2)
	head_row.add_child(labels)
	headline = _label(labels, "Пауза", 28)
	subtitle = _label(labels, "Игра приостановлена", 13, MUTED)
	resume_button = _button(head_row, "Продолжить", resume, 150, true)
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 16)
	inner.add_child(split)
	nav = VBoxContainer.new()
	nav.custom_minimum_size.x = 166
	nav.add_theme_constant_override("separation", 8)
	split.add_child(nav)
	scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_theme_stylebox_override("panel", _style(Color("252f25"), LINE, 9))
	split.add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	scroll.add_child(content)
	status = _label(inner, "", 13, MUTED)
	status.custom_minimum_size.y = 20
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	footer = HBoxContainer.new()
	inner.add_child(footer)
	_button(footer, "Назад", _back, 112)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(space)
	_button(footer, "Сбросить раздел", _reset_section, 170)
	_button(footer, "Готово", resume, 120, true)
	fps_label = _label(self, "", 14)
	fps_label.position = Vector2(14, 12)
	fps_label.add_theme_color_override("font_outline_color", Color.BLACK)
	fps_label.add_theme_constant_override("outline_size", 4)
	overlay.hide()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_build_page()

func _layout() -> void:
	var extent := get_viewport().get_visible_rect().size
	var ratio := clampf(minf((extent.x - 20) / PANEL_SIZE.x, (extent.y - 20) / PANEL_SIZE.y), 0.1, 1.0)
	shell.scale = Vector2.ONE * ratio
	shell.position = ((extent - PANEL_SIZE * ratio) * 0.5).round()

func show_pause() -> void:
	if open:
		return
	open = true
	on_settings = false
	binding = ""
	headline.text = "Пауза"
	subtitle.text = "Игра приостановлена"
	overlay.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player._cancel_eating()
	player._cancel_mining()
	player.mouse_released = true
	player.is_sprint_active = false
	player.last_w_press_time = -1000
	get_tree().paused = true
	_build_page()

func show_options() -> void:
	if not open:
		show_pause()
	on_settings = true
	headline.text = "Настройки"
	subtitle.text = "Параметры сохраняются автоматически"
	_build_page()

func resume() -> void:
	if not open:
		return
	if settings.save_settings() != OK:
		push_warning("Unable to save settings on resume.")
	binding = ""
	save_timer = -1.0
	open = false
	overlay.hide()
	get_tree().paused = false
	player.mouse_released = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _back() -> void:
	if on_settings:
		on_settings = false
		binding = ""
		headline.text = "Пауза"
		subtitle.text = "Игра приостановлена"
		_build_page()
	else:
		resume()

func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

func _select(index: int) -> void:
	selected = index
	binding = ""
	_build_page()

func _build_page() -> void:
	_clear(nav)
	_clear(content)
	key_buttons.clear()
	tabs.clear()
	scroll.scroll_vertical = 0
	status.text = ""
	nav.visible = on_settings
	footer.visible = on_settings
	resume_button.visible = not on_settings
	if not on_settings:
		_label(content, "Мир", 22)
		_button(content, "Настройки игры", show_options, 220, true)
		return
	for i in range(CATEGORIES.size()):
		var b := _button(nav, CATEGORIES[i], _select.bind(i), 150, i == selected)
		tabs.append(b)
	_label(content, CATEGORIES[selected], 22)
	match selected:
		0:
			_slider("fov", "Поле зрения (FOV)", "Угол обзора камеры", 45, 110, "°")
			_toggle("dynamic_fov", "Динамический FOV", "Расширять обзор во время спринта")
			_toggle("view_bob", "Покачивание камеры", "Анимация движения при ходьбе")
			_toggle("crosshair", "Прицел", "Показывать точку в центре экрана")
			_toggle("show_hotbar", "Панель предметов", "Отображать хотбар во время игры")
		1:
			_slider("sensitivity", "Чувствительность мыши", "Скорость поворота камеры", 10, 250, "%")
			_toggle("invert_y", "Инверсия мыши", "Обратное вертикальное движение")
			_toggle("double_tap_sprint", "Двойное нажатие вперёд", "Дополнительный способ начать спринт")
		2:
			_label(content, "Нажми на кнопку, чтобы изменить назначение.", 13, MUTED)
			for action in settings.keys:
				var label: String = ACTION_LABELS.get(action, "Слот " + action.get_slice("_", 1))
				_key_row(action, label)
			_button(content, "Сбросить клавиши", _reset_keys, 150)
		3:
			_choice("render_distance", "Дальность прорисовки", "Радиус загрузки чанков", [2, 3, 4, 5], ["2 чанка", "3 чанка", "4 чанка", "5 чанков"])
			_slider("brightness", "Яркость", "Общая яркость мира", 60, 150, "%")
			_toggle("shadows", "Тени", "Динамические тени от солнца")
			_choice("msaa", "Сглаживание", "Уменьшает ступенчатые края", [0, 2, 4], ["Выкл.", "2×", "4×"])
			_choice("max_fps", "Лимит FPS", "Максимальная частота кадров", [30, 60, 90, 120, 144, 165, 240, 0], ["30", "60", "90", "120", "144", "165", "240", "Без лимита"])
			_toggle("vsync", "Вертикальная синхронизация", "Синхронизировать кадры с монитором")
			_toggle("fullscreen", "Полноэкранный режим", "Развернуть окно игры")
			_toggle("show_fps", "Счётчик FPS", "Показывать частоту кадров")
		4:
			_slider("master_volume", "Общая громкость", "Громкость всех звуков", 0, 100, "%")
			_slider("effects_volume", "Звуковые эффекты", "Шаги и взаимодействие с блоками", 0, 100, "%")

func _row(title: String, description: String) -> HBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(CARD))
	content.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	var labels := VBoxContainer.new()
	labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	labels.add_theme_constant_override("separation", 2)
	row.add_child(labels)
	_label(labels, title, 15)
	if not description.is_empty():
		var detail := _label(labels, description, 12, MUTED)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return row

func _slider(key: String, title: String, description: String, lo: int, hi: int, unit: String) -> void:
	var row := _row(title, description)
	var slider := HSlider.new()
	slider.custom_minimum_size.x = 155
	slider.min_value = lo
	slider.max_value = hi
	slider.step = 1
	slider.value = settings.values[key]
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var number := _label(row, str(settings.values[key]) + unit, 15, GOLD)
	number.custom_minimum_size.x = 55
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(v: float):
		number.text = str(int(v)) + unit
		_change(key, int(v), false)
		save_timer = 0.35)
	slider.drag_ended.connect(func(_changed: bool): _save())
	slider.gui_input.connect(func(event: InputEvent):
		if event is InputEventKey and not event.pressed: _save())

func _toggle(key: String, title: String, description: String) -> void:
	var row := _row(title, description)
	var toggle := CheckButton.new()
	toggle.button_pressed = settings.values[key]
	toggle.text = "Вкл." if toggle.button_pressed else "Выкл."
	toggle.custom_minimum_size.x = 112
	toggle.toggled.connect(func(enabled: bool):
		toggle.text = "Вкл." if enabled else "Выкл."
		_change(key, enabled))
	row.add_child(toggle)

func _choice(key: String, title: String, description: String, values: Array, names: Array) -> void:
	var row := _row(title, description)
	var option := OptionButton.new()
	option.custom_minimum_size.x = 154
	option.add_theme_stylebox_override("normal", _style(SIDE))
	for name in names:
		option.add_item(name)
	option.select(values.find(settings.values[key]))
	option.item_selected.connect(func(index: int): _change(key, values[index]))
	row.add_child(option)

func _key_row(action: String, title: String) -> void:
	var row := _row(title, "")
	var b := _button(row, settings.binding_text(action), _capture.bind(action), 154)
	key_buttons[action] = b

func _capture(action: String) -> void:
	binding = action
	_refresh_keys()
	status.text = "Нажми клавишу или кнопку мыши. Esc — отмена."

func _refresh_keys() -> void:
	for action in key_buttons:
		key_buttons[action].text = "Нажми клавишу…" if binding == action else settings.binding_text(action)

func _input(event: InputEvent) -> void:
	if not open:
		return
	var escape: bool = event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE)
	if not binding.is_empty():
		if escape:
			binding = ""
			_refresh_keys()
			status.text = "Назначение отменено."
			get_viewport().set_input_as_handled()
			return
		var code: int = settings.code_from_event(event)
		if code != 0:
			if settings.bind_action(binding, code):
				binding = ""
				_refresh_keys()
				player.apply_settings()
				_save()
			else:
				status.text = "Эта кнопка не подходит. Выбери другую."
			get_viewport().set_input_as_handled()
			return
	if escape:
		_back()
		get_viewport().set_input_as_handled()

func _change(key: String, value: Variant, persist := true) -> void:
	settings.set_option(key, value)
	player.apply_settings()
	if persist:
		_save()

func _save() -> void:
	save_timer = -1.0
	status.text = "Сохранено" if settings.save_settings() == OK else "Не удалось сохранить настройки"

func _reset_keys() -> void:
	settings.reset_bindings()
	player.apply_settings()
	_build_page()
	_save()

func _reset_section() -> void:
	if not on_settings:
		return
	var groups := [
		["fov", "dynamic_fov", "view_bob", "crosshair", "show_hotbar"],
		["sensitivity", "invert_y", "double_tap_sprint"],
		[],
		["render_distance", "brightness", "shadows", "msaa", "max_fps", "vsync", "fullscreen", "show_fps"],
		["master_volume", "effects_volume"]]
	for key in groups[selected]:
		settings.set_option(key, settings.DEFAULTS[key])
	if selected == 2:
		settings.reset_bindings()
	player.apply_settings()
	_build_page()
	_save()

func _process(delta: float) -> void:
	if save_timer >= 0.0:
		save_timer -= delta
		if save_timer <= 0.0:
			_save()
	fps_label.visible = settings != null and settings.values.show_fps and not open
	if fps_label.visible:
		fps_timer -= delta
		if fps_timer <= 0:
			fps_timer = 0.25
			fps_label.text = "%d FPS" % Engine.get_frames_per_second()
