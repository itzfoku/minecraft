extends RefCounted
## Original item icons and three-dimensional pixel models.
const STICK := 20
const COAL := 21
const CHARCOAL := 22
const IRON := 23
const COPPER := 24
const FURNACE := 25
const BRICKS := 26
const FIRST_TOOL := 27
const LAST_TOOL := 46
const FRUIT := 47
const ROASTED_FRUIT := 48
const LAST_ID := ROASTED_FRUIT
const TOOL_NAMES := ["Кирка", "Топор", "Лопата", "Меч", "Мотыга"]
const MATERIAL_NAMES := ["деревянный", "каменный", "железный", "медный"]
const MATERIAL_COLORS := [Color("b68a54"), Color("8d9691"), Color("d2dbd7"), Color("d18a54")]
static var icon_cache := {}
static var mesh_cache := {}

static func is_tool_item(id: int) -> bool:
	return id >= FIRST_TOOL and id <= LAST_TOOL

static func is_block(id: int) -> bool:
	return id >= 0 and id <= 19 or id in [FURNACE, BRICKS]

static func food_value(id: int) -> float:
	match id:
		FRUIT: return 2.5
		ROASTED_FRUIT: return 5.0
	return 0.0

static func stack_limit(id: int) -> int:
	return 1 if is_tool_item(id) else 64

static func tool_kind(id: int) -> int:
	return (id - FIRST_TOOL) % 5 if is_tool_item(id) else -1

static func tool_tier(id: int) -> int:
	if not is_tool_item(id):
		return 0
	return [1, 2, 3, 2][(id - FIRST_TOOL) / 5]

static func max_durability(id: int) -> int:
	return [72, 160, 320, 230][(id - FIRST_TOOL) / 5] if is_tool_item(id) else 0

static func durability(stack: Dictionary) -> int:
	var id: int = stack.get("id",0)
	return clampi(int(stack.get("durability",max_durability(id))),0,max_durability(id))

static func name_of(id: int) -> String:
	match id:
		STICK: return "Палка"
		COAL: return "Уголь"
		CHARCOAL: return "Древесный уголь"
		IRON: return "Железный слиток"
		COPPER: return "Медный слиток"
		FURNACE: return "Печь"
		BRICKS: return "Каменные кирпичи"
		FRUIT: return "Лесной плод"
		ROASTED_FRUIT: return "Печёный плод"
	if is_tool_item(id):
		return "%s (%s)" % [TOOL_NAMES[tool_kind(id)], MATERIAL_NAMES[(id - FIRST_TOOL) / 5]]
	return "?"

static func _dot(img: Image, x: int, y: int, c: Color, width := 1) -> void:
	for dy in range(width):
		for dx in range(width):
			if x + dx >= 0 and x + dx < 16 and y + dy >= 0 and y + dy < 16:
				img.set_pixel(x + dx, y + dy, c)

static func _line(img: Image, a: Vector2i, b: Vector2i, c: Color, width := 1) -> void:
	var n := maxi(absi(a.x - b.x), absi(a.y - b.y))
	for i in range(n + 1):
		var t := float(i) / maxi(1, n)
		var point := Vector2(a).lerp(Vector2(b), t).round()
		_dot(img, int(point.x), int(point.y), c, width)

static func image_for(id: int) -> Image:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	var wood := Color("926039")
	var highlight := Color("c89a5e")
	if id == STICK:
		_line(img, Vector2i(3, 13), Vector2i(11, 3), wood, 2)
		_line(img, Vector2i(4, 13), Vector2i(12, 3), highlight)
	elif id in [COAL, CHARCOAL]:
		for y in range(3, 13):
			for x in range(3, 13):
				if Vector2(x - 8, y - 8).length() < 5.4:
					var c := Color("3e4140") if id == COAL else Color("514435")
					_dot(img, x, y, c.lightened(float((x * 7 + y * 3) % 5) * 0.045))
	elif id in [IRON, COPPER]:
		var c: Color = MATERIAL_COLORS[2 if id == IRON else 3]
		for y in range(5, 12):
			for x in range(3, 13):
				if y in [5, 11] and (x == 3 or x == 12):
					continue
				_dot(img, x, y, c.darkened(0.25) if y >= 10 else (c.lightened(0.18) if y <= 6 else c))
	elif id in [FURNACE, BRICKS]:
		var rng := RandomNumberGenerator.new()
		rng.seed = 773 + id
		for y in range(16):
			for x in range(16):
				var c := Color("6b716d") if id == FURNACE else Color("929996")
				if id == BRICKS and (y % 5 == 0 or (x + (4 if (y / 5) % 2 == 1 else 0)) % 8 == 0):
					c = Color("555c59")
				elif id == FURNACE:
					if x in [0, 15] or y in [0, 15]:
						c = Color("4a504b")
					elif x >= 4 and x <= 11 and y >= 7 and y <= 12:
						c = Color("292c29") if y < 11 else Color("594638")
					elif y in [3, 4] and x >= 5 and x <= 10:
						c = Color("909590")
				_dot(img, x, y, c.lightened(rng.randf_range(0.0, 0.12)))
	elif id in [FRUIT, ROASTED_FRUIT]:
		var skin := Color("a63f69") if id == FRUIT else Color("bd7238")
		for y in range(5,14):
			for x in range(3,13):
				if Vector2((x-7.5)/4.7,(y-9.0)/4.6).length() <= 1.0:
					_dot(img,x,y,skin.lightened(0.22 if x < 7 and y < 10 else 0.0).darkened(0.20 if y >= 12 else 0.0))
		_line(img,Vector2i(8,5),Vector2i(9,2),Color("775330"))
		_line(img,Vector2i(9,3),Vector2i(12,2),Color("78a45c") if id == FRUIT else Color("a38a50"),2)
	elif is_tool_item(id):
		var kind := tool_kind(id)
		var c: Color = MATERIAL_COLORS[(id - FIRST_TOOL) / 5]
		var edge: Color = c.darkened(0.30)
		_line(img, Vector2i(2, 12), Vector2i(10, 4), wood, 2)
		_line(img, Vector2i(3, 12), Vector2i(10, 5), highlight)
		match kind:
			0: # compact hooked pick
				_line(img, Vector2i(4, 2), Vector2i(12, 2), edge, 2)
				_line(img, Vector2i(12, 2), Vector2i(13, 6), edge, 2)
				_line(img, Vector2i(5, 2), Vector2i(12, 2), c)
				_line(img, Vector2i(12, 3), Vector2i(13, 5), c)
			1:
				_line(img, Vector2i(9, 2), Vector2i(13, 2), edge, 2)
				for y in range(3, 7):
					for x in range(10, 15):
						_dot(img, x, y, c if x < 14 else edge)
				_line(img, Vector2i(10, 7), Vector2i(13, 7), edge)
			2:
				_line(img, Vector2i(10, 2), Vector2i(13, 2), edge, 2)
				_line(img, Vector2i(11, 3), Vector2i(12, 5), c, 3)
				_dot(img, 11, 6, edge, 2)
			3:
				_line(img, Vector2i(6, 9), Vector2i(13, 2), edge, 2)
				_line(img, Vector2i(7, 9), Vector2i(13, 3), c)
				_line(img, Vector2i(5, 6), Vector2i(9, 10), Color("9d784b"), 2)
			4:
				_line(img, Vector2i(7, 2), Vector2i(13, 2), edge, 2)
				_line(img, Vector2i(8, 2), Vector2i(13, 2), c)
	return img

static func icon(id: int) -> Texture2D:
	if not icon_cache.has(id):
		icon_cache[id] = ImageTexture.create_from_image(image_for(id))
	return icon_cache[id]

static func mesh_for(id: int) -> Mesh:
	if mesh_cache.has(id):
		return mesh_cache[id]
	var mat := StandardMaterial3D.new()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	if is_block(id):
		mat.albedo_texture = icon(id)
		var box := BoxMesh.new()
		box.material = mat
		mesh_cache[id] = box
		return box
	# Extruded, colored pixels produce a real silhouette, not an invisible cube.
	var img := image_for(id)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	var offsets := [
		[Vector3(1,1,1), Vector3(1,1,0), Vector3(1,0,0), Vector3(1,0,1)],
		[Vector3(0,1,0), Vector3(0,1,1), Vector3(0,0,1), Vector3(0,0,0)],
		[Vector3(0,1,0), Vector3(1,1,0), Vector3(1,1,1), Vector3(0,1,1)],
		[Vector3(0,0,1), Vector3(1,0,1), Vector3(1,0,0), Vector3(0,0,0)],
		[Vector3(0,1,1), Vector3(1,1,1), Vector3(1,0,1), Vector3(0,0,1)],
		[Vector3(1,1,0), Vector3(0,1,0), Vector3(0,0,0), Vector3(1,0,0)]]
	var normals := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
	var steps := [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,-1), Vector2i(0,1)]
	for y in range(16):
		for x in range(16):
			var color := img.get_pixel(x, y)
			if color.a < 0.5:
				continue
			var origin := Vector3(float(x)/16.0-0.5, float(15-y)/16.0-0.5, -0.045)
			for f in range(6):
				if f < 4:
					var n: Vector2i = Vector2i(x,y) + steps[f]
					if n.x >= 0 and n.x < 16 and n.y >= 0 and n.y < 16 and img.get_pixelv(n).a > 0.5:
						continue
				st.set_normal(normals[f])
				st.set_color(color)
				for k in [0,1,2,0,2,3]:
					st.add_vertex(origin + offsets[f][k] * Vector3(0.0625,0.0625,0.09))
	var mesh := st.commit()
	mesh_cache[id] = mesh
	return mesh
