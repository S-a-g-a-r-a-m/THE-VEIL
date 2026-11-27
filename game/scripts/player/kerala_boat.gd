@tool
extends Node3D

@export var water_level: float = -1.2
@export var wind_strength: float = 1.25
@export var max_row_speed: float = 11.0
@export var row_acceleration: float = 7.5
@export var water_drag: float = 1.8
@export var turn_speed: float = 1.45
@export var swim_speed: float = 6.5
@export var walk_speed: float = 5.5
@export var use_animation_player: bool = true

# Souls-like Combat Stats
@export var max_hp: float = 100.0
@export var max_stamina: float = 100.0
@export var stamina_regen_rate: float = 28.0

var hp: float = 100.0
var stamina: float = 100.0
var _stamina_regen_delay: float = 0.0

var _time: float = 0.0
var _row_cycle: float = 0.0
var _current_speed: float = 0.0
var _steer_input: float = 0.0
var _throttle_input: float = 0.0
var _is_out_of_boat: bool = false
var _is_on_land: bool = false

# Combat State Machine
enum CombatState { FREE, ATTACK_1, ATTACK_2, HEAVY_ATTACK, DODGE, BLOCK, STAGGER, DEAD }
var _combat_state: int = CombatState.FREE
var _combat_timer: float = 0.0
var _combo_queued: bool = false
var _hit_dealt_this_swing: bool = false
var _iframe_timer: float = 0.0
var _parry_window_timer: float = 0.0
var _dodge_dir: Vector3 = Vector3.ZERO
var _locked_target: Node3D = null
var _status_flash_timer: float = 0.0
var _status_flash_text: String = ""

# Camera look state
var _cam_yaw: float = 0.0
var _cam_pitch: float = -0.22
var _cam_distance: float = 6.8

# Hierarchy references
var _hull_node: Node3D
var _character_root: Node3D
var _torso: Node3D
var _head: Node3D
var _arm_l: Node3D
var _forearm_l: Node3D
var _arm_r: Node3D
var _forearm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _oar_pivot: Node3D
var _player_sword: Node3D
var _player_shield: Node3D
var _anim_player: AnimationPlayer
var _cam_pivot: Node3D
var _camera: Camera3D
var _hud_label: Label
var _hp_bar: ProgressBar
var _stamina_bar: ProgressBar
var _banner_label: Label
var _terrain: Terrain3D


func _ready() -> void:
	hp = max_hp
	stamina = max_stamina
	_cache_nodes()
	if not Engine.is_editor_hint():
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		_setup_runtime_camera_and_hud()
		if get_parent() and get_parent().has_node("Terrain3D"):
			_terrain = get_parent().get_node("Terrain3D")
		if _anim_player and use_animation_player:
			_anim_player.play("idle")


func _cache_nodes() -> void:
	_hull_node = get_node_or_null("BoatHull")
	_character_root = get_node_or_null("Boatman")
	_anim_player = get_node_or_null("AnimationPlayer")
	if _character_root:
		var skel := _character_root.get_node_or_null("BoatmanRig/Skeleton3D")
		if skel:
			_player_sword = skel.get_node_or_null("HandR_Attachment/PlayerSword")
			_player_shield = skel.get_node_or_null("HandL_Attachment/PlayerShield")
	_oar_pivot = get_node_or_null("OarPivot")


func is_combat_active() -> bool:
	return _is_out_of_boat and _is_on_land and _combat_state != CombatState.DEAD


func get_combat_target_position() -> Vector3:
	if _character_root:
		return _character_root.global_position
	return global_position


func _set_weapons_visible(vis: bool) -> void:
	if _player_sword:
		_player_sword.visible = vis
	if _player_shield:
		_player_shield.visible = vis


func _setup_runtime_camera_and_hud() -> void:
	_cam_pivot = Node3D.new()
	_cam_pivot.name = "CameraPivot"
	_cam_pivot.position = Vector3(0.0, 1.5, 0.0)
	add_child(_cam_pivot)

	_camera = Camera3D.new()
	_camera.name = "GameCamera"
	_camera.current = true
	_camera.far = 2000.0
	_cam_pivot.add_child(_camera)
	_update_camera_transform()

	var canvas := CanvasLayer.new()
	canvas.name = "HUD"
	add_child(canvas)

	# Top-left Controls & Souls-like HP / Stamina Bars
	var panel := PanelContainer.new()
	panel.position = Vector2(18, 18)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.03, 0.05, 0.78)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", style)
	canvas.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	# HP Bar
	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(280, 16)
	_hp_bar.max_value = max_hp
	_hp_bar.value = hp
	_hp_bar.show_percentage = false
	var hp_bg := StyleBoxFlat.new()
	hp_bg.bg_color = Color(0.18, 0.05, 0.05, 0.9)
	var hp_fill := StyleBoxFlat.new()
	hp_fill.bg_color = Color(0.78, 0.12, 0.10, 1.0)
	_hp_bar.add_theme_stylebox_override("background", hp_bg)
	_hp_bar.add_theme_stylebox_override("fill", hp_fill)
	vbox.add_child(_hp_bar)

	# Stamina Bar
	_stamina_bar = ProgressBar.new()
	_stamina_bar.custom_minimum_size = Vector2(240, 12)
	_stamina_bar.max_value = max_stamina
	_stamina_bar.value = stamina
	_stamina_bar.show_percentage = false
	var st_bg := StyleBoxFlat.new()
	st_bg.bg_color = Color(0.06, 0.12, 0.06, 0.9)
	var st_fill := StyleBoxFlat.new()
	st_fill.bg_color = Color(0.22, 0.68, 0.28, 1.0)
	_stamina_bar.add_theme_stylebox_override("background", st_bg)
	_stamina_bar.add_theme_stylebox_override("fill", st_fill)
	vbox.add_child(_stamina_bar)

	_hud_label = Label.new()
	_hud_label.add_theme_color_override("font_color", Color(0.92, 0.88, 0.86))
	_hud_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(_hud_label)

	# Center-top Combat Banner (Parry / Lock-On / Death)
	_banner_label = Label.new()
	_banner_label.anchor_left = 0.5
	_banner_label.anchor_right = 0.5
	_banner_label.offset_left = -220
	_banner_label.offset_right = 220
	_banner_label.offset_top = 48
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.add_theme_color_override("font_color", Color(1.0, 0.28, 0.20))
	_banner_label.add_theme_font_size_override("font_size", 24)
	_banner_label.visible = false
	canvas.add_child(_banner_label)

	_update_hud_text()


func _show_banner(txt: String, duration: float = 1.2) -> void:
	_status_flash_text = txt
	_status_flash_timer = duration
	if _banner_label:
		_banner_label.text = txt
		_banner_label.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return

	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		if not _locked_target:
			_cam_yaw -= event.relative.x * 0.003
		_cam_pitch = clampf(_cam_pitch - event.relative.y * 0.003, -1.25, 0.65)
		_update_camera_transform()

	elif event is InputEventMouseButton and event.pressed:
		if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			return

		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cam_distance = clampf(_cam_distance - 0.6, 2.5, 18.0)
			_update_camera_transform()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cam_distance = clampf(_cam_distance + 0.6, 2.5, 18.0)
			_update_camera_transform()
		elif event.button_index == MOUSE_BUTTON_LEFT and is_combat_active():
			_try_light_attack()
		elif event.button_index == MOUSE_BUTTON_RIGHT and is_combat_active():
			# Tap right-click opens a 0.26s Kalari Parry window!
			_parry_window_timer = 0.26

	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			else:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		elif event.keycode == KEY_E:
			_toggle_exit_enter_boat()
		elif event.keycode == KEY_F and is_combat_active():
			_try_heavy_attack()
		elif event.keycode == KEY_SPACE and is_combat_active():
			_try_dodge_roll()
		elif event.keycode == KEY_TAB and is_combat_active():
			_toggle_lock_on()


func _toggle_lock_on() -> void:
	if _locked_target and is_instance_valid(_locked_target):
		_locked_target = null
		return
	var best: Node3D = null
	var best_dist: float = 22.0
	var my_pos := get_combat_target_position()
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Node3D and e.get("state") != 6: # not DEAD
			var d := my_pos.distance_to(e.global_position)
			if d < best_dist:
				best_dist = d
				best = e
	_locked_target = best


func _toggle_exit_enter_boat() -> void:
	if _combat_state == CombatState.DEAD:
		return
	_is_out_of_boat = not _is_out_of_boat
	if not _is_out_of_boat and _character_root:
		_is_on_land = false
		_locked_target = null
		_combat_state = CombatState.FREE
		_set_weapons_visible(false)
		_character_root.position = Vector3(0.0, 0.0, -1.85)
		_character_root.rotation = Vector3.ZERO
		if _oar_pivot:
			_oar_pivot.visible = true
		if _anim_player and use_animation_player:
			_anim_player.play("idle", 0.25)
			_anim_player.speed_scale = 1.0
	elif _is_out_of_boat and _character_root:
		var step_out_world: Vector3 = global_position + global_transform.basis.x * 1.5
		var ground_h: float = _get_ground_or_jetty_height(step_out_world)
		if ground_h >= water_level - 0.35:
			_is_on_land = true
			_set_weapons_visible(true)
			_character_root.global_position = Vector3(step_out_world.x, ground_h + 0.02, step_out_world.z)
			_character_root.rotation = Vector3.ZERO
			if _anim_player and use_animation_player:
				_anim_player.play("combat_idle", 0.25)
		else:
			_is_on_land = false
			_set_weapons_visible(false)
			_character_root.global_position = Vector3(step_out_world.x, water_level - 0.25, step_out_world.z)
			if _anim_player and use_animation_player:
				_anim_player.play("swim", 0.25)
		if _oar_pivot:
			_oar_pivot.visible = false
	_update_hud_text()


func _get_ground_or_jetty_height(world_pos: Vector3) -> float:
	var h: float = -14.0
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


func _update_camera_transform() -> void:
	if not _cam_pivot or not _camera:
		return
	var target_offset := Vector3(0.0, 1.35, -0.5)
	if _is_out_of_boat and _character_root:
		var head_offset := Vector3(0.0, 0.95 if _is_on_land else 0.45, 0.0)
		target_offset = _character_root.position + head_offset
	_cam_pivot.position = _cam_pivot.position.lerp(target_offset, 0.25)

	if _locked_target and is_instance_valid(_locked_target) and _locked_target.get("state") != 6:
		var to_e := _locked_target.global_position - (_cam_pivot.global_position)
		if to_e.length_squared() > 0.1:
			var desired_yaw := atan2(-to_e.x, -to_e.z) - global_rotation.y
			_cam_yaw = lerp_angle(_cam_yaw, desired_yaw, 0.14)
	else:
		_locked_target = null

	_cam_pivot.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)
	_camera.position = Vector3(0.0, 0.0, _cam_distance)


func _update_hud_text() -> void:
	if _hp_bar:
		_hp_bar.value = hp
	if _stamina_bar:
		_stamina_bar.value = stamina
	if not _hud_label:
		return
	if not _is_out_of_boat:
		_hud_label.text = "KERALA BACKWATERS — VALLAM ROWING MODE\n[W / S] Row   [A / D] Steer   [Shift] Sprint   [E] Disembark / Dive\n[Mouse / Wheel] Camera   [Esc] Mouse Cursor"
	elif _is_on_land:
		var lock_txt := "LOCKED ON" if _locked_target else "Off"
		_hud_label.text = "KALARIPAYATTU COMBAT MODE (Lock-On [Tab]: %s)\n[LMB] Light Combo   [F] Heavy Cleave   [Hold RMB] Block / [Tap RMB] Parry\n[Space] Dodge Roll (i-frames)   [WASD + Shift] Move   [E] Board Boat" % lock_txt
	else:
		var depth_m: float = maxf(0.0, water_level - (_character_root.global_position.y if _character_root else water_level))
		_hud_label.text = "DEEP CANAL SWIM & DIVE (Depth: %.1f m)\n[W/A/S/D] Swim (Swim to Shore/Steps to Draw Sword & Fight!)   [Space/Ctrl] Up/Down   [E] Board" % depth_m


# --- SOULS-LIKE COMBAT ACTIONS ---
func _consume_stamina(cost: float) -> bool:
	if stamina < cost:
		return false
	stamina = maxf(0.0, stamina - cost)
	_stamina_regen_delay = 0.85
	return true


func _try_light_attack() -> void:
	if _combat_state == CombatState.FREE or _combat_state == CombatState.BLOCK:
		if not _consume_stamina(18.0):
			return
		_combat_state = CombatState.ATTACK_1
		_combat_timer = 0.52
		_combo_queued = false
		_hit_dealt_this_swing = false
		if _anim_player:
			_anim_player.play("attack_1", 0.08)
			_anim_player.speed_scale = 1.0
	elif _combat_state == CombatState.ATTACK_1:
		_combo_queued = true


func _try_heavy_attack() -> void:
	if _combat_state == CombatState.FREE or _combat_state == CombatState.BLOCK:
		if not _consume_stamina(34.0):
			return
		_combat_state = CombatState.HEAVY_ATTACK
		_combat_timer = 0.80
		_hit_dealt_this_swing = false
		if _anim_player:
			_anim_player.play("heavy_attack", 0.10)
			_anim_player.speed_scale = 1.0


func _try_dodge_roll() -> void:
	if _combat_state == CombatState.DEAD or _combat_state == CombatState.DODGE:
		return
	if not _consume_stamina(24.0):
		return
	_combat_state = CombatState.DODGE
	_combat_timer = 0.48
	_iframe_timer = 0.38

	var cam_basis: Basis = _cam_pivot.global_transform.basis if _cam_pivot else global_transform.basis
	var flat_fwd := Vector3(-cam_basis.z.x, 0.0, -cam_basis.z.z).normalized()
	var flat_right := Vector3(cam_basis.x.x, 0.0, cam_basis.x.z).normalized()
	var fwd_in := (1.0 if Input.is_key_pressed(KEY_W) else 0.0) - (1.0 if Input.is_key_pressed(KEY_S) else 0.0)
	var side_in := (1.0 if Input.is_key_pressed(KEY_D) else 0.0) - (1.0 if Input.is_key_pressed(KEY_A) else 0.0)
	var dir := flat_fwd * fwd_in + flat_right * side_in
	if dir.length_squared() < 0.01:
		dir = _character_root.global_transform.basis.z
		dir.y = 0.0
	_dodge_dir = dir.normalized()
	if _anim_player:
		_anim_player.play("dodge_roll", 0.06)
		_anim_player.speed_scale = 1.0


func _deal_player_melee_damage(damage: float, reach: float, heavy: bool) -> void:
	if not _character_root:
		return
	var my_pos := _character_root.global_position
	var my_fwd := _character_root.global_transform.basis.z
	my_fwd.y = 0.0
	my_fwd = my_fwd.normalized()

	for e in get_tree().get_nodes_in_group("enemies"):
		if not (e is Node3D) or e.get("state") == 6:
			continue
		var enemy_node: Node3D = e as Node3D
		var to_e: Vector3 = enemy_node.global_position - my_pos
		to_e.y = 0.0
		var d: float = to_e.length()
		if d <= reach:
			var dot_f := my_fwd.dot(to_e.normalized()) if d > 0.05 else 1.0
			if dot_f > 0.15 or d < 1.2:
				if e.has_method("take_damage"):
					e.take_damage(damage, my_pos, heavy)


func receive_enemy_hit(damage: float, attacker_pos: Vector3, attacker_node: Node3D) -> void:
	if not is_combat_active() or _iframe_timer > 0.0:
		return

	# Check Kalari Parry first!
	if _parry_window_timer > 0.0 or (_combat_state == CombatState.BLOCK and _parry_window_timer > 0.0):
		_show_banner("KALARI PARRY!", 1.0)
		if attacker_node and attacker_node.has_method("apply_parry_stagger"):
			attacker_node.apply_parry_stagger()
		return

	# Check Shield Block
	if _combat_state == CombatState.BLOCK and stamina > 10.0:
		stamina = maxf(0.0, stamina - 18.0)
		_stamina_regen_delay = 0.9
		hp = maxf(0.0, hp - damage * 0.25)
		_show_banner("BLOCKED", 0.6)
	else:
		hp = maxf(0.0, hp - damage)
		if hp <= 0.0:
			_combat_state = CombatState.DEAD
			_combat_timer = 2.2
			_show_banner("YOU FELL IN THE BACKWATERS...", 2.2)
		else:
			_combat_state = CombatState.STAGGER
			_combat_timer = 0.35
			if _anim_player:
				_anim_player.play("hit_stagger", 0.05)

	_update_hud_text()


func _process(delta: float) -> void:
	_time += delta
	if not _character_root or not _torso:
		_cache_nodes()

	if Engine.is_editor_hint():
		var w_freq: float = _time * 2.2 * wind_strength
		var bob_y: float = sin(w_freq) * 0.045 + cos(w_freq * 1.6) * 0.02
		var pitch: float = sin(w_freq * 0.9 + 0.6) * 0.02 * wind_strength
		var roll: float = cos(w_freq * 1.35) * 0.035 * wind_strength
		position.y = water_level + 0.08 + bob_y
		rotation.x = pitch
		rotation.z = roll
		if not (_anim_player and _anim_player.is_playing()):
			_row_cycle += delta * 2.6
			_animate_rowing_fallback(1.0, 0.0)
		return

	# Banner & i-frame timers
	if _status_flash_timer > 0.0:
		_status_flash_timer -= delta
		if _status_flash_timer <= 0.0 and _banner_label:
			_banner_label.visible = false
	if _iframe_timer > 0.0:
		_iframe_timer -= delta
	if _parry_window_timer > 0.0:
		_parry_window_timer -= delta

	# Stamina regeneration
	if _stamina_regen_delay > 0.0:
		_stamina_regen_delay -= delta
	elif _combat_state != CombatState.BLOCK:
		stamina = minf(max_stamina, stamina + stamina_regen_rate * delta)

	# --- RUNTIME PLAYABLE GAME CONTROLS ---
	var fwd_in: float = 0.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		fwd_in += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		fwd_in -= 1.0

	var turn_in: float = 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		turn_in += 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		turn_in -= 1.0

	var sprint: float = 1.45 if Input.is_key_pressed(KEY_SHIFT) else 1.0

	if not _is_out_of_boat:
		_throttle_input = lerpf(_throttle_input, fwd_in * sprint, delta * 5.0)
		_steer_input = lerpf(_steer_input, turn_in, delta * 6.0)

		var row_effort: float = clampf(absf(_throttle_input) + absf(_steer_input) * 0.6, 0.0, 1.5)
		if row_effort > 0.05:
			var cycle_dir: float = -1.0 if _throttle_input < -0.05 else 1.0
			_row_cycle += delta * (3.2 + row_effort * 2.4) * cycle_dir
		else:
			_row_cycle += delta * 1.1

		var stroke_boost: float = 1.0 + 0.25 * maxf(0.0, sin(_row_cycle))
		_current_speed += _throttle_input * row_acceleration * stroke_boost * delta
		_current_speed = move_toward(_current_speed, 0.0, water_drag * delta)
		_current_speed = clampf(_current_speed, -max_row_speed * 0.5, max_row_speed * sprint)

		var turn_factor: float = clampf(absf(_current_speed) / 3.5, 0.45, 1.2)
		var reverse_sign: float = -1.0 if _current_speed < -0.5 else 1.0
		rotation.y += _steer_input * turn_speed * turn_factor * reverse_sign * delta

		var forward_dir: Vector3 = global_transform.basis.z.normalized()
		forward_dir.y = 0.0
		var next_pos: Vector3 = global_position + forward_dir * (_current_speed * delta)

		if _terrain and _terrain.data:
			var bed_h: float = _terrain.data.get_height(next_pos)
			if not is_nan(bed_h) and bed_h > water_level - 0.18:
				_current_speed *= -0.25
			else:
				global_position.x = next_pos.x
				global_position.z = next_pos.z
		else:
			global_position.x = next_pos.x
			global_position.z = next_pos.z

		var w_freq: float = _time * 2.2 * wind_strength
		var bob_y: float = sin(w_freq) * 0.045 + cos(w_freq * 1.6) * 0.02
		var row_bob: float = sin(_row_cycle) * 0.025 * absf(_throttle_input)
		global_position.y = water_level + 0.08 + bob_y + row_bob

		var wave_pitch: float = sin(w_freq * 0.9 + 0.6) * 0.02 * wind_strength
		var stroke_pitch: float = -sin(_row_cycle) * 0.035 * _throttle_input
		var turn_roll: float = -_steer_input * 0.06 * clampf(absf(_current_speed) / max_row_speed, 0.2, 1.0)
		var wave_roll: float = cos(w_freq * 1.35) * 0.035 * wind_strength

		rotation.x = lerpf(rotation.x, wave_pitch + stroke_pitch, delta * 8.0)
		rotation.z = lerpf(rotation.z, wave_roll + turn_roll, delta * 8.0)

		if _anim_player and use_animation_player:
			if row_effort > 0.08:
				if _anim_player.current_animation != "row":
					_anim_player.play("row", 0.2)
				var play_speed: float = (0.85 + row_effort * 0.65) * (-1.0 if _throttle_input < -0.05 else 1.0)
				_anim_player.speed_scale = play_speed
			else:
				if _anim_player.current_animation != "idle":
					_anim_player.play("idle", 0.35)
				_anim_player.speed_scale = 1.0
		else:
			_animate_rowing_fallback(row_effort, _steer_input)
	else:
		var w_freq: float = _time * 2.2 * wind_strength
		var bob_y: float = sin(w_freq) * 0.045 + cos(w_freq * 1.6) * 0.02
		global_position.y = water_level + 0.08 + bob_y
		rotation.x = lerpf(rotation.x, sin(w_freq * 0.9 + 0.6) * 0.02 * wind_strength, delta * 5.0)
		rotation.z = lerpf(rotation.z, cos(w_freq * 1.35) * 0.035 * wind_strength, delta * 5.0)

		_update_character_out_of_boat(fwd_in, turn_in, sprint, delta)

	_update_camera_transform()
	_update_hud_text()


func _animate_rowing_fallback(effort: float, steer: float) -> void:
	if not _torso or not _oar_pivot:
		return
	var active: float = clampf(effort, 0.15, 1.4)
	var s: float = sin(_row_cycle)
	var c: float = cos(_row_cycle)

	_torso.rotation = Vector3(0.05 + s * 0.26 * active, -0.18 + c * 0.10 * active + steer * 0.15, -c * 0.04 * active)
	if _head:
		_head.rotation = Vector3(-_torso.rotation.x * 0.65, -_torso.rotation.y * 0.5 + steer * 0.2, 0.0)
	if _arm_r and _forearm_r:
		_arm_r.rotation = Vector3(1.15 + s * 0.34 * active, -0.10, -0.22 - c * 0.08 * active)
		_forearm_r.rotation = Vector3(0.45 + maxf(0.0, -s) * 0.45 * active, 0.0, 0.12)
	if _arm_l and _forearm_l:
		_arm_l.rotation = Vector3(1.02 + s * 0.32 * active, -0.45, -0.52 - c * 0.06 * active)
		_forearm_l.rotation = Vector3(0.38 + maxf(0.0, -s) * 0.40 * active, 0.0, -0.18)
	if _leg_l and _leg_r:
		_leg_l.rotation = Vector3(1.32 + s * 0.06 * active, -0.12, 0.0)
		_leg_r.rotation = Vector3(1.32 + s * 0.06 * active, 0.12, 0.0)
	_oar_pivot.rotation = Vector3(-0.05 - s * 0.42 * active, steer * 0.2 + c * 0.10 * active, -0.35 - maxf(0.0, -c) * 0.18 * active)


func _update_character_out_of_boat(fwd_in: float, turn_in: float, sprint: float, delta: float) -> void:
	if not _character_root or not _torso:
		return

	var vert_in: float = 0.0
	if Input.is_key_pressed(KEY_SPACE):
		vert_in += 1.0
	if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_C):
		vert_in -= 1.0

	var cam_basis: Basis = _cam_pivot.global_transform.basis if _cam_pivot else global_transform.basis
	var cam_fwd: Vector3 = -cam_basis.z
	var cam_right: Vector3 = cam_basis.x

	var char_world: Vector3 = _character_root.global_position
	var ground_h: float = _get_ground_or_jetty_height(char_world)

	if _is_on_land:
		if ground_h < water_level - 0.65 and _combat_state == CombatState.FREE:
			_is_on_land = false
			_locked_target = null
			_set_weapons_visible(false)
	else:
		if ground_h >= water_level - 0.45 and char_world.y >= water_level - 0.85 and vert_in >= 0.0:
			_is_on_land = true
			_combat_state = CombatState.FREE
			_set_weapons_visible(true)

	if _is_on_land:
		# --- ON LAND: SOULS-LIKE KALARIPAYATTU COMBAT & EXPLORATION ---
		_combat_timer -= delta

		if _combat_state == CombatState.DEAD:
			if _combat_timer <= 0.0:
				# Respawn back in the boat with full HP & Stamina
				hp = max_hp
				stamina = max_stamina
				_combat_state = CombatState.FREE
				_toggle_exit_enter_boat()
			return

		elif _combat_state == CombatState.ATTACK_1:
			if not _hit_dealt_this_swing and _combat_timer <= 0.34 and _combat_timer >= 0.16:
				_hit_dealt_this_swing = true
				_deal_player_melee_damage(28.0, 2.7, false)
			if _combat_timer <= 0.0:
				if _combo_queued and _consume_stamina(18.0):
					_combat_state = CombatState.ATTACK_2
					_combat_timer = 0.52
					_combo_queued = false
					_hit_dealt_this_swing = false
					if _anim_player:
						_anim_player.play("attack_2", 0.06)
				else:
					_combat_state = CombatState.FREE
			return

		elif _combat_state == CombatState.ATTACK_2:
			if not _hit_dealt_this_swing and _combat_timer <= 0.34 and _combat_timer >= 0.16:
				_hit_dealt_this_swing = true
				_deal_player_melee_damage(34.0, 2.8, false)
			if _combat_timer <= 0.0:
				_combat_state = CombatState.FREE
			return

		elif _combat_state == CombatState.HEAVY_ATTACK:
			# Lunge forward on heavy cleave
			if _combat_timer > 0.32 and _combat_timer < 0.56:
				var lunge_dir := _character_root.global_transform.basis.z
				lunge_dir.y = 0.0
				var np := char_world + lunge_dir.normalized() * 4.5 * delta
				var ngh := _get_ground_or_jetty_height(np)
				if ngh >= water_level - 0.35:
					np.y = ngh + 0.02
					_character_root.global_position = np
			if not _hit_dealt_this_swing and _combat_timer <= 0.44 and _combat_timer >= 0.24:
				_hit_dealt_this_swing = true
				_deal_player_melee_damage(54.0, 3.1, true)
			if _combat_timer <= 0.0:
				_combat_state = CombatState.FREE
			return

		elif _combat_state == CombatState.DODGE:
			var np := char_world + _dodge_dir * 9.5 * delta
			var ngh := _get_ground_or_jetty_height(np)
			if ngh >= water_level - 0.35:
				np.y = ngh + 0.02
				_character_root.global_position = np
			if _combat_timer <= 0.0:
				_combat_state = CombatState.FREE
			return

		elif _combat_state == CombatState.STAGGER:
			if _combat_timer <= 0.0:
				_combat_state = CombatState.FREE
			return

		# Check Block input (Hold Right Mouse Button)
		var is_blocking := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED
		_combat_state = CombatState.BLOCK if is_blocking else CombatState.FREE

		var flat_fwd: Vector3 = Vector3(cam_fwd.x, 0.0, cam_fwd.z).normalized()
		var flat_right: Vector3 = Vector3(cam_right.x, 0.0, cam_right.z).normalized()
		var move_xz: Vector3 = (flat_fwd * fwd_in - flat_right * turn_in)
		if move_xz.length_squared() > 0.01:
			move_xz = move_xz.normalized()

		var move_spd: float = (walk_speed * 0.55) if is_blocking else (walk_speed * sprint)
		var next_world: Vector3 = char_world + move_xz * (move_spd * delta)
		var next_ground_h: float = _get_ground_or_jetty_height(next_world)
		next_world.y = lerpf(char_world.y, next_ground_h + 0.02, clampf(delta * 14.0, 0.0, 1.0))
		_character_root.global_position = next_world

		# Face locked-on enemy if locked on, otherwise face walking direction
		if _locked_target and is_instance_valid(_locked_target):
			var to_e := _locked_target.global_position - _character_root.global_position
			to_e.y = 0.0
			if to_e.length_squared() > 0.01:
				var local_yaw: float = atan2(to_e.x, to_e.z) - global_rotation.y
				_character_root.rotation.y = lerp_angle(_character_root.rotation.y, local_yaw, delta * 12.0)
		elif move_xz.length_squared() > 0.01:
			var target_world_yaw: float = atan2(move_xz.x, move_xz.z)
			var local_yaw: float = target_world_yaw - global_rotation.y
			_character_root.rotation.y = lerp_angle(_character_root.rotation.y, local_yaw, delta * 10.0)
		_character_root.rotation.x = lerpf(_character_root.rotation.x, 0.0, delta * 10.0)
		_character_root.rotation.z = lerpf(_character_root.rotation.z, 0.0, delta * 10.0)

		if _anim_player and use_animation_player:
			if is_blocking:
				if _anim_player.current_animation != "block":
					_anim_player.play("block", 0.12)
				_anim_player.speed_scale = 1.0
			elif move_xz.length_squared() > 0.02:
				if _anim_player.current_animation != "walk":
					_anim_player.play("walk", 0.2)
				_anim_player.speed_scale = 0.95 + move_xz.length() * 0.45 * sprint
			else:
				var idle_anim := "combat_idle" if _locked_target else "combat_idle"
				if _anim_player.current_animation != idle_anim:
					_anim_player.play(idle_anim, 0.25)
				_anim_player.speed_scale = 1.0
	else:
		# --- IN WATER: HORIZONTAL SWIMMING & DEEP CANAL DIVING ---
		var move_vec: Vector3 = (cam_fwd.normalized() * fwd_in - cam_right.normalized() * turn_in)
		move_vec.y += vert_in * 0.85
		if move_vec.length_squared() > 0.01:
			move_vec = move_vec.normalized()

		var next_world: Vector3 = char_world + move_vec * (swim_speed * sprint * delta)
		var min_y: float = ground_h + 0.45
		next_world.y = clampf(next_world.y, min_y, water_level - 0.12)
		_character_root.global_position = next_world

		if Vector2(move_vec.x, move_vec.z).length_squared() > 0.01:
			var target_world_yaw: float = atan2(move_vec.x, move_vec.z)
			var local_yaw: float = target_world_yaw - global_rotation.y
			_character_root.rotation.y = lerp_angle(_character_root.rotation.y, local_yaw, delta * 7.0)
		var target_pitch: float = clampf(1.28 - move_vec.y * 0.65, 0.55, 1.95)
		_character_root.rotation.x = lerpf(_character_root.rotation.x, target_pitch, delta * 6.0)
		_character_root.rotation.z = lerpf(_character_root.rotation.z, 0.0, delta * 6.0)

		if _anim_player and use_animation_player:
			if _anim_player.current_animation != "swim":
				_anim_player.play("swim", 0.25)
			_anim_player.speed_scale = 0.65 + move_vec.length() * 0.85 * sprint
