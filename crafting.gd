extends RefCounted
const Items = preload("res://craft_items.gd")
const ANY_LOG := -2
const ANY_COAL := -3
static var catalog: Array = []

static func recipes() -> Array:
	if not catalog.is_empty():
		return catalog
	_add([[ANY_LOG]], 3, 4)
	_add([[3], [3]], Items.STICK, 4)
	_add([[3,3],[3,3]], 9, 1)
	_add([[ANY_COAL],[Items.STICK]], 7, 4)
	_add([[2,2],[2,2]], Items.BRICKS, 4)
	_add([[10,10],[10,10]], 13, 2)
	_add([[2,2,2],[2,0,2],[2,2,2]], Items.FURNACE, 1)
	for tier in range(4):
		var material: int = [3, 2, Items.IRON, Items.COPPER][tier]
		var first: int = Items.FIRST_TOOL + tier * 5
		# Generic material heads and wooden handles; this project has its
		# own recipe table, not an imported recipe or asset pack.
		_add([[material,material,material],[0,Items.STICK,0],[0,Items.STICK,0]], first, 1)
		_add([[material,material],[material,Items.STICK],[0,Items.STICK]], first+1, 1)
		_add([[material],[Items.STICK],[Items.STICK]], first+2, 1)
		_add([[material],[material],[Items.STICK]], first+3, 1)
		_add([[material,material],[0,Items.STICK],[0,Items.STICK]], first+4, 1)
	return catalog

static func _add(pattern: Array, id: int, count: int) -> void:
	catalog.append({"pattern":pattern, "id":id, "count":count})

static func accepts(expected: int, actual: int) -> bool:
	if expected == ANY_LOG:
		return actual in [5,14]
	if expected == ANY_COAL:
		return actual in [Items.COAL,Items.CHARCOAL]
	return expected == actual

static func match_recipe(cells: Array, width: int) -> Dictionary:
	var left := width
	var right := -1
	var top := width
	var bottom := -1
	for i in range(cells.size()):
		if int(cells[i].count) > 0:
			left = mini(left, i % width)
			right = maxi(right, i % width)
			top = mini(top, i / width)
			bottom = maxi(bottom, i / width)
	if right < 0:
		return {"id":0,"count":0}
	for recipe in recipes():
		var pattern: Array = recipe.pattern
		var h := pattern.size()
		var w: int = pattern[0].size()
		if w != right-left+1 or h != bottom-top+1:
			continue
		for mirror in [false,true]:
			var valid := true
			for y in range(h):
				for x in range(w):
					var cell: Dictionary = cells[(top+y)*width+left+x]
					var expected: int = pattern[y][w-1-x if mirror else x]
					var actual: int = cell.id if cell.count > 0 else 0
					if not accepts(expected, actual):
						valid = false
						break
				if not valid:
					break
			if valid:
				return {"id":recipe.id,"count":recipe.count}
	return {"id":0,"count":0}

static func smelt(id: int) -> int:
	match id:
		10: return 4
		5,14: return Items.CHARCOAL
		16: return Items.COAL
		17: return Items.IRON
		18: return Items.COPPER
		Items.FRUIT: return Items.ROASTED_FRUIT
	return 0

static func fuel_time(id: int) -> float:
	match id:
		Items.COAL, Items.CHARCOAL: return 32.0
		5,14: return 8.0
		3: return 4.0
		Items.STICK: return 2.0
	return 0.0
