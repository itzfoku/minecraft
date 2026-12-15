@tool
extends SceneTree

const SCRIPT_PATH: String = "res://player.gd"
const SCENE_PATH: String = "res://player.tscn"
const PLAYER_SCRIPT_CODE: String = """extends CharacterBody3D
@export var speed: float = 5.0
@export var jump_velocity: float = 4.5
@export var mouse_sensitivity: float = 0.003
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
@onready var head: Node3D = $Head
func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotate_x(-event.relative.y * mouse_sensitivity)
		head.rotation.x = clamp(head.rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))
	
	if event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity
	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction: Vector3 = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	
	if direction != Vector3.ZERO:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0, speed)
		velocity.z = move_toward(velocity.z, 0, speed)
	move_and_slide()
"""

func _init() -> void:
	if not FileAccess.file_exists(SCRIPT_PATH):
		var file = FileAccess.open(SCRIPT_PATH, FileAccess.WRITE)
		if file:
			file.store_string(PLAYER_SCRIPT_CODE)
			file.close()
			print("[OK] Создан файл скрипта: ", SCRIPT_PATH)
	var player_script = ResourceLoader.load(SCRIPT_PATH, "Script", ResourceLoader.CACHE_MODE_REUSE)
	var player := CharacterBody3D.new()
	player.name = "Player"
	player.set_script(player_script)
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = Vector3(0.6, 1.8, 0.6)
	collision.shape = box
	collision.position = Vector3(0.0, 0.9, 0.0)
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0.0, 1.6, 0.0)
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	var raycast := RayCast3D.new()
	raycast.name = "RayCast3D"
	raycast.target_position = Vector3(0, 0, -5)
	player.add_child(collision)
	player.add_child(head)
	head.add_child(camera)
	camera.add_child(raycast)
	collision.owner = player
	head.owner = player
	camera.owner = player
	raycast.owner = player
	var packed_scene := PackedScene.new()
	packed_scene.pack(player)
	ResourceSaver.save(packed_scene, SCENE_PATH)
	print("[УСПЕХ] Сцена игрока сгенерирована: res://player.tscn")
	player.free()
	quit() # Обязательно для завершения процесса в терминале
