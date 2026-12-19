extends RefCounted
## Original small procedural textures for the additional natural blocks.
const SAND := 10
const SNOW := 11
const GRAVEL := 12
const SANDSTONE := 13
const PINE_LOG := 14
const PINE_LEAVES := 15
const COAL_ORE := 16
const IRON_ORE := 17
const COPPER_ORE := 18
const BEDROCK := 19
const NAMES := ["Песок", "Снег", "Гравий", "Песчаник", "Хвойное бревно", "Хвоя", "Угольная руда", "Железная руда", "Медная руда", "Коренная порода"]
static var cache := {}

static func texture(id: int, face := 2) -> Texture2D:
	var key := Vector2i(id, face)
	if cache.has(key):
		return cache[key]
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 71539 + id * 1349 + face * 17
	for y in range(16):
		for x in range(16):
			var shade := rng.randf_range(-0.10, 0.10)
			var block_noise := 0.03 * sin(float(x * 3 + y * 7))
			var c := Color("a6aaa1")
			match id:
				SAND:
					c = Color("d6bf83")
				SNOW:
					c = Color("e6edf0")
					shade *= 0.40
				GRAVEL:
					c = Color("8c8b83").lerp(Color("5e625f"), float((x / 2 + y / 2) % 2) * 0.35)
				SANDSTONE:
					c = Color("bda06b") if y in [4, 10, 15] else Color("d5bd8e")
					shade *= 0.55
				PINE_LOG:
					if face in [0, 1]:
						var ring := maxi(absi(x - 7), absi(y - 7))
						c = Color("8a6340") if ring % 3 == 0 else Color("b89460")
					else:
						c = Color("70553b") if x % 4 < 2 else Color("4e4030")
				PINE_LEAVES:
					c = Color("3d7759").lerp(Color("70956b"), rng.randf() * 0.7)
					if rng.randf() < 0.16:
						img.set_pixel(x, y, Color.TRANSPARENT)
						continue
				COAL_ORE, IRON_ORE, COPPER_ORE:
					c = Color("777d7c")
					var vein := ((x * 7 + y * 11 + (x / 3) * 13) % 23) < 5 or (x in [3, 4, 11] and y in [3, 4, 10, 11, 12])
					if vein:
						c = Color("343838") if id == COAL_ORE else (Color("b89576") if id == IRON_ORE else Color("bd7647"))
				BEDROCK:
					c = Color("404645").lerp(Color("777b77"), rng.randf() * 0.65)
			img.set_pixel(x, y, Color(clampf(c.r + shade + block_noise, 0, 1), clampf(c.g + shade + block_noise, 0, 1), clampf(c.b + shade + block_noise, 0, 1), 1))
	var tex := ImageTexture.create_from_image(img)
	cache[key] = tex
	return tex
