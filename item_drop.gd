extends CharacterBody3D

var block_id: int = 0
var mesh_library: MeshLibrary = null
var can_pickup: bool = false
var target_player: Node3D = null
var terrain: Node3D
var resting := false

var mesh_instance: MeshInstance3D = null
var collision_shape: CollisionShape3D = null
var area: Area3D = null

const GRAVITY: float = 14.0
const BASE_MESH_Y: float = 0.15

func _ready() -> void:
	if get_parent().has_method("get_block_id"):
		terrain = get_parent()
		# The chunk mesh has no physics body. Sample the terrain directly.
		collision_mask = 0
	collision_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.25, 0.25, 0.25)
	collision_shape.shape = box
	add_child(collision_shape)

	mesh_instance = MeshInstance3D.new()
	mesh_instance.position.y = BASE_MESH_Y
	var visual_id: int = 1 if block_id == 0 else block_id
	if mesh_library and visual_id in mesh_library.get_item_list():
		mesh_instance.mesh = mesh_library.get_item_mesh(visual_id)
		mesh_instance.scale = Vector3(0.25, 0.25, 0.25)
	add_child(mesh_instance)

	area = Area3D.new()
	var area_col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.5
	area_col.shape = sphere
	area.add_child(area_col)
	area.body_entered.connect(_on_body_entered)
	add_child(area)

	await get_tree().create_timer(0.5).timeout
	can_pickup = true
	for body in area.get_overlapping_bodies():
		_on_body_entered(body)

func apply_central_impulse(impulse: Vector3) -> void:
	velocity = impulse

func _physics_process(delta: float) -> void:
	if target_player != null:
		return

	if terrain:
		_move_on_terrain(delta)
		return
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	velocity.x = move_toward(velocity.x, 0.0, 5.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 5.0 * delta)

	move_and_slide()

func _solid(at: Vector3) -> bool:
	var id: int = terrain.get_block_id(at)
	return id != -1 and id != 8 and id != 7

func _move_on_terrain(delta: float) -> void:
	if resting and _solid(global_position - Vector3.UP * 0.01):
		return
	resting = false
	velocity.y = maxf(velocity.y - GRAVITY * delta, -32.0)
	velocity.x = move_toward(velocity.x, 0.0, 5.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 5.0 * delta)
	var next := global_position
	var horizontal := Vector3(velocity.x, 0, velocity.z) * delta
	if not _solid(next + horizontal):
		next += horizontal
	var steps := maxi(1, ceili(absf(velocity.y * delta) / 0.45))
	for i in range(steps):
		var candidate := next + Vector3.UP * velocity.y * delta / steps
		if _solid(candidate):
			if velocity.y < 0:
				next.y = floorf(candidate.y) + 1.001
				resting = true
			velocity = Vector3.ZERO
			break
		next = candidate
	global_position = next

func _process(delta: float) -> void:
	if is_instance_valid(mesh_instance):
		mesh_instance.rotate_y(delta * 1.5)
		mesh_instance.position.y = BASE_MESH_Y + sin(Time.get_ticks_msec() * 0.003) * 0.05

	if is_instance_valid(target_player):
		if collision_shape and not collision_shape.disabled:
			collision_shape.disabled = true

		var target_pos: Vector3 = target_player.global_position
		if target_player.has_node("Head"):
			target_pos = target_player.get_node("Head").global_position - Vector3(0, 0.4, 0)
		elif target_player is Node3D:
			target_pos = target_player.global_position + Vector3(0, 0.8, 0)

		global_position = global_position.move_toward(target_pos, 12.0 * delta)

		if global_position.distance_to(target_pos) < 0.2:
			if target_player.has_method("add_to_inventory"):
				if target_player.add_to_inventory(block_id):
					queue_free()
				else:
					target_player = null
					resting = false
					if collision_shape:
						collision_shape.disabled = false

func _on_body_entered(body: Node) -> void:
	if not can_pickup:
		return
	if body.has_method("add_to_inventory"):
		target_player = body as Node3D
