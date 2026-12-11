extends Node
class_name HeroClothPhysics

# 基于世界空间 Verlet 粒子链的仙侠主角实时布料物理控制器：
# 驱动 9 组 × 4 节 = 36 根衣摆骨骼（含左右独立后开衩尾摆 Skirt_BCL / Skirt_BCR），
# 兼具织锦长袍的沉稳垂坠质感、连续衣摆相邻耦合柔波、奔跑气流飘扬、急转甩摆与腿部防穿模。

const SKIRT_CHAINS := [
	# [链名, 刚度spring_scale, 空气阻力air_drag, 波动相位phase]
	["Skirt_F",   1.05, 1.35, 0.0],   # 正前白摆（自然重力垂坠、迈步轻摆）
	["Skirt_FL",  1.10, 1.75, 0.9],   # 左前青蓝衣襟
	["Skirt_FR",  1.10, 1.75, 2.1],   # 右前青蓝衣襟
	["Skirt_L",   0.95, 2.15, 1.6],   # 左侧外袍与飘带
	["Skirt_R",   0.95, 2.15, 3.3],   # 右侧外袍与飘带
	["Skirt_BL",  0.95, 2.25, 2.5],   # 左后外袍与后飘带
	["Skirt_BR",  0.95, 2.25, 4.2],   # 右后外袍与后飘带
	["Skirt_BCL", 0.90, 2.35, 0.7],   # 正后左尾摆（独立于后开衩右侧）
	["Skirt_BCR", 0.90, 2.35, 3.8],   # 正后右尾摆（独立于后开衩左侧）
]

# 连续衣片相邻链对（不跨越前开衩与后开衩），保持长袍呈现柔顺整体波浪而非尖角撕裂
const COHESION_PAIRS := [
	["Skirt_FL", "Skirt_L"],
	["Skirt_L", "Skirt_BL"],
	["Skirt_BL", "Skirt_BCL"],
	["Skirt_FR", "Skirt_R"],
	["Skirt_R", "Skirt_BR"],
	["Skirt_BR", "Skirt_BCR"],
]

const SEGMENTS := 4
const CONSTRAINT_ITERS := 4
const GRAVITY := 17.5
const BASE_DRAG := 0.075
const MAX_SEG_ANGLE_RAD := 0.50  # 单节最大偏转约 28.6°，四节累计可达柔和流畅的 S 型弧度而不向上翻卷

# 逐节真实弹簧刚度（N/kg）：腰际稳固、中段柔韧、下摆随风飘动且具织锦垂重感
const SEG_SPRING_K := [30.0, 13.0, 5.2, 2.2]

var _skeleton: Skeleton3D
var _pelvis_idx: int = -1
var _leg_indices := {}
var _chains: Array[Dictionary] = []
var _chain_by_name := {}
var _prev_pelvis_world: Vector3 = Vector3.ZERO
var _initialized: bool = false
var _wind_time: float = 0.0

static func attach(skeleton: Skeleton3D) -> HeroClothPhysics:
	if skeleton == null:
		return null
	if skeleton.find_bone("Skirt_F_01") < 0:
		return null
	var existing := skeleton.get_node_or_null("HeroClothPhysics") as HeroClothPhysics
	if existing != null:
		return existing
	var controller := HeroClothPhysics.new()
	controller.name = "HeroClothPhysics"
	controller.process_physics_priority = 50
	skeleton.add_child(controller)
	controller._setup(skeleton)
	return controller

func _setup(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	_pelvis_idx = skeleton.find_bone("Pelvis")
	for bn in ["L_Thigh", "L_Calf", "L_Foot", "R_Thigh", "R_Calf", "R_Foot"]:
		_leg_indices[bn] = skeleton.find_bone(bn)

	_chains.clear()
	_chain_by_name.clear()
	var pelvis_rest_inv := skeleton.get_bone_global_rest(_pelvis_idx).affine_inverse()
	for cfg in SKIRT_CHAINS:
		var cname: String = cfg[0]
		var bone_ids: Array[int] = []
		var valid := true
		for s in range(1, SEGMENTS + 1):
			var bi := skeleton.find_bone("%s_%02d" % [cname, s])
			if bi < 0:
				valid = false
				break
			bone_ids.append(bi)
		if not valid:
			continue

		var rest_pelvis_pts: Array[Vector3] = []
		var seg_lens: Array[float] = []
		var rest_quats: Array[Quaternion] = []
		var rest_y_dirs: Array[Vector3] = []
		for s in range(SEGMENTS):
			var bi := bone_ids[s]
			var gr := skeleton.get_bone_global_rest(bi)
			var lr := skeleton.get_bone_rest(bi)
			rest_pelvis_pts.append(pelvis_rest_inv * gr.origin)
			rest_quats.append(lr.basis.get_rotation_quaternion().normalized())
			rest_y_dirs.append(lr.basis.y.normalized())
		var last_gr := skeleton.get_bone_global_rest(bone_ids[SEGMENTS - 1])
		var last_tip_skel := last_gr.origin + last_gr.basis.y.normalized() * 0.19
		rest_pelvis_pts.append(pelvis_rest_inv * last_tip_skel)

		for s in range(SEGMENTS):
			seg_lens.append(maxf((rest_pelvis_pts[s + 1] - rest_pelvis_pts[s]).length(), 0.05))

		var pos: Array[Vector3] = []
		var prev_pos: Array[Vector3] = []
		for _p in range(SEGMENTS + 1):
			pos.append(Vector3.ZERO)
			prev_pos.append(Vector3.ZERO)

		var entry := {
			"name": cname,
			"bones": bone_ids,
			"rest_pelvis_pts": rest_pelvis_pts,
			"seg_lens": seg_lens,
			"rest_quats": rest_quats,
			"rest_y_dirs": rest_y_dirs,
			"pos": pos,
			"prev_pos": prev_pos,
			"spring_scale": float(cfg[1]),
			"air_drag": float(cfg[2]),
			"phase": float(cfg[3]),
		}
		_chains.append(entry)
		_chain_by_name[cname] = entry

func _physics_process(delta: float) -> void:
	if _skeleton == null or not is_instance_valid(_skeleton) or _pelvis_idx < 0 or _chains.is_empty():
		return
	var dt := clampf(delta, 0.004, 0.033)
	_wind_time += dt

	var skel_xf: Transform3D = _skeleton.global_transform
	var pelvis_g: Transform3D = _skeleton.get_bone_global_pose(_pelvis_idx)
	var pelvis_world: Transform3D = skel_xf * pelvis_g

	if not _initialized or pelvis_world.origin.distance_to(_prev_pelvis_world) > 0.85:
		_snap_to_rest(pelvis_world)
		_prev_pelvis_world = pelvis_world.origin
		_initialized = true
		return

	var pelvis_vel := (pelvis_world.origin - _prev_pelvis_world) / dt
	_prev_pelvis_world = pelvis_world.origin
	var horiz_vel := Vector3(pelvis_vel.x, 0.0, pelvis_vel.z)
	var speed := horiz_vel.length()

	var capsules := _build_world_capsules(skel_xf, pelvis_world)
	var floor_y := skel_xf.origin.y + 0.075

	# 1. Verlet 动力学积分
	for chain in _chains:
		var pos: Array[Vector3] = chain["pos"]
		var prev_pos: Array[Vector3] = chain["prev_pos"]
		var rest_pts: Array[Vector3] = chain["rest_pelvis_pts"]
		var spring_scale: float = chain["spring_scale"]
		var air_drag: float = chain["air_drag"]
		var phase: float = chain["phase"]

		pos[0] = pelvis_world * rest_pts[0]
		prev_pos[0] = pos[0]

		for i in range(1, SEGMENTS + 1):
			var depth := float(i) / float(SEGMENTS)
			var cur := pos[i]
			var vel := (cur - prev_pos[i]) * (1.0 - BASE_DRAG)
			prev_pos[i] = cur

			# 沉稳的织锦竖直重力
			var acc := Vector3(0.0, -GRAVITY * (0.78 + 0.22 * depth), 0.0)

			# 逐节真实弹簧回复加速度
			var target_rest := pelvis_world * rest_pts[i]
			acc += (target_rest - cur) * (SEG_SPRING_K[i - 1] * spring_scale)

			# 移动风阻后飘 + 克制的空气微扬 + 柔顺丝绸行波
			if speed > 0.10:
				var clamped_speed := minf(speed, 7.0)
				var vel_dir := horiz_vel / speed
				var side_vec := Vector3(-vel_dir.z, 0.0, vel_dir.x)
				var wind_back := -vel_dir * (clamped_speed * air_drag * (0.40 + 0.85 * depth))
				var lift_up := Vector3.UP * (clamped_speed * 0.22 * depth * depth)
				var flutter_wave := sin(_wind_time * (6.8 + clamped_speed * 1.1) + phase - float(i) * 1.0)
				var flutter_amp := clamped_speed * 0.62 * depth
				acc += wind_back + lift_up + side_vec * (flutter_wave * flutter_amp)
			else:
				# 待机轻柔山风呼吸感
				var wave_a := sin(_wind_time * 1.75 + phase - float(i) * 0.65)
				var wave_b := cos(_wind_time * 1.30 + phase * 1.2 - float(i) * 0.50)
				acc += Vector3(wave_a * 1.65 * depth, 0.0, wave_b * 1.50 * depth)

			pos[i] = cur + vel + acc * (dt * dt)

	# 2. 多轮距离约束 + 相邻衣片柔顺耦合 + 腿部胶囊防穿模 + 折角限幅
	for _iter in CONSTRAINT_ITERS:
		# 相邻连续衣片保持自然的间距与流畅波面（避免单条飘带或衣角孤立翘起）
		for pair in COHESION_PAIRS:
			var ca: Variant = _chain_by_name.get(pair[0])
			var cb: Variant = _chain_by_name.get(pair[1])
			if ca == null or cb == null:
				continue
			var pa: Array[Vector3] = ca["pos"]
			var pb: Array[Vector3] = cb["pos"]
			var ra: Array[Vector3] = ca["rest_pelvis_pts"]
			var rb: Array[Vector3] = cb["rest_pelvis_pts"]
			for i in range(1, SEGMENTS + 1):
				var rest_d := (ra[i] - rb[i]).length()
				var diff := pb[i] - pa[i]
				var cur_d := diff.length()
				if cur_d > rest_d * 1.28 and cur_d > 0.001:
					var corr := diff * ((cur_d - rest_d * 1.28) / cur_d * 0.24)
					pa[i] += corr
					pb[i] -= corr
				# 高度差柔顺耦合，防止相邻两片布一高一低撕开锯齿
				var dy := pb[i].y - pa[i].y
				pa[i].y += dy * 0.10
				pb[i].y -= dy * 0.10

		for chain in _chains:
			var pos: Array[Vector3] = chain["pos"]
			var rest_pts: Array[Vector3] = chain["rest_pelvis_pts"]
			var seg_lens: Array[float] = chain["seg_lens"]
			pos[0] = pelvis_world * rest_pts[0]
			for i in range(1, SEGMENTS + 1):
				var parent_p := pos[i - 1]
				var seg_len := seg_lens[i - 1]
				var diff := pos[i] - parent_p
				var d := diff.length()
				if d > 0.0001:
					diff /= d
				else:
					diff = Vector3.DOWN

				var ref_dir: Vector3
				if i == 1:
					ref_dir = ((pelvis_world * rest_pts[1]) - pos[0]).normalized()
				else:
					ref_dir = (pos[i - 1] - pos[i - 2]).normalized()
				var ang := ref_dir.angle_to(diff)
				if ang > MAX_SEG_ANGLE_RAD:
					var axis := ref_dir.cross(diff)
					if axis.length_squared() > 0.00001:
						diff = ref_dir.rotated(axis.normalized(), MAX_SEG_ANGLE_RAD).normalized()

				var p := parent_p + diff * seg_len

				for cap in capsules:
					p = _push_out_capsule(p, cap[0], cap[1], cap[2])

				if p.y < floor_y:
					p.y = floor_y

				var final_dir := p - parent_p
				var fd := final_dir.length()
				if fd > 0.0001:
					pos[i] = parent_p + (final_dir / fd) * seg_len

	# 3. 精确写回 Skeleton3D 的 36 根衣摆骨骼局部旋转
	for chain in _chains:
		var pos: Array[Vector3] = chain["pos"]
		var bones: Array[int] = chain["bones"]
		var rest_quats: Array[Quaternion] = chain["rest_quats"]
		var rest_y_dirs: Array[Vector3] = chain["rest_y_dirs"]
		var parent_world_basis: Basis = pelvis_world.basis.orthonormalized()

		for s in range(SEGMENTS):
			var bi := bones[s]
			var seg_world_dir := (pos[s + 1] - pos[s]).normalized()
			var target_local_dir := (parent_world_basis.inverse() * seg_world_dir).normalized()
			var rest_local_dir: Vector3 = rest_y_dirs[s]
			var delta_q := Quaternion(rest_local_dir, target_local_dir).normalized()
			var pose_q := (delta_q * rest_quats[s]).normalized()
			_skeleton.set_bone_pose_rotation(bi, pose_q)
			parent_world_basis = (parent_world_basis * Basis(pose_q)).orthonormalized()

func _snap_to_rest(pelvis_world: Transform3D) -> void:
	for chain in _chains:
		var pos: Array[Vector3] = chain["pos"]
		var prev_pos: Array[Vector3] = chain["prev_pos"]
		var rest_pts: Array[Vector3] = chain["rest_pelvis_pts"]
		for i in range(SEGMENTS + 1):
			var wp := pelvis_world * rest_pts[i]
			pos[i] = wp
			prev_pos[i] = wp

func _build_world_capsules(skel_xf: Transform3D, pelvis_world: Transform3D) -> Array:
	var caps := []
	var pel_a := pelvis_world.origin + Vector3(0.0, 0.04, 0.0)
	var pel_b := pelvis_world.origin + Vector3(0.0, -0.14, 0.0)
	caps.append([pel_a, pel_b, 0.132])

	for side in ["L_", "R_"]:
		var ti: int = _leg_indices.get(side + "Thigh", -1)
		var ci: int = _leg_indices.get(side + "Calf", -1)
		var fi: int = _leg_indices.get(side + "Foot", -1)
		if ti >= 0 and ci >= 0:
			var p_th := skel_xf * _skeleton.get_bone_global_pose(ti).origin
			var p_ca := skel_xf * _skeleton.get_bone_global_pose(ci).origin
			caps.append([p_th, p_ca, 0.114])
		if ci >= 0 and fi >= 0:
			var p_ca2 := skel_xf * _skeleton.get_bone_global_pose(ci).origin
			var p_ft := skel_xf * _skeleton.get_bone_global_pose(fi).origin
			caps.append([p_ca2, p_ft, 0.092])
	return caps

func _push_out_capsule(p: Vector3, a: Vector3, b: Vector3, radius: float) -> Vector3:
	var ab := b - a
	var l2 := ab.length_squared()
	var t := 0.0
	if l2 > 0.00001:
		t = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	var closest := a + ab * t
	var diff := p - closest
	var dist := diff.length()
	if dist < radius:
		if dist > 0.0001:
			return closest + (diff / dist) * radius
		return closest + Vector3(0.0, 0.0, radius)
	return p
