# Run in Godot headless to import any MoCapAnything output BVH into kerala_boat.tscn & kalari_enemy.tscn:
#   godot --headless --path /home/me/project-coconut -s res://import_bvh_to_godot.gd -- <path_to.bvh> <anim_name>
extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _parse_bvh(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if not f:
		push_error("Cannot open BVH: " + path)
		return {}
	var joints: Array = []
	var stack: Array = []
	var in_motion := false
	var frame_time := 0.033333
	var frames: Array = []

	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line == "":
			continue
		var tokens := line.split(" ", false)
		if not in_motion:
			if tokens[0] == "ROOT" or tokens[0] == "JOINT":
				var jname := tokens[1]
				joints.append({"name": jname, "channels": [], "order": ""})
				stack.append(joints.size() - 1)
			elif tokens[0] == "End":
				stack.append(-1)
			elif tokens[0] == "}":
				if stack.size() > 0:
					stack.pop_back()
			elif tokens[0] == "CHANNELS":
				var j_idx: int = stack.back()
				if j_idx >= 0:
					var count := int(tokens[1])
					var chs := []
					var ord := ""
					for i in range(count):
						var ch := tokens[2 + i]
						chs.append(ch)
						if ch.ends_with("rotation"):
							ord += ch[0]
					joints[j_idx]["channels"] = chs
					joints[j_idx]["order"] = ord
			elif tokens[0] == "MOTION":
				in_motion = true
		else:
			if tokens[0] == "Frames:":
				continue
			elif tokens[0] == "Frame" and tokens[1] == "Time:":
				frame_time = float(tokens[2])
			else:
				var vals := PackedFloat32Array()
				for t in tokens:
					vals.append(float(t))
				frames.append(vals)
	return {"joints": joints, "frame_time": frame_time, "frames": frames}

func _euler_bvh_to_quat(vals: Array[float], order: String) -> Quaternion:
	var q := Quaternion.IDENTITY
	for i in range(order.length()):
		var axis_c := order[i]
		var rad := deg_to_rad(vals[i])
		var dq := Quaternion.IDENTITY
		if axis_c == "X": dq = Quaternion(Vector3.RIGHT, rad)
		elif axis_c == "Y": dq = Quaternion(Vector3.UP, rad)
		elif axis_c == "Z": dq = Quaternion(Vector3.BACK, rad)
		q = q * dq
	return q.normalized()

func _bake_bvh_into_scene(scene_path: String, skel_rel_path: String, bvh_data: Dictionary, anim_name: String) -> void:
	var ps: PackedScene = load(scene_path)
	var root := ps.instantiate()
	var skel: Skeleton3D = root.get_node(skel_rel_path)
	var ap: AnimationPlayer = root.get_node("AnimationPlayer")
	var lib: AnimationLibrary = ap.get_animation_library("")

	var frames: Array = bvh_data["frames"]
	var dt: float = bvh_data["frame_time"]
	var anim := Animation.new()
	anim.length = maxf(0.1, float(frames.size() - 1) * dt)
	anim.loop_mode = Animation.LOOP_NONE

	var joints: Array = bvh_data["joints"]
	var col_offset := 0
	for j in joints:
		var chs: Array = j["channels"]
		var jname: String = j["name"]
		var b_idx := skel.find_bone(jname)
		var rot_chs := []
		for k in range(chs.size()):
			if chs[k].ends_with("rotation"):
				rot_chs.append(col_offset + k)
		if b_idx >= 0 and rot_chs.size() == 3:
			var rest_q := skel.get_bone_rest(b_idx).basis.get_rotation_quaternion()
			var tid := anim.add_track(Animation.TYPE_ROTATION_3D)
			anim.track_set_path(tid, NodePath(skel_rel_path + ":" + jname))
			for f_i in range(frames.size()):
				var row: PackedFloat32Array = frames[f_i]
				var rvals: Array[float] = [row[rot_chs[0]], row[rot_chs[1]], row[rot_chs[2]]]
				var q := rest_q * _euler_bvh_to_quat(rvals, j["order"])
				anim.rotation_track_insert_key(tid, float(f_i) * dt, q)
		col_offset += chs.size()

	if lib.has_animation(anim_name):
		lib.remove_animation(anim_name)
	lib.add_animation(anim_name, anim)
	var out := PackedScene.new()
	out.pack(root)
	ResourceSaver.save(out, scene_path)
	print("Imported BVH animation '", anim_name, "' (", frames.size(), " frames) into ", scene_path)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		print("Usage: godot --headless --path /home/me/project-coconut -s res://import_bvh_to_godot.gd -- <file.bvh> <anim_name>")
		quit()
		return
	var bvh := _parse_bvh(args[0])
	if bvh.is_empty():
		quit()
		return
	_bake_bvh_into_scene("res://scenes/player/kerala_boat.tscn", "Boatman/BoatmanRig/Skeleton3D", bvh, args[1])
	_bake_bvh_into_scene("res://scenes/enemies/kalari_enemy.tscn", "BoatmanRig/Skeleton3D", bvh, args[1])
	quit()
