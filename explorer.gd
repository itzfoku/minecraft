extends RefCounted

# Local pixel coordinates. Each moving part is a single vertex-colored mesh.
const CLOTH := Color("687b42")
const SEAM := Color("465431")
const COLLAR := Color("bca05d")
const LEATHER := Color("624830")
const BOOT := Color("33393a")
const INK := Color("25302a")
const SKIN := Color("cb916b")
const SKIN_SHADE := Color("b87d58")
const HAIR := Color("422e28")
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
	figure.rotation.y = -0.26
	# Original field-worker outfit with olive fabric, tan cuffs and charcoal boots.
	for side in [-1, 1]:
		var leg := _part(figure, "LegL" if side < 0 else "LegR", Vector3(side * 2.25, 11, 0), [
			[0,-4,0, 4.25,8,4.6, Color("555b58")],
			[0,-5,2.32, 2.6,3.5,0.12, Color("626b62")],
			[0,-9,0.25, 4.25,4,5.1, BOOT],
			[0,-10.2,0.43, 4.25,0.8,5.4, Color("262b2a")]
		])
		leg.rotation.x = side * 0.05
	torso = Node3D.new()
	torso.name = "Torso"
	figure.add_child(torso)
	_part(torso, "Shirt", Vector3.ZERO, [
		[0,16.25,0, 9.1,10.5,5, CLOTH],
		[0,13.3,2.51, 0.55,4.4,0.08, SEAM],
		[0,20.4,2.53, 5.2,1.6,0.12, COLLAR],
		[0,11.5,0, 9.2,1.2,5.08, LEATHER],
		[0,11.5,2.62, 1.6,1.25,0.25, COLLAR],
		[-2.6,17.6,2.55, 2.6,2.8,0.15, SEAM],
		[-2.6,18.9,2.67, 2.6,0.6,0.12, COLLAR],
		[3.25,15,2.53, 1.1,5.5,0.08, Color("758a50")]
	])
	for side in [-1, 1]:
		var arm := _part(torso, "ArmL" if side < 0 else "ArmR", Vector3(side * 6.5, 20.25, 0), [
			[0,-2.6,0, 3.75,5.2,4, CLOTH],
			[0,-5.12,0, 3.82,1.1,4.1, COLLAR],
			[0,-8.1,0, 3.64,5.6,3.96, SKIN],
			[0,-10.2,2.0, 2.5,0.85,0.08, SKIN_SHADE]
		])
		arm.rotation.z = side * 0.07
		arms.append(arm)
	head = Node3D.new()
	head.name = "Head"
	head.position.y = 21.5
	torso.add_child(head)
	var features := [
		[0,4.5,0, 9,9,8.5, SKIN],
		[0,8.3,0, 9.1,1.5,8.6, HAIR],
		[0,5.9,-3.2, 9.15,5.7,2.3, HAIR],
		[-2.65,7.45,4.29, 3.7,1.6,0.15, HAIR],
		[-3.6,6.1,4.29, 1.8,1.2,0.15, HAIR],
		[1.75,7.9,4.29, 5.4,0.7,0.15, Color("573a2d")],
		[0,2.0,4.3, 2.1,0.65,0.15, Color("875344")],
		[0,3.3,4.36, 1.1,1,0.22, SKIN_SHADE]
	]
	for side in [-1,1]:
		features.append([side*2.1,4.75,4.32, 2.15,1.1,0.12, Color("ebe5ca")])
		features.append([side*2.1-0.2,4.75,4.41, 0.95,1.1,0.08, Color("4b5d39")])
		features.append([side*2.1,5.65,4.33, 2.15,0.48,0.14, HAIR])
		features.append([side*4.49,6.4,0.9, 0.18,3.3,6, HAIR])
		features.append([side*4.48,3.8,0.3, 0.55,1.85,2, SKIN_SHADE])
	_part(head, "Face", Vector3.ZERO, features)

func animate(delta: float, gaze: Vector2) -> void:
	phase += delta
	torso.position.y = sin(phase * 2.3) * 0.16
	head.rotation.y = lerp_angle(head.rotation.y, 0.16 + gaze.x * 0.48, 1.0 - exp(-10.0 * delta))
	head.rotation.x = lerp_angle(head.rotation.x, gaze.y * 0.26, 1.0 - exp(-10.0 * delta))
	arms[0].rotation.x = sin(phase * 2.3) * 0.055 - 0.09
	arms[1].rotation.x = -arms[0].rotation.x * 0.6

func build_hand(pivot: Node3D) -> void:
	# The same olive sleeve, tan cuff and bare hand as the inventory model.
	var hand := _part(pivot, "SleeveAndHand", Vector3.ZERO, [
		[0,0,5.75, 4.1,4.1,6.5, CLOTH],
		[0,0,2.2, 4.16,4.16,1.1, COLLAR],
		[0,0,-0.85, 4,4,5.1, SKIN],
		[0,2.02,-2.1, 2.7,0.08,1.4, SKIN_SHADE],
		[-1.15,2.02,6, 0.55,0.08,4.5, SEAM]
	])
	hand.scale = Vector3.ONE * 0.043
