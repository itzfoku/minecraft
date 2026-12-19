extends RefCounted

const Crafting = preload("res://crafting.gd")
const Items = preload("res://craft_items.gd")
const COOK_SECONDS := 4.0

static func create() -> Dictionary:
	return {"input":[{"id":0,"count":0}], "fuel":[{"id":0,"count":0}], "output":[{"id":0,"count":0}], "progress":0.0, "burn":0.0, "recipe":0}

static func valid(state) -> bool:
	if not state is Dictionary:
		return false
	for group in ["input","fuel","output"]:
		var cells = state.get(group)
		if not cells is Array or cells.size() != 1 or not cells[0] is Dictionary:
			return false
		var cell: Dictionary = cells[0]
		if not cell.get("id") is int or not cell.get("count") is int:
			return false
		if cell.id < 0 or cell.id > Items.LAST_ID or cell.count < 0 or cell.count > Items.stack_limit(cell.id):
			return false
	for key in ["progress","burn","recipe"]:
		if not state.get(key) is float and not state.get(key) is int:
			return false
	return true

static func tick(state: Dictionary, delta: float) -> void:
	var input: Dictionary = state.input[0]
	var fuel: Dictionary = state.fuel[0]
	var output: Dictionary = state.output[0]
	var result := Crafting.smelt(input.id) if input.count > 0 else 0
	if state.recipe != input.id or result == 0:
		state.progress = 0.0
		state.recipe = input.id
	var ready: bool = result > 0 and (output.count == 0 or output.id == result) and output.count < Items.stack_limit(result)
	if ready and state.burn <= 0.0 and fuel.count > 0:
		var duration := Crafting.fuel_time(fuel.id)
		if duration > 0.0:
			state.burn = duration
			fuel.count -= 1
			if fuel.count == 0:
				fuel.id = 0
	var powered := minf(delta, state.burn)
	state.burn = maxf(0.0, state.burn - delta)
	if not ready or powered <= 0.0:
		return
	state.progress += powered
	while state.progress >= COOK_SECONDS and input.count > 0 and output.count < Items.stack_limit(result):
		state.progress -= COOK_SECONDS
		input.count -= 1
		output.id = result
		output.count += 1
		if input.count == 0:
			input.id = 0
			state.progress = 0.0
