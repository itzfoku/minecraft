extends RefCounted
## Original balance for the sandbox: seconds by hand, preferred tool and required harvest tier.
const Items = preload("res://craft_items.gd")
const PICK := 0
const AXE := 1
const SHOVEL := 2
const SWORD := 3
const HOE := 4
const NONE := -1
const TABLE := {
	0:[0.75,SHOVEL,0], 1:[0.65,SHOVEL,0], 2:[5.8,PICK,1],
	3:[2.2,AXE,0], 4:[0.9,NONE,0], 5:[2.8,AXE,0],
	6:[0.45,HOE,0], 7:[0.12,NONE,0], 9:[2.3,AXE,0],
	10:[0.7,SHOVEL,0], 11:[0.45,SHOVEL,0], 12:[0.9,SHOVEL,0],
	13:[3.5,PICK,1], 14:[2.8,AXE,0], 15:[0.45,HOE,0],
	16:[7.0,PICK,1], 17:[8.0,PICK,2], 18:[7.4,PICK,2],
	Items.FURNACE:[6.0,PICK,1], Items.BRICKS:[4.8,PICK,1]
}

static func breakable(id: int) -> bool:
	return TABLE.has(id)

static func can_harvest(id: int, tool: int) -> bool:
	if not breakable(id):
		return false
	var data: Array = TABLE[id]
	return data[2] == 0 or (Items.tool_kind(tool) == data[1] and Items.tool_tier(tool) >= data[2])

static func seconds(id: int, tool: int) -> float:
	if not breakable(id):
		return INF
	var data: Array = TABLE[id]
	var time: float = data[0]
	if Items.is_tool_item(tool) and Items.tool_kind(tool) == data[1]:
		time /= float([2.8, 4.6, 7.3, 5.5][(tool - Items.FIRST_TOOL) / 5])
	elif Items.tool_kind(tool) == SWORD and id in [6,15]:
		time /= 1.7
	if not can_harvest(id, tool):
		time *= 2.0
	return maxf(0.10,time)

static func drop_id(id: int, tool: int) -> int:
	if not can_harvest(id, tool):
		return -1
	if id == 0:
		return 1
	return Items.COAL if id == 16 else id

static func wear_cost(id: int, tool: int) -> int:
	if not Items.is_tool_item(tool) or not breakable(id) or id == 7:
		return 0
	return 1 if Items.tool_kind(tool) == TABLE[id][1] else 2
