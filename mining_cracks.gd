extends RefCounted
## Procedural branching fractures, built once and reused for every target.
const STAGES := 6
static var cache: Array[Texture2D] = []

static func _line(img: Image, a: Vector2i, b: Vector2i, color: Color) -> void:
	var steps := maxi(absi(b.x-a.x), absi(b.y-a.y))
	for i in range(steps+1):
		var p := Vector2i(Vector2(a).lerp(Vector2(b), float(i)/maxi(steps,1)).round())
		if p.x in range(32) and p.y in range(32):
			img.set_pixelv(p,color)

static func textures() -> Array[Texture2D]:
	if not cache.is_empty():
		return cache
	var img := Image.create(32,32,false,Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	var paths := [
		[[15,14],[11,11],[10,6]], [[15,14],[20,12],[24,8],[31,7]],
		[[15,14],[16,20],[12,25],[13,31]], [[11,11],[5,12],[0,9]],
		[[20,12],[25,17],[29,16],[31,20]], [[16,20],[22,23],[22,30]],
		[[10,6],[5,3],[5,0]], [[12,25],[6,23],[0,27]],
		[[25,17],[25,24],[31,28]], [[15,14],[17,8],[19,0]],
		[[5,12],[4,18],[0,20]], [[22,23],[17,26],[16,31]]
	]
	for stage in range(STAGES):
		for i in range(stage*2,stage*2+2):
			var path: Array = paths[i]
			for j in range(path.size()-1):
				var a := Vector2i(path[j][0],path[j][1])
				var b := Vector2i(path[j+1][0],path[j+1][1])
				_line(img,a+Vector2i(0,1),b+Vector2i(0,1),Color(0.93,0.83,0.64,0.4))
				_line(img,a,b,Color(0.06,0.04,0.03,0.87))
		cache.append(ImageTexture.create_from_image(img.duplicate()))
	return cache

static func build() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "MiningFractures"
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 1.014
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;
uniform sampler2D fractures : source_color, filter_nearest;
varying vec3 local_position;
void vertex() {
	local_position = VERTEX / 1.014;
}
void fragment() {
	vec3 a = abs(local_position);
	vec2 face = a.x > a.y && a.x > a.z ? local_position.zy : (a.y > a.z ? local_position.xz : local_position.xy);
	vec4 color = texture(fractures, vec2(face.x, -face.y) + vec2(0.5));
	ALBEDO = color.rgb;
	ALPHA = color.a;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("fractures",textures()[0])
	node.material_override = material
	node.hide()
	return node
