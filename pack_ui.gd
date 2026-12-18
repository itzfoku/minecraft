extends CanvasLayer

const ITEM_NAMES := ["", "Земля", "Камень", "Доски", "Стекло", "Бревно", "Листва", "Факел", "Вода", "Верстак"]
const ICONS := [null, preload("res://icon_dirt.png"), preload("res://icon_stone.png"),
	preload("res://oak_planks.png"), preload("res://glass.png"), preload("res://oak_log.png"),
	preload("res://oak_leaves.png"), preload("res://icon_torch.png"), null, preload("res://icon_workbench.png")]
const GOLD := Color("ffcc72")
const MUTED := Color("a8c3c6")
const PANEL_SIZE := Vector2(574, 558)
var player
var panel: Panel
var shade: ColorRect
var bar: GridContainer
var portrait: SubViewport
var cursor: Panel
var grids := {}
var result: Panel
var heading: Label
var prompt: Label
var hovered: Panel
var item_name: Label
var name_fade: Tween
var slot_normal := _style(Color("24333f"), Color("3b505b"), 1, 6)
var slot_focus := _style(Color("295054"), Color("7ad7c6"), 2, 6)
var slot_active := _style(Color("473e31"), GOLD, 2, 6)

func _style(fill: Color, border: Color, weight: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(weight)
	style.set_corner_radius_all(radius)
	return style

func _panel(parent: Node, pos: Vector2, extent: Vector2, style: StyleBox) -> Panel:
	var box := Panel.new()
	box.position = pos
	box.size = extent
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel", style)
	parent.add_child(box)
	return box

func _text(parent: Node, content: String, pos: Vector2, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = content
	label.position = pos
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", tint)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label

func _slot(parent: Node, group: String, index: int, width := 52) -> Panel:
	var slot := _panel(parent, Vector2.ZERO, Vector2.ONE * width, slot_normal)
	slot.custom_minimum_size = slot.size
	slot.set_meta("group", group)
	slot.set_meta("index", index)
	if group != "cursor":
		slot.mouse_filter = Control.MOUSE_FILTER_STOP
		slot.mouse_entered.connect(_focus.bind(slot))
		slot.mouse_exited.connect(_blur.bind(slot))
		slot.gui_input.connect(_click.bind(slot))
	if group == "hotbar":
		_text(slot, str(index + 1), Vector2(4,1), 11, MUTED)
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size = Vector2.ONE * (width - 20)
	icon.position = Vector2(10,10)
	slot.add_child(icon)
	var count := _text(slot, "", Vector2(0, width - 23), 14, Color.WHITE)
	count.add_theme_color_override("font_outline_color", Color("10151e"))
	count.add_theme_constant_override("outline_size", 4)
	count.size.x = width - 4
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slot.set_meta("count", count)
	slot.set_meta("icon", icon)
	return slot

func _grid(parent: Node, group: String, at: Vector2, cols: int, rows: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = cols
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.position = at
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(grid)
	for i in range(rows * cols):
		_slot(grid, group, i)
	return grid

func setup(owner_player) -> void:
	player = owner_player
	bar = _grid(self, "hotbar", Vector2.ZERO, 9, 1)
	# Gameplay bar only displays items. The in-panel copy handles clicks.
	for slot in bar.get_children():
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item_name = _text(self, "", Vector2.ZERO, 16, Color.WHITE)
	item_name.add_theme_color_override("font_outline_color", Color("0c141c"))
	item_name.add_theme_constant_override("outline_size", 5)
	item_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var aim := ColorRect.new()
	aim.color = Color.WHITE
	aim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aim.size = Vector2(4,4)
	add_child(aim)
	aim.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	shade = ColorRect.new()
	shade.color = Color("050d17a6")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel = _panel(shade, Vector2.ZERO, PANEL_SIZE, _style(Color("13202b"), Color("4f6871"), 2, 14))
	_text(panel, "Инвентарь", Vector2(28,13), 23, Color.WHITE)
	_text(panel, "E / Esc   Закрыть", Vector2(427,20), 13, MUTED)
	var frame := _panel(panel, Vector2(29,57), Vector2(184,184), _style(Color("203d46"), Color("355560"), 1, 9))
	_panel(frame, Vector2(31,168), Vector2(122,5), _style(Color("142e38"), Color.TRANSPARENT, 0, 2))
	var view := SubViewportContainer.new()
	view.size = Vector2(184,184)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(view)
	portrait = SubViewport.new()
	portrait.size = Vector2i(184,184)
	portrait.transparent_bg = true
	portrait.own_world_3d = true
	view.add_child(portrait)
	player.explorer.build_portrait(portrait)
	heading = _text(panel, "Крафт", Vector2(255,52), 15, GOLD)
	grids.craft = _grid(panel, "craft", Vector2(284,105), 2, 2)
	grids.bench = _grid(panel, "bench", Vector2(255,78), 3, 3)
	_text(panel, "→", Vector2(436,138), 26, MUTED)
	result = _slot(panel, "result", 0, 62)
	result.position = Vector2(483,129)
	_text(panel, "Рюкзак", Vector2(29,251), 15, MUTED)
	prompt = _text(panel, "", Vector2(136,251), 15, GOLD)
	prompt.size.x = 409
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	grids.inventory = _grid(panel, "inventory", Vector2(29,279), 9, 3)
	grids.hotbar = _grid(panel, "hotbar", Vector2(29,465), 9, 1)
	_text(panel, "ЛКМ  Взять / положить     ПКМ  Разделить / по одному     Shift + ЛКМ  Перенести", Vector2(29,526), 12, MUTED)
	cursor = _slot(self, "cursor", 0)
	get_viewport().size_changed.connect(_layout)
	_layout()
	show_pack(false, false)

func _layout() -> void:
	var extent := get_viewport().get_visible_rect().size
	var ratio := minf(1.0, minf((extent.x - 16) / PANEL_SIZE.x, (extent.y - 16) / PANEL_SIZE.y))
	panel.scale = Vector2.ONE * maxf(ratio, 0.01)
	panel.position = ((extent - PANEL_SIZE * panel.scale) * 0.5).round()
	bar.scale = Vector2.ONE * clampf((extent.x - 16) / 516.0, 0.01, 1.0)
	bar.position = Vector2((extent.x - 516 * bar.scale.x) / 2, extent.y - 52 * bar.scale.y - 18).round()

	item_name.position = Vector2(0, bar.position.y - 34)
	item_name.size.x = extent.x

func announce(id: int) -> void:
	if name_fade:
		name_fade.kill()
	item_name.visible = id > 0 and not player.is_inventory_open
	if item_name.visible:
		item_name.text = ITEM_NAMES[id]
		item_name.modulate.a = 1.0
		name_fade = create_tween()
		name_fade.tween_interval(1.1)
		name_fade.tween_property(item_name, "modulate:a", 0.0, 0.35)

func show_pack(open: bool, bench: bool) -> void:
	hovered = null
	shade.visible = open
	item_name.hide()
	bar.visible = not open
	grids.craft.visible = not bench
	grids.bench.visible = bench
	heading.text = "Верстак" if bench else "Крафт"
	portrait.render_target_update_mode = SubViewport.UPDATE_ALWAYS if open else SubViewport.UPDATE_DISABLED

func _focus(slot: Panel) -> void:
	hovered = slot
	slot.add_theme_stylebox_override("panel", slot_focus)
	_hint()

func _blur(slot: Panel) -> void:
	if hovered == slot:
		hovered = null
		_hint()
	_border(slot)

func _border(slot: Panel) -> void:
	if slot == cursor:
		return
	var active: bool = slot.get_meta("group") == "hotbar" and slot.get_meta("index") == player.active_hotbar_slot
	slot.add_theme_stylebox_override("panel", slot_focus if slot == hovered else (slot_active if active else slot_normal))

func _hint() -> void:
	prompt.text = ""
	if hovered:
		var item: Dictionary = hovered.get_meta("item", {})
		if item.get("count", 0) > 0:
			prompt.text = "%s  × %d" % [ITEM_NAMES[item.id], item.count]

func _click(event: InputEvent, slot: Panel) -> void:
	if event is InputEventMouseButton and event.pressed and player.is_inventory_open:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			player.slot_click(slot.get_meta("group"), slot.get_meta("index"), event.button_index == MOUSE_BUTTON_RIGHT, event.shift_pressed)
			slot.accept_event()

func _display(slot: Panel, item: Dictionary) -> void:
	slot.set_meta("item", item)
	var icon: TextureRect = slot.get_meta("icon")
	var label: Label = slot.get_meta("count")
	icon.texture = ICONS[item.id] if item.count > 0 else null
	label.text = str(item.count) if item.count > 1 else ""
	_border(slot)

func refresh() -> void:
	cursor.visible = player.is_inventory_open and player.held_item.count > 0
	if not player.is_inventory_open:
		for i in range(9):
			_display(bar.get_child(i), player.hotbar[i])
		return
	for group in grids:
		var grid: GridContainer = grids[group]
		if grid.visible:
			var items: Array = player.slots(group)
			for i in range(items.size()):
				_display(grid.get_child(i), items[i])
	_display(result, player.craft_result)
	if cursor.visible:
		_display(cursor, player.held_item)
	_hint()

func animate(delta: float) -> void:
	var mouse := get_viewport().get_mouse_position()
	if cursor.visible:
		cursor.position = (mouse + Vector2(10,10)).clamp(Vector2.ZERO, get_viewport().get_visible_rect().size - cursor.size)
	var gaze := (panel.get_local_mouse_position() - Vector2(121, 119)) / Vector2(210,220)
	player.explorer.animate(delta, gaze.clamp(-Vector2.ONE, Vector2.ONE))
