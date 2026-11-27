extends Node3D

@export var max_hp: float = 100.0
@export var move_speed: float = 3.2
@export var aggro_range: float = 18.0
@export var attack_range: float = 2.4
@export var attack_damage: float = 22.0
@export var water_level: float = -1.2

enum State { IDLE, CHASE, WINDUP, ATTACK, RECOVER, STAGGER, DEAD }
var state: int = State.IDLE
var hp: float = 100.0
var _state_timer: float = 0.0
var _hit_dealt_this_swing: bool = false
var _home_pos: Vector3

var _anim_player: AnimationPlayer
var _player_boat: Node3D
var _terrain: Terrain3D
var _hp_bar_fill: MeshInstance3D
var _hp_bar_root: Node3D


func _ready() -> void:
	hp = max_hp
	_home_pos = global_position
	add_to_group("enemies")
	_anim_player = get_node_or_null("AnimationPlayer")
	_hp_bar_root = get_node_or_null("HealthBar3D")
	if _hp_bar_root:
		_hp_bar_fill = _hp_bar_root.get_node_or_null("Fill")
	if get_parent():
		_player_boat = get_parent().get_node_or_null("KeralaBoat")
		_terrain = get_parent().get_node_or_null("Terrain3D")
	if _anim_player:
		_anim_player.play("idle")


func _get_player_world_pos() -> Vector3:
	if not _player_boat:
		return Vector3(9999, 0, 9999)
	if _player_boat.has_method("get_combat_target_position"):
		return _player_boat.get_combat_target_position()
	return _player_boat.global_position


func _is_player_on_land() -> bool:
	if _player_boat and _player_boat.has_method("is_combat_active"):
		return _player_boat.is_combat_active()
	return false


func _get_ground_height(world_pos: Vector3) -> float:
	var h: float = 0.25
	if _terrain and _terrain.data:
		var th: float = _terrain.data.get_height(world_pos)
		if not is_nan(th):
			h = th
	if world_pos.x >= -19.2 and world_pos.x <= -9.5:
		if (world_pos.z >= -13.6 and world_pos.z <= -9.4) or (world_pos.z >= 7.4 and world_pos.z <= 11.6):
			h = maxf(h, 0.40)
		elif world_pos.z >= -4.2 and world_pos.z <= 1.4:
			var step_t: float = clampf((world_pos.x - (-16.0)) / 5.0, 0.0, 1.0)
			h = maxf(h, lerpf(-1.1, 0.25, step_t))
	return h


func _face_target(target_pos: Vector3, delta: float, turn_rate: float = 7.0) -> void:
	var dir := target_pos - global_position
	dir.y = 0.0
	if dir.length_squared() > 0.001:
		var target_yaw := atan2(dir.x, dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, delta * turn_rate)


func _process(delta: float) -> void:
	if state == State.DEAD:
		return

	# Billboard 3D health bar toward active camera
	if _hp_bar_root:
		var cam := get_viewport().get_camera_3d()
		if cam:
			_hp_bar_root.look_at(cam.global_position, Vector3.UP)

	if not _player_boat and get_parent():
		_player_boat = get_parent().get_node_or_null("KeralaBoat")

	var player_active := _is_player_on_land()
	var player_pos := _get_player_world_pos()
	var dist := Vector2(player_pos.x - global_position.x, player_pos.z - global_position.z).length()

	_state_timer -= delta

	match state:
		State.IDLE:
			if player_active and dist <= aggro_range:
				state = State.CHASE
				if _anim_player:
					_anim_player.play("walk", 0.2)
			else:
				if _anim_player and _anim_player.current_animation != "idle":
					_anim_player.play("idle", 0.3)

		State.CHASE:
			if not player_active or dist > aggro_range * 1.45:
				state = State.IDLE
				return
			_face_target(player_pos, delta)
			if dist <= attack_range:
				state = State.WINDUP
				_state_timer = 0.65 # Clear Souls-like telegraph windup!
				_hit_dealt_this_swing = false
				if _anim_player:
					_anim_player.play("windup", 0.15)
			else:
				var move_dir := (player_pos - global_position)
				move_dir.y = 0.0
				if move_dir.length_squared() > 0.01:
					move_dir = move_dir.normalized()
					var next_pos := global_position + move_dir * move_speed * delta
					var gh := _get_ground_height(next_pos)
					if gh >= water_level - 0.25:
						next_pos.y = gh + 0.02
						global_position = next_pos
				if _anim_player and _anim_player.current_animation != "walk":
					_anim_player.play("walk", 0.2)

		State.WINDUP:
			_face_target(player_pos, delta, 4.5)
			if _state_timer <= 0.0:
				state = State.ATTACK
				_state_timer = 0.48
				if _anim_player:
					_anim_player.play("attack", 0.08)

		State.ATTACK:
			# Lunge forward slightly during the active swing
			if _state_timer > 0.22:
				var fwd := global_transform.basis.z.normalized()
				fwd.y = 0.0
				var next_pos := global_position + fwd * 3.8 * delta
				var gh := _get_ground_height(next_pos)
				if gh >= water_level - 0.25:
					next_pos.y = gh + 0.02
					global_position = next_pos

			# Active hit frame window
			if not _hit_dealt_this_swing and _state_timer <= 0.32 and _state_timer >= 0.12:
				if player_active and dist <= attack_range + 0.55:
					_hit_dealt_this_swing = true
					if _player_boat and _player_boat.has_method("receive_enemy_hit"):
						_player_boat.receive_enemy_hit(attack_damage, global_position, self)

			if _state_timer <= 0.0:
				state = State.RECOVER
				_state_timer = 0.75
				if _anim_player:
					_anim_player.play("idle", 0.2)

		State.RECOVER:
			_face_target(player_pos, delta, 3.0)
			if _state_timer <= 0.0:
				state = State.CHASE if (player_active and dist <= aggro_range * 1.2) else State.IDLE

		State.STAGGER:
			if _state_timer <= 0.0:
				state = State.CHASE if player_active else State.IDLE


func take_damage(amount: float, attacker_pos: Vector3, heavy: bool = false) -> void:
	if state == State.DEAD:
		return
	hp = maxf(0.0, hp - amount)
	_update_hp_bar()

	# Knockback away from attacker
	var kb_dir := (global_position - attacker_pos)
	kb_dir.y = 0.0
	if kb_dir.length_squared() > 0.001:
		kb_dir = kb_dir.normalized()
		var kb_pos := global_position + kb_dir * (0.95 if heavy else 0.45)
		var gh := _get_ground_height(kb_pos)
		if gh >= water_level - 0.25:
			kb_pos.y = gh + 0.02
			global_position = kb_pos

	if hp <= 0.0:
		state = State.DEAD
		if _hp_bar_root:
			_hp_bar_root.visible = false
		if _anim_player:
			_anim_player.play("death", 0.12)
	elif heavy or state != State.ATTACK:
		state = State.STAGGER
		_state_timer = 0.65 if heavy else 0.38
		if _anim_player:
			_anim_player.play("stagger", 0.08)


func apply_parry_stagger() -> void:
	if state == State.DEAD:
		return
	state = State.STAGGER
	_state_timer = 1.45
	if _anim_player:
		_anim_player.play("stagger", 0.08)


func _update_hp_bar() -> void:
	if not _hp_bar_fill:
		return
	var ratio: float = clampf(hp / max_hp, 0.0, 1.0)
	_hp_bar_fill.scale.x = maxf(0.001, ratio)
	_hp_bar_fill.position.x = -(1.0 - ratio) * 0.45
