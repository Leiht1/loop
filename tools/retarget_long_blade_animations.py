# -*- coding: utf-8 -*-
"""
Retarget open-source CC0 1.0 long-blade / greatsword animations onto the Ranger71 skeleton
and export GLB animation clips to Loopbound/assets/animations/long_blade/.

Sources (all CC0 1.0 Public Domain):
  1. Quaternius Universal Animation Library 2 [Standard] (UAL2_Standard.glb)
     - Sword_Heavy_Combo   -> long_blade_combo.glb (3-hit heavy combo: Diagonal / Sweep / Overhead Slam)
     - Sword_Regular_A/Rec -> long_blade_dodge_attack.glb (Dodge-derived quick draw upward slash)
     - Sword_Dash          -> long_blade_iai_dash.glb (Q: Iai Dash horizontal heavy slash)
     - NinjaJump + Sword_Heavy_Combo overhead -> long_blade_sky_breaker.glb (F: Airborne heavy cleave, TODO Mixamo single-clip upgrade)
  2. KayKit Character Pack: Skeletons 1.0 (Skeleton_Warrior.glb)
     - 1H_Melee_Attack_Jump_Chop -> long_blade_earth_cleave.glb (E: Leap & ground slam cleave)
"""
import math
from pathlib import Path
import bpy
from mathutils import Matrix, Quaternion, Vector

ROOT = Path(r"D:/codex项目/3D")
TARGET_BLEND = ROOT / "assets_source/characters/ranger/locomotion_v3.blend"
UAL2_GLB = ROOT / "素材/Universal Animation Library 2[Standard]/Unreal-Godot/UAL2_Standard.glb"
KAYKIT_GLB = ROOT / "Loopbound/assets/enemies/skeleton/Skeleton_Warrior.glb"
OUT_DIR = ROOT / "Loopbound/assets/animations/long_blade"
OUT_DIR.mkdir(parents=True, exist_ok=True)

UAL2_MAPPING = {
    "Hip": "pelvis",
    "Waist": "spine_01",
    "Spine01": "spine_02",
    "Spine02": "spine_03",
    "NeckTwist01": "neck_01",
    "Head": "Head",
    "L_Clavicle": "clavicle_l",
    "L_Upperarm": "upperarm_l",
    "L_Forearm": "lowerarm_l",
    "L_Hand": "hand_l",
    "L_Thigh": "thigh_l",
    "L_Calf": "calf_l",
    "L_Foot": "foot_l",
    "L_ToeBase": "ball_l",
    "R_Clavicle": "clavicle_r",
    "R_Upperarm": "upperarm_r",
    "R_Forearm": "lowerarm_r",
    "R_Hand": "hand_r",
    "R_Thigh": "thigh_r",
    "R_Calf": "calf_r",
    "R_Foot": "foot_r",
    "R_ToeBase": "ball_r",
}

KAYKIT_MAPPING = {
    "Hip": "hips",
    "Waist": "spine",
    "Spine01": "chest",
    "Head": "head",
    "L_Upperarm": "upperarm.l",
    "L_Forearm": "lowerarm.l",
    "L_Hand": "hand.l",
    "L_Thigh": "upperleg.l",
    "L_Calf": "lowerleg.l",
    "L_Foot": "foot.l",
    "L_ToeBase": "toes.l",
    "R_Upperarm": "upperarm.r",
    "R_Forearm": "lowerarm.r",
    "R_Hand": "hand.r",
    "R_Thigh": "upperleg.r",
    "R_Calf": "lowerleg.r",
    "R_Foot": "foot.r",
    "R_ToeBase": "toes.r",
}


def sample_source_segments(glb_path: Path, mapping: dict, pelvis_bone: str,
                           z_rot_deg: float, segments: list, blend_frames: int = 3):
    """
    segments: list of (action_name, start_frame, end_frame, out_frame_count)
    Returns (ref_rest_quats, pelvis_rest_z, sampled_frames)
    """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(glb_path))
    scene = bpy.context.scene
    ref = next(o for o in scene.objects if o.type == "ARMATURE")
    conversion = Matrix.Rotation(math.radians(z_rot_deg), 4, "Z")
    ref_rest = {
        b_name: (conversion @ ref.data.bones[b_name].matrix_local).to_quaternion()
        for b_name in mapping.values()
    }
    pelvis_rest_z = (conversion @ ref.data.bones[pelvis_bone].head_local).z
    leg_src_names = {mapping[k] for k in mapping if k.endswith(("_Thigh", "_Calf"))}

    all_seg_samples = []
    for act_name, f_start, f_end, count in segments:
        act = bpy.data.actions.get(act_name)
        if act is None:
            raise ValueError(f"Action '{act_name}' not found in {glb_path}")
        if ref.animation_data is None:
            ref.animation_data_create()
        for tr in ref.animation_data.nla_tracks:
            tr.mute = True
        ref.animation_data.action = act
        seg = []
        for i in range(count):
            u = 0.0 if count <= 1 else float(i) / float(count - 1)
            f = f_start + (f_end - f_start) * u
            scene.frame_set(math.floor(f), subframe=f % 1.0)
            bpy.context.view_layer.update()
            pose_map = {}
            leg_dir = {}
            for src_name in mapping.values():
                pb = ref.pose.bones[src_name]
                pose_map[src_name] = conversion @ pb.matrix.copy()
                if src_name in leg_src_names:
                    leg_dir[src_name] = (conversion.to_3x3() @ (pb.tail - pb.head)).normalized()
            seg.append((pose_map, leg_dir))
        all_seg_samples.append(seg)

    # Concatenate segments with smooth quaternion/vector cross-blend across boundaries
    combined = []
    for seg_idx, seg in enumerate(all_seg_samples):
        if seg_idx == 0:
            combined.extend(seg)
            continue
        prev_pose, prev_leg = combined[-1]
        b_len = min(blend_frames, len(seg))
        for i, (pose_map, leg_dir) in enumerate(seg):
            if i < b_len:
                w = float(i + 1) / float(b_len + 1)
                blended_pose = {}
                for k, mat in pose_map.items():
                    pm = prev_pose[k]
                    q0 = pm.to_quaternion()
                    q1 = mat.to_quaternion()
                    if q0.dot(q1) < 0.0:
                        q1 = -q1
                    q = q0.slerp(q1, w).normalized()
                    t = pm.translation.lerp(mat.translation, w)
                    blended_pose[k] = Matrix.Translation(t) @ q.to_matrix().to_4x4()
                blended_leg = {}
                for k, v in leg_dir.items():
                    blended_leg[k] = prev_leg[k].lerp(v, w).normalized()
                combined.append((blended_pose, blended_leg))
            else:
                combined.append((pose_map, leg_dir))
    return ref_rest, pelvis_rest_z, combined


def bake_and_export(action_name: str, out_glb: Path, mapping: dict, pelvis_bone: str,
                    ref_rest: dict, pelvis_rest_z: float, samples: list, fps: int = 30,
                    keep_vertical_motion: bool = True):
    bpy.ops.wm.open_mainfile(filepath=str(TARGET_BLEND))
    scene = bpy.context.scene
    rig = next(o for o in scene.objects if o.type == "ARMATURE")
    for tr in rig.animation_data.nla_tracks:
        tr.mute = tr.name != "idle"
    scene.frame_set(1)
    bpy.context.view_layer.update()
    neutral = {b.name: b.matrix_basis.copy() for b in rig.pose.bones}
    target_rest = {b.name: b.matrix_local.to_quaternion() for b in rig.data.bones}

    rig.animation_data_clear()
    rig.animation_data_create()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    action = bpy.data.actions.new(action_name)
    rig.animation_data.action = action

    ordered = sorted(mapping.keys(), key=lambda n: len(rig.pose.bones[n].parent_recursive))
    anchor_pelvis = samples[0][0][pelvis_bone].translation
    base_h = pelvis_rest_z if pelvis_rest_z > 0.1 else anchor_pelvis.z
    scale = rig.data.bones["Hip"].head_local.z / max(base_h, 0.05)

    prev_quats = {}
    for idx, (pose_map, leg_dir) in enumerate(samples):
        frame = idx + 1
        scene.frame_set(frame)
        for b in rig.pose.bones:
            b.rotation_mode = "QUATERNION"
            b.matrix_basis = neutral[b.name]
        bpy.context.view_layer.update()

        for name in ordered:
            b = rig.pose.bones[name]
            src = mapping[name]
            mat = pose_map[src]
            q = mat.to_quaternion() @ ref_rest[src].inverted() @ target_rest[name]
            if name.endswith(("_Thigh", "_Calf")) and src in leg_dir:
                axis = (b.bone.tail_local - b.bone.head_local).normalized()
                q = axis.rotation_difference(leg_dir[src]) @ target_rest[name]
            pos = b.head.copy()
            if name == "Hip":
                p = mat.translation * scale
                dz = (p.z - anchor_pelvis.z * scale) if keep_vertical_motion else 0.0
                pos = Vector((
                    (p.x - anchor_pelvis.x * scale) * 0.45,
                    (p.y - anchor_pelvis.y * scale) * 0.45,
                    rig.data.bones["Hip"].head_local.z + dz,
                ))
            b.matrix = Matrix.Translation(pos) @ q.to_matrix().to_4x4()
            bpy.context.view_layer.update()

        # Firm long-blade right-hand grip
        for finger in ["Index", "Middle", "Ring", "Little", "Thumb"]:
            for seg in range(3):
                q_curl = Quaternion(
                    (1, 0, 0),
                    -math.radians(([28, 56, 42] if finger == "Thumb" else [62, 88, 58])[seg]),
                )
                if finger == "Thumb" and seg == 0:
                    q_curl = Quaternion((0, 0, 1), -0.52) @ q_curl
                bname = f"R_{finger}{seg + 1:02d}"
                if bname in rig.pose.bones:
                    rig.pose.bones[bname].rotation_quaternion = q_curl

        for b in rig.pose.bones:
            if b.name in prev_quats:
                b.rotation_quaternion.make_compatible(prev_quats[b.name])
            prev_quats[b.name] = b.rotation_quaternion.copy()
            b.keyframe_insert("location", frame=frame)
            b.keyframe_insert("rotation_quaternion", frame=frame)
            b.keyframe_insert("scale", frame=frame)

    # Calibrate floor so character soles never sink below Z=0 during grounded frames
    meshes = [
        o for o in scene.objects
        if o.type == "MESH" and any(m.type == "ARMATURE" and m.object == rig for m in o.modifiers)
    ]
    if meshes:
        min_z = math.inf
        for frame in (1, len(samples)):
            scene.frame_set(frame)
            deps = bpy.context.evaluated_depsgraph_get()
            for obj in meshes:
                ev = obj.evaluated_get(deps)
                me = ev.to_mesh()
                try:
                    min_z = min(min_z, min((ev.matrix_world @ v.co).z for v in me.vertices))
                finally:
                    ev.to_mesh_clear()
        if math.isfinite(min_z) and abs(min_z) > 0.002:
            for frame in range(1, len(samples) + 1):
                scene.frame_set(frame)
                hip = rig.pose.bones["Hip"]
                hip.matrix = Matrix.Translation((0.0, 0.0, -min_z)) @ hip.matrix
                hip.keyframe_insert("location", frame=frame)

    scene.render.fps = fps
    scene.frame_start = 1
    scene.frame_end = len(samples)
    scene.frame_set(1)
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(out_glb),
        export_format="GLB",
        use_selection=True,
        export_animation_mode="ACTIVE_ACTIONS",
        export_frame_range=True,
        export_force_sampling=True,
    )
    dur = (len(samples) - 1) / float(fps)
    print(f"EXPORTED {out_glb.name}: frames={len(samples)} fps={fps} dur={dur:.3f}s", flush=True)


def main():
    # 1. Long Blade 3-Hit Heavy Combo (UAL2 Sword_Heavy_Combo, CC0 1.0)
    #    Stage 0 (0.00..0.72s, 22f): heavy diagonal slash (src f 0..18)
    #    Stage 1 (0.72..1.52s, 24f): wide horizontal sweep (src f 34..50)
    #    Stage 2 (1.52..3.32s, 54f): overhead vertical slam finisher (src f 50..104)
    ref_rest, pel_z, samples = sample_source_segments(
        UAL2_GLB, UAL2_MAPPING, "pelvis", 180.0,
        [
            ("Sword_Heavy_Combo", 0.0, 18.0, 22),
            ("Sword_Heavy_Combo", 34.0, 50.0, 24),
            ("Sword_Heavy_Combo", 50.0, 104.0, 55),
        ],
        blend_frames=2,
    )
    bake_and_export("LongBlade_Combo", OUT_DIR / "long_blade_combo.glb", UAL2_MAPPING, "pelvis", ref_rest, pel_z, samples, fps=30)

    # 2. Dodge-Derived Quick Upward Draw Slash (UAL2 Sword_Regular_A + A_Rec, CC0 1.0) -> 0.60s (19f)
    ref_rest, pel_z, samples = sample_source_segments(
        UAL2_GLB, UAL2_MAPPING, "pelvis", 180.0,
        [
            ("Sword_Regular_A", 0.0, 10.4, 11),
            ("Sword_Regular_A_Rec", 2.0, 16.0, 8),
        ],
        blend_frames=2,
    )
    bake_and_export("LongBlade_DodgeAttack", OUT_DIR / "long_blade_dodge_attack.glb", UAL2_MAPPING, "pelvis", ref_rest, pel_z, samples, fps=30)

    # 3. Q: Iai Dash Heavy Horizontal Slash (UAL2 Sword_Dash, CC0 1.0) -> 1.033s (32f)
    ref_rest, pel_z, samples = sample_source_segments(
        UAL2_GLB, UAL2_MAPPING, "pelvis", 180.0,
        [("Sword_Dash", 0.0, 37.6, 32)],
        blend_frames=0,
    )
    bake_and_export("LongBlade_IaiDash", OUT_DIR / "long_blade_iai_dash.glb", UAL2_MAPPING, "pelvis", ref_rest, pel_z, samples, fps=30)

    # 4. E: Leap & Vertical Ground Slam (KayKit 1H_Melee_Attack_Jump_Chop, CC0 1.0) -> 1.267s (39f)
    ref_rest, pel_z, samples = sample_source_segments(
        KAYKIT_GLB, KAYKIT_MAPPING, "hips", 180.0,
        [("1H_Melee_Attack_Jump_Chop", 0.0, 32.0, 39)],
        blend_frames=0,
    )
    bake_and_export("LongBlade_EarthCleave", OUT_DIR / "long_blade_earth_cleave.glb", KAYKIT_MAPPING, "hips", ref_rest, pel_z, samples, fps=30)

    # 5. F: Airborne Charge Heavy Cleave (UAL2 NinjaJump_Start + NinjaJump_Idle_Loop + Sword_Heavy_Combo overhead slam, CC0 1.0)
    #    TODO: Replace with single continuous Mixamo airborne greatsword slam clip if upgraded later.
    ref_rest, pel_z, samples = sample_source_segments(
        UAL2_GLB, UAL2_MAPPING, "pelvis", 180.0,
        [
            ("NinjaJump_Start", 0.0, 18.0, 16),
            ("NinjaJump_Idle_Loop", 0.0, 20.0, 16),
            ("Sword_Heavy_Combo", 52.0, 104.0, 38),
        ],
        blend_frames=4,
    )
    bake_and_export("LongBlade_SkyBreaker", OUT_DIR / "long_blade_sky_breaker.glb", UAL2_MAPPING, "pelvis", ref_rest, pel_z, samples, fps=30)


if __name__ == "__main__":
    main()
