
extends CharacterBody3D

# Movement settings
@export var walk_speed: float = 4.0
@export var sprint_speed: float = 7.0
@export var jump_velocity: float = 4.5
@export var gravity: float = 12.0
@export var rotation_speed: float = 10.0
@export var acceleration: float = 20.0
@export var deceleration: float = 25.0
# Camera settings
@export var mouse_sensitivity: float = 0.003

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var visual: Node3D = $Visual


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:

	# Capture the mouse when the player clicks
	if event is InputEventMouseButton:
		if event.pressed:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	# Release the mouse using Escape
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Camera rotation
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:

			spring_arm.rotate_y(
				-event.relative.x * mouse_sensitivity
			)

			spring_arm.rotation.x -= (
				event.relative.y * mouse_sensitivity
			)

			spring_arm.rotation.x = clamp(
				spring_arm.rotation.x,
				deg_to_rad(-50),
				deg_to_rad(35)
			)


func _physics_process(delta: float) -> void:

	# Apply gravity
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	# Jump
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity

	# Get movement input
	var input_direction := Input.get_vector(
		"move_left",
		"move_right",
		"move_forward",
        "move_back"
	)

	# Calculate movement relative to camera direction
	var camera_basis := spring_arm.global_transform.basis

	var forward := -camera_basis.z
	forward.y = 0.0
	forward = forward.normalized()

	var right := camera_basis.x
	right.y = 0.0
	right = right.normalized()

	var direction := (
		right * input_direction.x
		+ forward * -input_direction.y
	).normalized()

	# Walking and sprinting
	# Walking and sprinting
	var current_speed := walk_speed

	if Input.is_action_pressed("sprint"):
		current_speed = sprint_speed

# Calculate target movement velocity
	var target_velocity := direction * current_speed

# Choose acceleration or deceleration
	var movement_rate := acceleration

	if direction.length() < 0.1:
		movement_rate = deceleration

# Smoothly adjust horizontal velocity
	velocity.x = move_toward(
	velocity.x,
	target_velocity.x,
	movement_rate * delta
)

	velocity.z = move_toward(
	velocity.z,
	target_velocity.z,
	movement_rate * delta
)

	# Rotate the character towards movement direction
	if direction.length() > 0.1:
		var target_angle := atan2(
			-direction.x,
			-direction.z
		)

		visual.rotation.y = lerp_angle(
			visual.rotation.y,
			target_angle,
			rotation_speed * delta
		)

	# Move the character
	move_and_slide()
