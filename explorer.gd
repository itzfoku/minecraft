extends RefCounted

# Local pixel coordinates. Each moving part is a single vertex-colored mesh.
const PETROL := Color("246b73")
const SEAM := Color("194853")
const AMBER := Color("f7a743")
const RUST := Color("be582e")
const LEATHER := Color("603e34")
const GLOVE := Color("382d32")
const INK := Color("192735")
const BRASS := Color("ffcf72")
const SKIN := Color("cf875e")
const HAIR := Color("482e2b")
const CORNERS = [
	[4,5,7,6], [1,0,2,3], [0,4,6,2], [5,1,3,7], [6,7,3,2], [0,1,5,4]
]
const LIGHT = [0.94, 0.69, 0.78, 0.68, 1.0, 0.52]

var torso: Node3D
var head: Node3D
var arms: Array[Node3D] = []
var phase := 0.0
var paint := StandardMaterial3D.new()

func _init() -> void:
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED

func _part(parent: Node3D, title: String, at: Vector3, pieces: Array) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for piece in pieces:
		var center := Vector3(piece[0], piece[1], piece[2])
		var half_size := Vector3(piece[3], piece[4], piece[5]) * 0.5
		var color: Color = piece[6]
		var points := PackedVector3Array()
		for i in range(8):
			points.append(center + half_size * Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1))
		for side in range(6):
			var c: Color = color * LIGHT[side]
			c.a = 1.0
			st.set_color(c)
			for index in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(points[CORNERS[side][index]])
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = st.commit()
	part.material_override = paint
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.position = at
	parent.add_child(part)
	return part

func build_portrait(viewport: SubViewport) -> void:
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 37
	cam.position = Vector3(0, 20, 60)
	viewport.add_child(cam)
	cam.look_at(Vector3(0, 15.5, 0))
	cam.current = true
	var figure := Node3D.new()
	figure.name = "Explorer"
	viewport.add_child(figure)
	figure.rotation.y = -0.28
	for side in [-1, 1]:
		var leg := _part(figure, "LegL" if side < 0 else "LegR", Vector3(side * 2.25, 10, 0), [
			[0,-3.5,0, 4,7,4, Color("36465a")], [0,-5,2, 3,2,0.5, INK],
			[0,-8,0.4, 4.3,3.5,5, LEATHER], [0,-9.5,0.5, 4.4,1,5.2, INK],
			[0,-7,3, 2.4,0.55,0.3, AMBER]
		])
		leg.rotation.x = side * 0.09
	torso = Node3D.new()
	torso.name = "Torso"
	figure.add_child(torso)
	_part(torso, "Jacket", Vector3.ZERO, [
		[0,15,0, 8.5,10,5, PETROL], [0,16,-3.5, 9.4,9,3.6, LEATHER],
		[0,16,2.6, 0.55,8,0.4, SEAM], [0,11,0, 9,1.5,5.5, GLOVE],
		[0,11,2.9, 2,1.4,0.5, BRASS], [-2.8,15.3,2.6, 1.2,8,0.5, LEATHER],
		[2.8,15.3,2.6, 1.2,8,0.5, LEATHER], [2.8,14,3, 1.5,1,0.4, BRASS],
		[0,19.8,0, 9.3,2.7,6.6, RUST], [0,20.6,0, 9.5,1.5,6.9, AMBER],
		[-2.3,17.8,3.2, 2.3,4.4,0.8, AMBER], [-2.3,16.5,3.7, 2.3,0.65,0.3, RUST]
	])
	for side in [-1, 1]:
		var arm := _part(torso, "ArmL" if side < 0 else "ArmR", Vector3(side * 6.1, 19.5, 0), [
			[0,-3,0, 3.6,7.4,4, PETROL], [0,-5.5,0, 3.8,1.1,4.2, SEAM],
			[0,-6.5,0, 3.9,1,4.3, AMBER], [0,-8.6,0, 3.6,3.4,4, GLOVE],
			[0,-8.5,2, 2.6,1.8,0.4, LEATHER], [0,-8,2.3, 1.5,0.45,0.3, BRASS]
		])
		arm.rotation.z = side * 0.12
		arms.append(arm)
	head = Node3D.new()
	head.name = "Head"
	head.position.y = 21.3
	torso.add_child(head)
	var features := [
		[0,4,0, 9,8,8, SKIN], [0,4.7,-2.7, 9.6,8,3.6, HAIR],
		[0,7.3,0, 9.6,2.3,8.7, HAIR], [-3,6,4, 2.5,1.7,0.6, HAIR],
		[0,8.7,0, 10,3.2,9.5, RUST], [0,7.6,0, 10.7,1.6,10, AMBER],
		[0,9.5,0, 10.1,0.8,9.7, LEATHER], [0,9,5, 3.8,3.6,1.1, INK],
		[0,9,5.7, 2.4,2.2,0.5, BRASS], [0,9.3,6, 1.5,1.2,0.2, Color("fff6cb")],
		[0,1.4,4, 1.7,0.45,0.3, Color("8c483b")]
	]
	for side in [-1,1]:
		features.append([side*2,3.55,4, 1.3,1.9,0.42, INK])
		features.append([side*2,4,4.25, 0.6,0.6,0.16, Color.WHITE])
		features.append([side*2,5.25,4, 1.95,0.55,0.4, HAIR])
		features.append([side*4.55,5,0, 0.9,4.2,7.5, HAIR])
		features.append([side*4.8,3,0.9, 1,2.3,2, SKIN])
	_part(head, "Face", Vector3.ZERO, features)

func animate(delta: float, gaze: Vector2) -> void:
	phase += delta
	torso.position.y = sin(phase * 2.3) * 0.16
	head.rotation.y = lerp_angle(head.rotation.y, 0.16 + gaze.x * 0.48, 1.0 - exp(-10.0 * delta))
	head.rotation.x = lerp_angle(head.rotation.x, gaze.y * 0.26, 1.0 - exp(-10.0 * delta))
	arms[0].rotation.x = sin(phase * 2.3) * 0.055 - 0.09
	arms[1].rotation.x = -arms[0].rotation.x * 0.6

func build_hand(pivot: Node3D) -> void:
	var hand := _part(pivot, "Glove", Vector3.ZERO, [
		[0,0,7, 5.6,5.6,9, PETROL], [0,0,4, 5.9,5.9,2.3, SEAM],
		[0,0,2.5, 6,6,1.3, AMBER], [0,0,1.5, 5.7,5.7,1, LEATHER],
		[0,0,-1, 5.2,5.2,4.6, GLOVE], [-2.6,0.5,-1.5, 1.4,2.7,2.6, LEATHER],
		[0,2.6,-0.7, 3.8,0.35,2.8, LEATHER], [0,2.85,-0.4, 2,0.25,0.6, BRASS],
		[-2.85,0,5.8, 0.3,2.2,1.3, SEAM]
	])
	hand.scale = Vector3.ONE * 0.028
