extends CanvasLayer

const Items = preload("res://craft_items.gd")
const Crafting = preload("res://crafting.gd")
var recipe_button: Button
var recipe_overlay: Panel
var recipe_choice: OptionButton
var recipe_preview: GridContainer
var recipe_output: Label
var recipe_status: Label
var furnace_labels: Array = []
var cook_bar: ProgressBar
const Blocks = preload("res://terrain_blocks.gd")

const ITEM_NAMES := ["", "Земля", "Камень", "Доски", "Стекло", "Бревно", "Листва", "Факел", "Вода", "Верстак"]
const ICONS := [null, preload("res://icon_dirt.png"), preload("res://icon_stone.png"),
	preload("res://oak_planks.png"), preload("res://glass.png"), preload("res://oak_log.png"),
	preload("res://oak_leaves.png"), preload("res://icon_torch.png"), null, preload("res://icon_workbench.png")]
const GOLD := Color("ffe293")
const INK := Color("392f29")
const ACCENT := Color("79613b")
const SLOT_SIZE := 44
const SLOT_GAP := 4
const BAR_WIDTH := 9 * SLOT_SIZE + 8 * SLOT_GAP
const MUTED := Color("65564a")
const PANEL_SIZE := Vector2(488, 448)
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
var aim: ColorRect
var mining_meter: ProgressBar
var mining_warning: Label
var vitals_panel: Panel
var health_bar: ProgressBar
var hunger_bar: ProgressBar
var health_text: Label
var hunger_text: Label
var eating_meter: ProgressBar
var eating_text: Label
var damage_overlay: ColorRect
var damage_tween: Tween
var death_overlay: ColorRect
var death_panel: Panel
var death_title: Label
var death_reason: Label
var respawn_button: Button
var close_hint: Label
var name_fade: Tween
var torch_icon: AtlasTexture = _make_torch_icon()
var slot_normal := _inset(Color("9e927d"), Color("675b4c"), Color("f2e2bd"))
var slot_focus := _inset(Color("c2b294"), Color("4e6547"), Color("e4f0bf"))
var slot_active := _inset(Color("b7a07a"), Color("704420"), GOLD, 3)
var bar_normal := _inset(Color("424238e8"), Color("24271f"), Color("96917a"))
var bar_active := _inset(Color("5b5948"), Color("9b7139"), GOLD, 3)

func _item_name(id: int) -> String:
	if id >= Items.STICK:
		return Items.name_of(id)
	if id >= Blocks.SAND and id <= Blocks.BEDROCK:
		return Blocks.NAMES[id - Blocks.SAND]
	return ITEM_NAMES[id] if id >= 0 and id < ITEM_NAMES.size() else "?"

func _item_icon(id: int) -> Texture2D:
	if id >= Items.STICK:
		return Items.icon(id)
	if id >= Blocks.SAND and id <= Blocks.BEDROCK:
		return Blocks.texture(id)
	if id == 7:
		return torch_icon
	return ICONS[id] if id >= 0 and id < ICONS.size() else null

func _make_torch_icon() -> AtlasTexture:
	var atlas := AtlasTexture.new()
	atlas.atlas = ICONS[7]
	atlas.region = Rect2(5, 4, 6, 12)
	return atlas

func _style(fill: Color, border: Color, weight: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(weight)
	style.set_corner_radius_all(radius)
	return style

func _inset(fill: Color, dark: Color, light: Color, width := 2) -> StyleBoxFlat:
	var style := _style(fill, dark, width, 0)
	style.border_color = dark
	# An inner highlight gives the square recess a pixel-art appearance.
	style.shadow_color = light
	style.shadow_size = 1
	style.shadow_offset = Vector2(1, 1)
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

func _slot(parent: Node, group: String, index: int, width := SLOT_SIZE) -> Panel:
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
		slot.set_meta("key_label", _text(slot, str(index + 1), Vector2(3,0), 10, Color("f4ebd3")))
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size = Vector2.ONE * (width - 14)
	icon.position = Vector2(7,7)
	slot.add_child(icon)
	var count := _text(slot, "", Vector2(0, width - 20), 14, Color.WHITE)
	count.add_theme_color_override("font_outline_color", Color("10151e"))
	count.add_theme_constant_override("outline_size", 4)
	count.size.x = width - 4
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slot.set_meta("count", count)
	slot.set_meta("icon", icon)
	var gauge := ColorRect.new()
	gauge.color = Color("252822")
	gauge.position = Vector2(6,width-7)
	gauge.size = Vector2(width-12,4)
	gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(gauge)
	var fill := ColorRect.new()
	fill.size = gauge.size
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gauge.add_child(fill)
	gauge.hide()
	slot.set_meta("gauge",gauge)
	slot.set_meta("gauge_fill",fill)
	return slot

func _grid(parent: Node, group: String, at: Vector2, cols: int, rows: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = cols
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.position = at
	grid.add_theme_constant_override("h_separation", SLOT_GAP)
	grid.add_theme_constant_override("v_separation", SLOT_GAP)
	parent.add_child(grid)
	for i in range(rows * cols):
		_slot(grid, group, i)
	return grid

func setup(owner_player) -> void:
	player = owner_player
	_build_vitals()
	bar = _grid(self, "hotbar", Vector2.ZERO, 9, 1)
	# Gameplay bar only displays items. The in-panel copy handles clicks.
	for slot in bar.get_children():
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item_name = _text(self, "", Vector2.ZERO, 16, Color.WHITE)
	item_name.add_theme_color_override("font_outline_color", Color("0c141c"))
	item_name.add_theme_constant_override("outline_size", 5)
	item_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aim = ColorRect.new()
	aim.color = Color.WHITE
	aim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aim.size = Vector2(4,4)
	add_child(aim)
	aim.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	mining_meter = ProgressBar.new()
	mining_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mining_meter.max_value = 1.0
	mining_meter.show_percentage = false
	mining_meter.add_theme_stylebox_override("background", _style(Color("171c16cc"),Color("a39c81"),1,0))
	mining_meter.add_theme_stylebox_override("fill", _style(Color("d5bf79"),Color.TRANSPARENT,0,0))
	mining_meter.size = Vector2(92,7)
	add_child(mining_meter)
	mining_meter.hide()
	mining_warning = _text(self,"Нужен подходящий инструмент",Vector2.ZERO,13,Color("ffe3ad"))
	mining_warning.add_theme_color_override("font_outline_color",Color("151a16"))
	mining_warning.add_theme_constant_override("outline_size",4)
	mining_warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mining_warning.hide()
	shade = ColorRect.new()
	shade.color = Color("050d17a6")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shell := _style(Color("d9cbb0"), Color("54453a"), 3, 0)
	shell.shadow_color = Color("160e0ac0")
	shell.shadow_size = 8
	shell.shadow_offset = Vector2(5, 7)
	panel = _panel(shade, Vector2.ZERO, PANEL_SIZE, shell)
	_panel(panel, Vector2(6,6), Vector2(476,34), _style(Color("bba885"), Color("ebdebf"), 1, 0))
	_text(panel, "Инвентарь", Vector2(20,8), 20, INK)
	close_hint = _text(panel, "E / Esc   Закрыть", Vector2(282,15), 12, INK)
	close_hint.size.x = 183
	close_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	close_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var frame := _panel(panel, Vector2(30,51), Vector2(148,148), _inset(Color("4b5344"), Color("61533c"), Color("f0e4c7")))
	_panel(frame, Vector2(12,134), Vector2(124,3), _style(Color("343c31"), Color.TRANSPARENT, 0, 0))
	var view := SubViewportContainer.new()
	view.size = Vector2(148,148)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(view)
	portrait = SubViewport.new()
	portrait.size = Vector2i(148,148)
	portrait.transparent_bg = true
	portrait.own_world_3d = true
	view.add_child(portrait)
	player.explorer.build_portrait(portrait)
	_panel(panel, Vector2(192,51), Vector2(266,148), _style(Color("c6b79a"), Color("a99474"), 1, 0))
	heading = _text(panel, "Крафт", Vector2(204,57), 15, INK)
	grids.craft = _grid(panel, "craft", Vector2(222,94), 2, 2)
	# The 3x3 bench uses smaller slots within the same panel.
	grids.bench = _grid(panel, "bench", Vector2(203,79), 3, 3)
	grids.bench.scale = Vector2.ONE * 0.79
	_text(panel, "→", Vector2(328,112), 27, ACCENT)
	result = _slot(panel, "result", 0, 54)
	result.position = Vector2(387,104)
	grids.furnace_input = _grid(panel, "furnace_input", Vector2(276,77), 1, 1)
	grids.furnace_fuel = _grid(panel, "furnace_fuel", Vector2(276,139), 1, 1)
	furnace_labels.append(_text(panel, "Сырьё", Vector2(203,90), 13, INK))
	furnace_labels.append(_text(panel, "Топливо", Vector2(203,151), 13, INK))
	cook_bar = ProgressBar.new()
	cook_bar.position = Vector2(334,165)
	cook_bar.size = Vector2(111,16)
	cook_bar.max_value = 4.0
	cook_bar.show_percentage = false
	panel.add_child(cook_bar)
	_build_recipe_guide()
	_text(panel, "Рюкзак", Vector2(30,206), 15, INK)
	prompt = _text(panel, "", Vector2(125,206), 14, ACCENT)
	prompt.size.x = 333
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	grids.inventory = _grid(panel, "inventory", Vector2(30,229), 9, 3)
	grids.hotbar = _grid(panel, "hotbar", Vector2(30,380), 9, 1)
	_text(panel, "ЛКМ  Взять   •   ПКМ  Разделить   •   Shift + ЛКМ  Перенести", Vector2(30,428), 11, MUTED)
	cursor = _slot(self, "cursor", 0)
	cursor.add_theme_stylebox_override("panel", _style(Color("00000000"), Color.TRANSPARENT, 0, 0))
	_build_death()
	get_viewport().size_changed.connect(_layout)
	_layout()
	show_pack(false, false)

func _layout() -> void:
	var extent := get_viewport().get_visible_rect().size
	var ratio := minf(1.0, minf((extent.x - 16) / PANEL_SIZE.x, (extent.y - 16) / PANEL_SIZE.y))
	panel.scale = Vector2.ONE * maxf(ratio, 0.01)
	panel.position = ((extent - PANEL_SIZE * panel.scale) * 0.5).round()
	bar.scale = Vector2.ONE * clampf((extent.x - 16) / float(BAR_WIDTH), 0.01, 1.0)
	bar.position = Vector2((extent.x - BAR_WIDTH * bar.scale.x) / 2, extent.y - SLOT_SIZE * bar.scale.y - 18).round()

	vitals_panel.scale = bar.scale
	vitals_panel.position = Vector2(bar.position.x,bar.position.y - 56 * bar.scale.y).round()
	item_name.position = Vector2(0, vitals_panel.position.y - 32)
	eating_meter.position = Vector2((extent.x-120.0)*0.5,extent.y*0.5+15.0).round()
	eating_text.position = Vector2(0,extent.y*0.5+27.0)
	eating_text.size.x = extent.x
	var death_scale := minf(1.0,minf((extent.x-16)/380.0,(extent.y-16)/206.0))
	death_panel.scale = Vector2.ONE*maxf(0.05,death_scale)
	death_panel.position = ((extent-death_panel.size*death_panel.scale)*0.5).round()
	item_name.size.x = extent.x
	mining_meter.position = Vector2((extent.x - 92.0)*0.5,extent.y*0.5+15.0).round()
	mining_warning.position = Vector2(0,extent.y*0.5+27.0)
	mining_warning.size.x = extent.x

func show_mining(progress: float, wrong_tool: bool) -> void:
	var visible: bool = progress > 0.0 and not player.is_inventory_open
	mining_meter.visible = visible
	mining_meter.value = progress
	mining_warning.visible = visible and wrong_tool

func notify(message: String) -> void:
	if name_fade:
		name_fade.kill()
	item_name.visible = not player.is_inventory_open
	item_name.text = message
	item_name.modulate.a = 1.0
	name_fade = create_tween()
	name_fade.tween_interval(1.8)
	name_fade.tween_property(item_name,"modulate:a",0.0,0.35)

func announce(id: int) -> void:
	if name_fade:
		name_fade.kill()
	item_name.visible = id > 0 and not player.is_inventory_open and player.settings.values.show_hotbar
	if item_name.visible:
		item_name.text = _item_name(id)
		if Items.food_value(id) > 0.0:
			item_name.text += "  ·  Удерживай " + player.settings.binding_text("place_block")
		if Items.is_tool_item(id):
			item_name.text += "  %d / %d" % [Items.durability(player.hotbar[player.active_hotbar_slot]),Items.max_durability(id)]
		item_name.modulate.a = 1.0
		name_fade = create_tween()
		name_fade.tween_interval(1.1)
		name_fade.tween_property(item_name, "modulate:a", 0.0, 0.35)

func show_pack(open: bool, bench: bool, furnace := false) -> void:
	hovered = null
	show_mining(0.0,false)
	shade.visible = open
	item_name.hide()
	bar.visible = not open and player.settings.values.show_hotbar and not player.vitals.dead and not player.respawning
	vitals_panel.visible = bar.visible
	aim.visible = not open and player.settings.values.crosshair and not player.vitals.dead and not player.respawning
	grids.craft.visible = not bench and not furnace
	grids.bench.visible = bench and not furnace
	grids.furnace_input.visible = furnace
	grids.furnace_fuel.visible = furnace
	for node in furnace_labels:
		node.visible = furnace
	cook_bar.visible = furnace
	recipe_button.visible = not furnace
	recipe_overlay.hide()
	heading.text = "Печь" if furnace else ("Верстак" if bench else "Крафт")
	portrait.render_target_update_mode = SubViewport.UPDATE_ALWAYS if open else SubViewport.UPDATE_DISABLED

func apply_preferences() -> void:
	bar.visible = not player.is_inventory_open and player.settings.values.show_hotbar and not player.vitals.dead and not player.respawning
	vitals_panel.visible = bar.visible
	aim.visible = not player.is_inventory_open and player.settings.values.crosshair and not player.vitals.dead and not player.respawning
	if not bar.visible:
		item_name.hide()
	close_hint.text = player.settings.binding_text("inventory") + " / Esc   Закрыть"
	for grid in [bar, grids.hotbar]:
		for i in range(9):
			var label: Label = grid.get_child(i).get_meta("key_label")
			var key: String = player.settings.binding_text("hotbar_" + str(i + 1))
			label.text = key.left(3)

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
	if slot.get_parent() == bar:
		slot.add_theme_stylebox_override("panel", bar_active if active else bar_normal)
	else:
		slot.add_theme_stylebox_override("panel", slot_focus if slot == hovered else (slot_active if active else slot_normal))

func _hint() -> void:
	prompt.text = ""
	if hovered:
		var item: Dictionary = hovered.get_meta("item", {})
		if item.get("count", 0) > 0:
			if Items.food_value(item.id) > 0.0:
				prompt.text = "%s × %d  (+%g сытости)" % [_item_name(item.id),item.count,Items.food_value(item.id)]
			elif Items.is_tool_item(item.id):
				prompt.text = "%s  %d/%d" % [_item_name(item.id),Items.durability(item),Items.max_durability(item.id)]
			else:
				prompt.text = "%s  × %d" % [_item_name(item.id), item.count]

func _click(event: InputEvent, slot: Panel) -> void:
	if event is InputEventMouseButton and event.pressed and player.is_inventory_open:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			player.slot_click(slot.get_meta("group"), slot.get_meta("index"), event.button_index == MOUSE_BUTTON_RIGHT, event.shift_pressed)
			slot.accept_event()

func _display(slot: Panel, item: Dictionary) -> void:
	slot.set_meta("item", item)
	var icon: TextureRect = slot.get_meta("icon")
	var label: Label = slot.get_meta("count")
	icon.texture = _item_icon(item.id) if item.count > 0 else null
	icon.modulate = Color("78ab58") if item.id == 6 else Color.WHITE
	label.text = str(item.count) if item.count > 1 else ""
	var gauge: ColorRect = slot.get_meta("gauge")
	var fill: ColorRect = slot.get_meta("gauge_fill")
	gauge.visible = item.count > 0 and Items.is_tool_item(item.id)
	if gauge.visible:
		var fraction := float(Items.durability(item)) / Items.max_durability(item.id)
		fill.size.x = gauge.size.x * fraction
		fill.color = Color("d85d45").lerp(Color("94ce65"),fraction)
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
	if player.using_furnace:
		cook_bar.value = player.active_furnace.progress
		cook_bar.tooltip_text = "Топливо: %.1f с" % player.active_furnace.burn
	if cursor.visible:
		_display(cursor, player.held_item)
	_hint()

func animate(delta: float) -> void:
	var mouse := get_viewport().get_mouse_position()
	if cursor.visible:
		cursor.position = (mouse + Vector2(7,7)).clamp(Vector2.ZERO, get_viewport().get_visible_rect().size - cursor.size)
	var gaze := (panel.get_local_mouse_position() - Vector2(104, 125)) / Vector2(210,220)
	player.explorer.animate(delta, gaze.clamp(-Vector2.ONE, Vector2.ONE))

func _build_recipe_guide() -> void:
	recipe_button = Button.new()
	recipe_button.text = "Рецепты"
	recipe_button.position = Vector2(162,9)
	recipe_button.size = Vector2(112,28)
	recipe_button.pressed.connect(_toggle_recipe_guide)
	panel.add_child(recipe_button)
	recipe_overlay = _panel(panel, Vector2(23,45), Vector2(442,157), _style(Color("e3d4b5"), Color("79613b"), 2, 0))
	recipe_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	recipe_overlay.z_index = 2
	recipe_choice = OptionButton.new()
	recipe_choice.position = Vector2(142,9)
	recipe_choice.size = Vector2(290,32)
	recipe_choice.item_selected.connect(_preview_recipe)
	recipe_overlay.add_child(recipe_choice)
	recipe_preview = GridContainer.new()
	recipe_preview.columns = 3
	recipe_preview.position = Vector2(10,10)
	recipe_preview.add_theme_constant_override("h_separation", 2)
	recipe_preview.add_theme_constant_override("v_separation", 2)
	recipe_overlay.add_child(recipe_preview)
	for i in range(9):
		var cell := _slot(recipe_preview, "preview", i, 36)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	recipe_output = _text(recipe_overlay, "", Vector2(142,45), 15, INK)
	recipe_status = _text(recipe_overlay, "", Vector2(142,119), 12, INK)
	var fill := Button.new()
	fill.position = Vector2(142,79)
	fill.size = Vector2(290,34)
	fill.text = "Заполнить сетку"
	fill.pressed.connect(_fill_from_guide)
	recipe_overlay.add_child(fill)
	recipe_overlay.hide()

func _toggle_recipe_guide() -> void:
	if recipe_overlay.visible:
		recipe_overlay.hide()
		return
	recipe_choice.clear()
	var width := 3 if player.using_bench else 2
	var recipes := Crafting.recipes()
	for i in range(recipes.size()):
		var recipe: Dictionary = recipes[i]
		if recipe.pattern.size() <= width and recipe.pattern[0].size() <= width:
			recipe_choice.add_item(_item_name(recipe.id) + " ×" + str(recipe.count), i)
	recipe_overlay.show()
	recipe_choice.select(0)
	_preview_recipe(0)

func _preview_recipe(index: int) -> void:
	var recipe: Dictionary = Crafting.recipes()[recipe_choice.get_item_id(index)]
	var pattern: Array = recipe.pattern
	for i in range(9):
		var y := i / 3
		var x := i % 3
		var id: int = pattern[y][x] if y < pattern.size() and x < pattern[y].size() else 0
		var display_id := 5 if id == Crafting.ANY_LOG else (Items.COAL if id == Crafting.ANY_COAL else id)
		_display(recipe_preview.get_child(i), {"id":display_id,"count":1 if id != 0 else 0})
	recipe_output.text = "→ " + _item_name(recipe.id) + " ×" + str(recipe.count)
	recipe_status.text = "Понадобятся материалы из рюкзака"

func _fill_from_guide() -> void:
	if player.fill_recipe(recipe_choice.get_selected_id()):
		recipe_overlay.hide()
	else:
		recipe_status.text = "Освободи сетку / не хватает материалов"

func _meter(parent: Node, pos: Vector2, extent: Vector2, maximum: float, tint: Color) -> ProgressBar:
	var meter := ProgressBar.new()
	meter.position = pos
	meter.size = extent
	meter.max_value = maximum
	meter.show_percentage = false
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.add_theme_stylebox_override("background",_style(Color("24291fe8"),Color("9b9279"),1,0))
	meter.add_theme_stylebox_override("fill",_style(tint,Color.TRANSPARENT,0,0))
	parent.add_child(meter)
	return meter

func _build_vitals() -> void:
	damage_overlay = ColorRect.new()
	damage_overlay.color = Color("cf312e00")
	damage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(damage_overlay)
	damage_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vitals_panel = _panel(self,Vector2.ZERO,Vector2(BAR_WIDTH,47),_style(Color("20271fdf"),Color("8f8469"),1,3))
	_text(vitals_panel,"Здоровье",Vector2(9,3),12,Color("f8dbd0"))
	_text(vitals_panel,"Сытость",Vector2(228,3),12,Color("f3dfad"))
	health_text = _text(vitals_panel,"20/20",Vector2(143,3),12,Color.WHITE)
	hunger_text = _text(vitals_panel,"20/20",Vector2(367,3),12,Color.WHITE)
	health_text.size.x = 56
	hunger_text.size.x = 56
	health_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hunger_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	health_bar = _meter(vitals_panel,Vector2(9,24),Vector2(193,13),20.0,Color("c85850"))
	hunger_bar = _meter(vitals_panel,Vector2(228,24),Vector2(193,13),20.0,Color("d0aa54"))
	eating_meter = _meter(self,Vector2.ZERO,Vector2(120,7),1.0,Color("8db65d"))
	eating_text = _text(self,"Еда",Vector2.ZERO,13,Color("f0e2ba"))
	eating_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eating_text.add_theme_color_override("font_outline_color",Color("171d14"))
	eating_text.add_theme_constant_override("outline_size",4)
	show_eating(0.0)
	refresh_vitals()

func refresh_vitals() -> void:
	health_bar.value = player.vitals.health
	hunger_bar.value = player.vitals.hunger
	health_text.text = "%d/20" % ceili(player.vitals.health)
	hunger_text.text = "%d/20" % ceili(player.vitals.hunger)

func flash_damage() -> void:
	if damage_tween:
		damage_tween.kill()
	damage_overlay.color.a = 0.23
	damage_tween = create_tween()
	damage_tween.tween_property(damage_overlay,"color:a",0.0,0.38)

func show_eating(progress: float) -> void:
	eating_meter.visible = progress > 0.0
	eating_meter.value = progress
	eating_text.visible = eating_meter.visible

func _build_death() -> void:
	death_overlay = ColorRect.new()
	death_overlay.color = Color("161a15e8")
	death_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(death_overlay)
	death_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_panel = _panel(death_overlay,Vector2.ZERO,Vector2(380,206),_style(Color("d9cbb0"),Color("79613b"),2,4))
	death_title = _text(death_panel,"Ты погиб",Vector2(20,16),26,INK)
	death_reason = _text(death_panel,"",Vector2(20,65),15,INK)
	_text(death_panel,"Предметы останутся с тобой.",Vector2(20,103),14,MUTED)
	respawn_button = Button.new()
	respawn_button.text = "Возродиться"
	respawn_button.position = Vector2(20,146)
	respawn_button.size = Vector2(340,43)
	respawn_button.pressed.connect(player.respawn)
	death_panel.add_child(respawn_button)
	death_overlay.hide()

func show_death(reason: String) -> void:
	death_title.text = "Ты погиб"
	death_reason.text = reason
	respawn_button.disabled = false
	respawn_button.text = "Возродиться"
	bar.hide()
	vitals_panel.hide()
	aim.hide()
	cursor.hide()
	item_name.hide()
	death_overlay.show()
	respawn_button.grab_focus()

func show_respawn_loading() -> void:
	death_title.text = "Возрождение"
	death_reason.text = "Загрузка места появления…"
	respawn_button.text = "Подожди"
	respawn_button.disabled = true
	death_overlay.show()

func hide_death() -> void:
	death_overlay.hide()
