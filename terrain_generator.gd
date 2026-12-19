extends RefCounted
## Version 2 terrain: independent world-coordinate climate, relief, rivers,
## underground noise and cross-chunk vegetation. No chunk-order RNG.
const Blocks = preload("res://terrain_blocks.gd")
const SIZE := 16
const HEIGHT := 96
const SEA := 28
enum Biome { PLAINS, FOREST, DESERT, TAIGA, SNOWFIELD, MOUNTAINS, OCEAN, RIVER, BEACH }
const BIOME_NAMES := ["Plains", "Forest", "Desert", "Taiga", "Snowfield", "Mountains", "Ocean", "River", "Beach"]
var seed_value := 0
var continent: FastNoiseLite
var temperature: FastNoiseLite
var humidity: FastNoiseLite
var relief: FastNoiseLite
var detail: FastNoiseLite
var rivers: FastNoiseLite
var cave_a: FastNoiseLite
var cave_b: FastNoiseLite
var chambers: FastNoiseLite
var ore: FastNoiseLite

func configure(seed_number: int) -> void:
	seed_value = seed_number
	continent = _noise(101, 0.0034, 3)
	temperature = _noise(212, 0.005, 2)
	humidity = _noise(303, 0.006, 2)
	relief = _noise(414, 0.009, 3)
	detail = _noise(515, 0.048, 2)
	rivers = _noise(616, 0.0055, 2)
	cave_a = _noise(717, 0.048, 2)
	cave_b = _noise(818, 0.059, 2)
	chambers = _noise(919, 0.037, 2)
	ore = _noise(1021, 0.12, 2)

func _noise(salt: int, frequency: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = (seed_value ^ (salt * 65537)) & 0x7fffffff
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = frequency
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	n.fractal_gain = 0.52
	return n

func sample_column(x: int, z: int) -> Dictionary:
	var land := continent.get_noise_2d(x, z)
	var warm := temperature.get_noise_2d(x, z)
	var wet := humidity.get_noise_2d(x, z)
	var hill := relief.get_noise_2d(x, z)
	var small := detail.get_noise_2d(x, z)
	var land_weight := smoothstep(-0.31, -0.07, land)
	var mountain_weight := smoothstep(0.10, 0.52, hill)
	var highland := SEA + 8.0 + hill * 8.0 + small * 3.0 + mountain_weight * (30.0 + small * 11.0)
	# Dry regions have quieter dune relief without abrupt biome-dependent height jumps.
	var dryness := smoothstep(0.03, 0.30, warm) * smoothstep(0.05, 0.32, -wet)
	highland = lerpf(highland, SEA + 7.0 + hill * 4.0 + small * 5.0, dryness * (1.0 - mountain_weight))
	var h := lerpf(SEA - 11.0 + small * 3.0, highland, land_weight)
	var river_distance := absf(rivers.get_noise_2d(x, z))
	var river_weight := (1.0 - smoothstep(0.020, 0.20, river_distance)) * land_weight * (1.0 - 0.60 * mountain_weight)
	# River valleys follow the same field over every chunk; high peaks form ravines.
	h = lerpf(h, maxf(SEA - 3.0, h - 27.0), river_weight)
	var y := clampi(roundi(h), 5, HEIGHT - 13)
	var biome := Biome.PLAINS
	if y < SEA - 3 and land < -0.19:
		biome = Biome.OCEAN
	elif y < SEA and river_weight > 0.64:
		biome = Biome.RIVER
	elif y <= SEA + 1:
		biome = Biome.BEACH
	elif y >= 57 or mountain_weight > 0.62:
		biome = Biome.MOUNTAINS
	elif warm < -0.19:
		biome = Biome.SNOWFIELD
	elif warm > 0.055 and wet < -0.13:
		biome = Biome.DESERT
	elif warm < -0.045 and wet > -0.14:
		biome = Biome.TAIGA
	elif wet > 0.055:
		biome = Biome.FOREST
	return {"height": y, "biome": biome, "temp": warm, "river": river_weight}

func _index(x: int, y: int, z: int) -> int:
	return x + y * SIZE + z * SIZE * HEIGHT

func generate_chunk(pos: Vector2i) -> Array[int]:
	var cells: Array[int] = []
	cells.resize(SIZE * HEIGHT * SIZE)
	cells.fill(-1)
	var ox := pos.x * SIZE
	var oz := pos.y * SIZE
	for z in range(SIZE):
		for x in range(SIZE):
			var gx := ox + x
			var gz := oz + z
			var column := sample_column(gx, gz)
			var top: int = column.height
			var biome: int = column.biome
			var skin := 0
			var under := 1
			var depth := 3
			match biome:
				Biome.DESERT, Biome.BEACH:
					skin = Blocks.SAND
					under = Blocks.SAND
					depth = 4
				Biome.OCEAN, Biome.RIVER:
					skin = Blocks.GRAVEL if top < SEA - 4 else Blocks.SAND
					under = skin
				Biome.SNOWFIELD:
					skin = Blocks.SNOW
				Biome.MOUNTAINS:
					skin = Blocks.SNOW if top >= 63 or (top >= 53 and column.temp < 0.0) else 2
					under = 2
				Biome.TAIGA:
					if column.temp < -0.13:
						skin = Blocks.SNOW
			for y in range(top + 1):
				var id := 2
				if y == 0:
					id = Blocks.BEDROCK
				elif y == top:
					id = skin
				elif y >= top - depth:
					id = under
				elif under == Blocks.SAND and y >= top - depth - 3:
					id = Blocks.SANDSTONE
				else:
					# Maintain a solid roof under water. Rare land openings expose caves.
					var roof := 3 if top < SEA else 2
					var can_carve := y > 2 and y < top - roof
					if can_carve:
						var a := cave_a.get_noise_3d(gx, y, gz)
						var b := cave_b.get_noise_3d(gx, y, gz)
						if (absf(a) < 0.085 and absf(b) < 0.115) or chambers.get_noise_3d(gx, y, gz) > 0.40:
							continue
					var mineral := ore.get_noise_3d(gx, y, gz)
					if y < 27 and mineral > 0.52:
						id = Blocks.IRON_ORE
					elif y >= 10 and y < 48 and mineral < -0.52:
						id = Blocks.COPPER_ORE
					elif y < 65 and mineral > 0.45:
						id = Blocks.COAL_ORE
				cells[_index(x, y, z)] = id
			for y in range(top + 1, SEA + 1):
				cells[_index(x, y, z)] = 8

	# Examine nearby world-coordinate tree roots, even outside this chunk.
	# Each chunk independently writes its share of a canopy without seams.
	for gz in range(oz - 3, oz + SIZE + 3):
		for gx in range(ox - 3, ox + SIZE + 3):
			var chance := _roll(gx, gz, 11)
			if chance >= 55:
				continue
			var column := sample_column(gx, gz)
			var biome: int = column.biome
			var density := 0
			var pine := false
			match biome:
				Biome.PLAINS: density = 5
				Biome.FOREST: density = 47
				Biome.TAIGA:
					density = 55
					pine = true
				Biome.SNOWFIELD:
					density = 13
					pine = true
			if chance >= density:
				continue
			var top: int = column.height
			if top <= SEA + 1:
				continue
			_write_tree(cells, pos, gx, top + 1, gz, pine)
	return cells

func _roll(x: int, z: int, salt: int) -> int:
	return int(hash(Vector4i(x, z, seed_value, salt)) & 0x7fffffff) % 1000

func _put(cells: Array[int], pos: Vector2i, x: int, y: int, z: int, id: int, trunk := false) -> void:
	var lx := x - pos.x * SIZE
	var lz := z - pos.y * SIZE
	if lx < 0 or lx >= SIZE or lz < 0 or lz >= SIZE or y < 0 or y >= HEIGHT:
		return
	var index := _index(lx, y, lz)
	if cells[index] == -1 or (trunk and cells[index] in [6, Blocks.PINE_LEAVES]):
		cells[index] = id

func _write_tree(cells: Array[int], pos: Vector2i, x: int, y: int, z: int, pine: bool) -> void:
	var height := (7 if pine else 4) + _roll(x, z, 37) % 3
	var log_id := Blocks.PINE_LOG if pine else 5
	var leaf_id := Blocks.PINE_LEAVES if pine else 6
	for dy in range(height):
		_put(cells, pos, x, y + dy, z, log_id, true)
	if pine:
		for dy in range(2, height + 2):
			var radius := 0 if dy >= height else (2 if dy % 3 == 2 and dy < height - 1 else 1)
			for dx in range(-radius, radius + 1):
				for dz in range(-radius, radius + 1):
					if absi(dx) == radius and absi(dz) == radius and radius == 2:
						continue
					_put(cells, pos, x + dx, y + dy, z + dz, leaf_id)
	else:
		for dy in range(height - 2, height + 2):
			var radius := 1 if dy >= height else 2
			for dx in range(-radius, radius + 1):
				for dz in range(-radius, radius + 1):
					if absi(dx) == radius and absi(dz) == radius and (dy == height + 1 or _roll(x + dx, z + dz, dy + 61) % 3 == 0):
						continue
					_put(cells, pos, x + dx, y + dy, z + dz, leaf_id)

func spawn_column() -> Vector2i:
	# Prefer a safe flat-ish land column near the origin, avoiding oceans.
	for radius in range(0, 321, 8):
		for dx in range(-radius, radius + 1, 8):
			for dz in range(-radius, radius + 1, 8):
				if maxi(absi(dx), absi(dz)) != radius:
					continue
				var column := sample_column(dx, dz)
				if column.height > SEA + 2 and column.height < 58 and column.biome in [Biome.PLAINS, Biome.FOREST, Biome.TAIGA, Biome.SNOWFIELD, Biome.DESERT]:
					return Vector2i(dx, dz)
	return Vector2i.ZERO
