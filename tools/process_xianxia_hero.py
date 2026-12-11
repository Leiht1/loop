import os
import math
import bpy
import bmesh
import mathutils

REF_GLB = r"d:\codex项目\3D\Loopbound\assets\characters\ranger\action_comparison\locomotion_v3.glb"
SRC_GLB = r"c:\Users\HT\Downloads\tripo_convert_21abb70b-a575-4ad8-becb-0ca1723d5d74.glb"
OUT_GLB = r"d:\codex项目\3D\Loopbound\assets\characters\hero\xianxia_hero.glb"

TARGET_HEIGHT = 1.84  # Heroic Xianxia swordsman height (meters)

FINGER_NAMES = ["Thumb", "Index", "Middle", "Ring", "Little"]

# 9 radial skirt cloth chains around Pelvis (angles in degrees, 0 = +Y front, - = Left (-X), + = Right (+X))
# Back slit is split cleanly into Skirt_BL_C (-162 deg) and Skirt_BR_C (+162 deg) so the two center-back
# coat tails separate and flutter independently with each stride!
SKIRT_CHAINS = [
    ("Skirt_F",     0.0, 0.135, 0.150, 0.04),   # Front white apron
    ("Skirt_FL",  -38.0, 0.150, 0.145, 0.06),   # Front-Left blue coat & cyan lining
    ("Skirt_FR",  +38.0, 0.150, 0.145, 0.06),   # Front-Right blue coat & cyan lining
    ("Skirt_L",   -90.0, 0.165, 0.145, 0.08),   # Left side coat & side ribbon
    ("Skirt_R",   +90.0, 0.165, 0.145, 0.08),   # Right side coat & side ribbon
    ("Skirt_BL", -132.0, 0.165, 0.155, 0.08),   # Back-Left outer coat & back ribbon
    ("Skirt_BR", +132.0, 0.165, 0.155, 0.08),   # Back-Right outer coat & back ribbon
    ("Skirt_BCL",-164.0, 0.145, 0.165, 0.07),   # Back-Center-Left coat tail (left of back slit!)
    ("Skirt_BCR",+164.0, 0.145, 0.165, 0.07),   # Back-Center-Right coat tail (right of back slit!)
]
SKIRT_SEGMENTS = 4
SKIRT_TOP_Z = 0.96
SKIRT_BOT_Z = 0.20

LEG_BONE_NAMES = {
    "L_Thigh", "L_ThighTwist01", "L_ThighTwist02",
    "L_Calf", "L_CalfTwist01", "L_CalfTwist02",
    "L_Foot", "L_ToeBase",
    "R_Thigh", "R_ThighTwist01", "R_ThighTwist02",
    "R_Calf", "R_CalfTwist01", "R_CalfTwist02",
    "R_Foot", "R_ToeBase",
}

def extract_ref_rig_data(ref_path):
    """Extract exact 71-bone rest orientations, lengths, parents, and relative finger geometry from Ranger71."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=ref_path)
    arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
    mw = arm.matrix_world
    m3w = mw.to_3x3()
    ref = {}
    for b in arm.data.bones:
        h = mw @ b.head_local
        t = mw @ b.tail_local
        mat3 = (m3w @ b.matrix_local.to_3x3()).normalized()
        ref[b.name] = {
            "parent": b.parent.name if b.parent else None,
            "head": h.copy(),
            "tail": t.copy(),
            "length": (t - h).length,
            "y_axis": (mat3 @ mathutils.Vector((0.0, 1.0, 0.0))).normalized(),
            "z_axis": (mat3 @ mathutils.Vector((0.0, 0.0, 1.0))).normalized(),
            "mat3": mat3.copy(),
        }
    return ref

def vec_align_quat(v_from, v_to):
    a = v_from.normalized()
    b = v_to.normalized()
    return a.rotation_difference(b)

def point_to_segment_dist(p, a, b):
    ab = b - a
    l2 = ab.length_squared
    if l2 < 1e-10:
        return (p - a).length
    t = max(0.0, min(1.0, (p - a).dot(ab) / l2))
    proj = a + ab * t
    return (p - proj).length

def smoothstep(edge0, edge1, x):
    span = edge1 - edge0
    if abs(span) < 1e-6:
        return 0.0
    t = max(0.0, min(1.0, (x - edge0) / span))
    return t * t * (3.0 - 2.0 * t)

def classify_cloth_shells(mesh_obj):
    """
    Weld vertices within 1mm in a temporary bmesh to recover exact topological shells
    (Tripo glTF splits vertices on UV seams), then classify lower-body cloth shells
    (outer coat, cyan lining, white front apron, ribbons, waist tassels) cleanly apart
    from inner trousers and boots.
    Returns dict: vertex_index -> cloth_group ('apron' | 'coat' | 'ribbon' | 'tassel')
    """
    verts = mesh_obj.data.vertices
    n_verts = len(verts)

    # Build temporary bmesh with welded vertices to find connected shells
    bm = bmesh.new()
    bm.from_mesh(mesh_obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
    bm.verts.ensure_lookup_table()

    visited = set()
    shells = []
    for v in bm.verts:
        if v.index in visited:
            continue
        comp_pts = []
        stack = [v]
        visited.add(v.index)
        while stack:
            cur = stack.pop()
            comp_pts.append(cur.co.copy())
            for e in cur.link_edges:
                ov = e.other_vert(cur)
                if ov.index not in visited:
                    visited.add(ov.index)
                    stack.append(ov)
        shells.append(comp_pts)

    # Build KDTree over all welded shell vertices to map every original mesh vertex to its shell id
    total_welded = sum(len(c) for c in shells)
    kd = mathutils.kdtree.KDTree(total_welded)
    shell_of_kd = []
    idx = 0
    for sid, comp in enumerate(shells):
        for p in comp:
            kd.insert(p, idx)
            shell_of_kd.append(sid)
            idx += 1
    kd.balance()
    bm.free()

    # Compute bounding boxes of every shell and classify cloth groups
    shell_group = {}
    for sid, comp in enumerate(shells):
        xs = [p.x for p in comp]
        ys = [p.y for p in comp]
        zs = [p.z for p in comp]
        min_x, max_x = min(xs), max(xs)
        min_y, max_y = min(ys), max(ys)
        min_z, max_z = min(zs), max(zs)
        max_abs_x = max(abs(min_x), abs(max_x))

        # Ignore upper body / hair / belt hardware completely
        if min_z >= 0.88 or max_z > 1.06:
            continue
        # Exclude Boots (Z touches ground < 0.08)
        if min_z < 0.08:
            print(f"  [Shell {sid:2d}] EXCLUDED (Boot):     verts={len(comp):4d} X=[{min_x:+.2f},{max_x:+.2f}] Y=[{min_y:+.2f},{max_y:+.2f}] Z=[{min_z:+.2f},{max_z:+.2f}]")
            continue
        # Exclude Inner Trousers (compact inner thighs/hips shell)
        if 0.25 <= min_z <= 0.45 and max_z >= 0.90 and max_abs_x <= 0.24 and min_y >= -0.18 and max_y <= 0.13:
            print(f"  [Shell {sid:2d}] EXCLUDED (Trousers): verts={len(comp):4d} X=[{min_x:+.2f},{max_x:+.2f}] Y=[{min_y:+.2f},{max_y:+.2f}] Z=[{min_z:+.2f},{max_z:+.2f}]")
            continue

        # Classify cloth shells cleanly
        if min_z < 0.50 and max_abs_x <= 0.14 and min_y >= 0.06:
            grp = "apron"
        elif min_z < 0.45:
            grp = "coat"
        elif min_z < 0.65 and max_y <= -0.05:
            grp = "ribbon"
        elif min_y >= 0.05 and max_z <= 1.05:
            grp = "tassel"
        else:
            continue

        shell_group[sid] = grp
        print(f"  [Shell {sid:2d}] CLOTH ({grp:6s}):     verts={len(comp):4d} X=[{min_x:+.2f},{max_x:+.2f}] Y=[{min_y:+.2f},{max_y:+.2f}] Z=[{min_z:+.2f},{max_z:+.2f}]")

    vert_cloth_group = {}
    for v in verts:
        co_found, kd_idx, dist = kd.find(v.co)
        if dist < 0.004:
            sid = shell_of_kd[kd_idx]
            if sid in shell_group:
                vert_cloth_group[v.index] = shell_group[sid]

    print(f"  Total cloth vertices classified: {len(vert_cloth_group)} / {n_verts}")
    return vert_cloth_group

def measure_boot_yaw(mesh_obj, side):
    """Measure boot heel->toe yaw angle from +Y axis (in degrees; - = Left/-X, + = Right/+X)."""
    vgs = {vg.index: vg.name for vg in mesh_obj.vertex_groups}
    pts = []
    for v in mesh_obj.data.vertices:
        if v.co.z > 0.16:
            continue
        for g in v.groups:
            if vgs.get(g.group) in (side + "Foot", side + "ToeBase") and g.weight > 0.3:
                pts.append(v.co.copy())
                break
    if len(pts) < 10:
        return 0.0
    ys = [p.y for p in pts]
    back = [p for p in pts if p.y < min(ys) + 0.05]
    front = [p for p in pts if p.y > max(ys) - 0.05]
    bh = sum(back, mathutils.Vector()) / len(back)
    ft = sum(front, mathutils.Vector()) / len(front)
    vdir = ft - bh
    return math.degrees(math.atan2(vdir.x, vdir.y))

def process_hero():
    print("Step 1: Extracting 71-bone reference rig from Ranger71...")
    ref = extract_ref_rig_data(REF_GLB)
    print(f"  Reference bones extracted: {len(ref)}")

    print("Step 2: Importing new Xianxia Hero GLB...")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC_GLB)

    for o in list(bpy.data.objects):
        if o.type == 'MESH' and 'tripo' not in o.name.lower():
            print(f"  Removing stray mesh: {o.name}")
            bpy.data.objects.remove(o, do_unlink=True)

    arm_obj = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
    mesh_obj = [o for o in bpy.data.objects if o.type == 'MESH'][0]
    arm_obj.name = "Armature"
    arm_obj.data.name = "Armature"
    mesh_obj.name = "XianxiaHeroMesh"
    mesh_obj.data.name = "XianxiaHeroMesh"

    arm_mod = None
    for m in mesh_obj.modifiers:
        if m.type == 'ARMATURE':
            arm_mod = m
            break
    if arm_mod is None:
        arm_mod = mesh_obj.modifiers.new(name="Armature", type='ARMATURE')
        arm_mod.object = arm_obj

    # Step 3: Align facing (+Y), scale to 1.84m, center X=0, ground Z=0
    print("Step 3: Aligning facing (+Y), scaling to 1.84m, centering X=0 & grounding Z=0...")
    rot_z90 = mathutils.Matrix.Rotation(math.radians(90.0), 4, 'Z')
    zs = [(mesh_obj.matrix_world @ v.co).z for v in mesh_obj.data.vertices]
    cur_h = max(zs) - min(zs)
    scale_f = TARGET_HEIGHT / max(cur_h, 1e-4)
    print(f"  Raw height={cur_h:.4f}m -> scale factor={scale_f:.4f}")

    if mesh_obj.parent == arm_obj:
        mw_mesh = mesh_obj.matrix_world.copy()
        mesh_obj.parent = None
        mesh_obj.matrix_world = mw_mesh

    for obj in (arm_obj, mesh_obj):
        obj.matrix_world = mathutils.Matrix.Scale(scale_f, 4) @ rot_z90 @ obj.matrix_world

    bpy.ops.object.select_all(action='DESELECT')
    arm_obj.select_set(True)
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    xs = [v.co.x for v in mesh_obj.data.vertices]
    zs = [v.co.z for v in mesh_obj.data.vertices]
    cx = (min(xs) + max(xs)) * 0.5
    zmin = min(zs)
    hip_y_cur = arm_obj.data.bones["Hip"].head_local.y
    ref_hip_y = ref["Hip"]["head"].y
    dy = ref_hip_y - hip_y_cur
    shift = mathutils.Vector((-cx, dy, -zmin))
    print(f"  Applying global center/ground shift: ({shift.x:+.4f}, {shift.y:+.4f}, {shift.z:+.4f})")

    for obj in (arm_obj, mesh_obj):
        obj.location += shift
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)

    mesh_obj.parent = arm_obj
    mesh_obj.matrix_parent_inverse = arm_obj.matrix_world.inverted()

    # Step 3B: Classify cloth shells cleanly BEFORE any posing so robe stays untouched by leg alignment
    print("Step 3B: Classifying lower-body cloth shells vs trousers & boots...")
    vert_cloth_group = classify_cloth_shells(mesh_obj)
    saved_cloth_co = {vi: mesh_obj.data.vertices[vi].co.copy() for vi in vert_cloth_group}

    # Step 4: Center spine midline (X=0) & symmetrize all 41 body bones
    print("Step 4: Centering spine midline (X=0) & symmetrizing all L/R body bones...")
    bpy.ops.object.select_all(action='DESELECT')
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='EDIT')
    ebones = arm_obj.data.edit_bones

    if "neutral_bone" in ebones:
        ebones.remove(ebones["neutral_bone"])
    if "neutral_bone" in mesh_obj.vertex_groups:
        mesh_obj.vertex_groups.remove(mesh_obj.vertex_groups["neutral_bone"])

    midline_bones = ["Root", "Hip", "Pelvis", "Waist", "Spine01", "Spine02", "NeckTwist01", "NeckTwist02", "Head"]
    for bn in midline_bones:
        if bn in ebones:
            eb = ebones[bn]
            eb.head.x = 0.0
            eb.tail.x = 0.0
    if "Root" in ebones and "Hip" in ebones:
        ebones["Root"].head = mathutils.Vector((0.0, ebones["Hip"].head.y, 0.0))
        ebones["Root"].tail = mathutils.Vector((0.0, ebones["Hip"].head.y, ebones["Hip"].head.z))

    lr_bases = [
        "Thigh", "Calf", "Foot", "ToeBase",
        "ThighTwist01", "ThighTwist02", "CalfTwist01", "CalfTwist02",
        "Clavicle", "Upperarm", "Forearm", "Hand",
        "UpperarmTwist01", "UpperarmTwist02", "ForearmTwist01", "ForearmTwist02",
    ]
    for base in lr_bases:
        ln, rn = "L_" + base, "R_" + base
        if ln in ebones and rn in ebones:
            lb, rb = ebones[ln], ebones[rn]
            hx = (abs(lb.head.x) + abs(rb.head.x)) * 0.5
            hy = (lb.head.y + rb.head.y) * 0.5
            hz = (lb.head.z + rb.head.z) * 0.5
            tx = (abs(lb.tail.x) + abs(rb.tail.x)) * 0.5
            ty = (lb.tail.y + rb.tail.y) * 0.5
            tz = (lb.tail.z + rb.tail.z) * 0.5
            lb.head = mathutils.Vector((-hx, hy, hz))
            rb.head = mathutils.Vector((+hx, hy, hz))
            lb.tail = mathutils.Vector((-tx, ty, tz))
            rb.tail = mathutils.Vector((+tx, ty, tz))

    for side in ("L_", "R_"):
        for parent_b, child_b in [("Clavicle", "Upperarm"), ("Upperarm", "Forearm"), ("Forearm", "Hand"),
                                   ("Thigh", "Calf"), ("Calf", "Foot"), ("Foot", "ToeBase")]:
            ebones[side + child_b].head = ebones[side + parent_b].tail.copy()
        if ebones[side + "Foot"].head.z < 0.032:
            ebones[side + "Foot"].head.z = 0.038
            ebones[side + "Calf"].tail.z = 0.038
        for limb in ("Upperarm", "Forearm", "Thigh", "Calf"):
            p = ebones[side + limb]
            mid = p.head.lerp(p.tail, 0.5)
            t1, t2 = ebones[side + limb + "Twist01"], ebones[side + limb + "Twist02"]
            t1.head = p.head.copy()
            t1.tail = mid.copy()
            t2.head = mid.copy()
            t2.tail = p.tail.copy()

    for p_b, c_b in [("Waist", "Spine01"), ("Spine01", "Spine02"), ("Spine02", "NeckTwist01"),
                      ("NeckTwist01", "NeckTwist02"), ("NeckTwist02", "Head")]:
        ebones[c_b].head = ebones[p_b].tail.copy()

    bpy.ops.object.mode_set(mode='OBJECT')

    # Measure raw boot yaw before leg/foot T-pose alignment
    l_yaw_raw = measure_boot_yaw(mesh_obj, "L_")
    r_yaw_raw = measure_boot_yaw(mesh_obj, "R_")
    print(f"  Raw boot yaw from +Y: L={l_yaw_raw:+.1f} deg, R={r_yaw_raw:+.1f} deg")

    # Step 5: Pose BOTH arms AND legs/feet smoothly into exact Ranger71 T-pose and bake mesh!
    print("Step 5: Posing A-pose arms AND legs/boots smoothly into Ranger71 T-pose & baking...")
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='POSE')
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = 'QUATERNION'
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
    bpy.context.view_layer.update()

    # Align arms AND thighs/calves sequentially parent -> child to Ranger71 exact T-pose Y-axes!
    pose_align_chain = [
        "L_Clavicle", "L_Upperarm", "L_Forearm", "L_Hand",
        "R_Clavicle", "R_Upperarm", "R_Forearm", "R_Hand",
        "L_Thigh", "L_Calf",
        "R_Thigh", "R_Calf",
    ]
    for bn in pose_align_chain:
        pb = arm_obj.pose.bones[bn]
        cur_y = (pb.matrix.to_3x3() @ mathutils.Vector((0.0, 1.0, 0.0))).normalized()
        tgt_y = ref[bn]["y_axis"].normalized()
        dq_world = vec_align_quat(cur_y, tgt_y)
        cur_m3 = pb.matrix.to_3x3()
        local_dq = (cur_m3.inverted() @ dq_world.to_matrix() @ cur_m3).to_quaternion()
        pb.rotation_quaternion = (pb.rotation_quaternion @ local_dq).normalized()
        bpy.context.view_layer.update()

    # Keep boots 100% FLAT on the floor and symmetrically angled slightly outward (-5.5 deg L / +5.5 deg R)!
    # First counter-rotate Foot pitch/roll inherited from Calf so sole remains perfectly horizontal,
    # then apply exact yaw correction to eliminate any pigeon-toe or L/R asymmetry!
    target_yaw = {"L_Foot": -5.5, "R_Foot": +5.5}
    raw_yaw = {"L_Foot": l_yaw_raw, "R_Foot": r_yaw_raw}
    for bn in ("L_Foot", "R_Foot"):
        pb = arm_obj.pose.bones[bn]
        # Compute how much the boot tilted due to Thigh+Calf alignment
        rest_m3 = arm_obj.data.bones[bn].matrix_local.to_3x3().normalized()
        cur_m3 = pb.matrix.to_3x3().normalized()
        # World rotation applied to the foot by parent Thigh+Calf
        parent_rot_world = cur_m3 @ rest_m3.inverted()
        # Undo parent pitch/roll/yaw on the foot, then apply clean pure-Z yaw so boot points to target_yaw!
        yaw_delta_rad = math.radians(raw_yaw[bn] - target_yaw[bn])  # +Z rotation turns +Y toward -X
        desired_foot_world = mathutils.Matrix.Rotation(yaw_delta_rad, 3, 'Z')
        dq_world_m3 = desired_foot_world @ parent_rot_world.inverted()
        local_dq = (cur_m3.inverted() @ dq_world_m3 @ cur_m3).to_quaternion()
        pb.rotation_quaternion = (pb.rotation_quaternion @ local_dq).normalized()
        bpy.context.view_layer.update()

    bpy.ops.object.mode_set(mode='OBJECT')

    posed_joints = {}
    for pb in arm_obj.pose.bones:
        posed_joints[pb.name] = (
            (arm_obj.matrix_world @ pb.head).copy(),
            (arm_obj.matrix_world @ pb.tail).copy(),
        )

    # Bake T-pose deformation into mesh vertices
    bpy.ops.object.select_all(action='DESELECT')
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = mesh_obj
    bpy.ops.object.modifier_apply(modifier=arm_mod.name)

    # Restore cloth shells' clean upright coordinates (so cloth isn't sheared by leg T-pose alignment!)
    for vi, co in saved_cloth_co.items():
        mesh_obj.data.vertices[vi].co = co.copy()

    # Re-ground entire mesh + posed joints cleanly to Z_min = 0.0000 after boot leveling
    z_min_post = min(v.co.z for v in mesh_obj.data.vertices)
    if abs(z_min_post) > 1e-5:
        dz = -z_min_post
        for v in mesh_obj.data.vertices:
            v.co.z += dz
        for bn in posed_joints:
            h, t = posed_joints[bn]
            h.z += dz
            t.z += dz
            posed_joints[bn] = (h, t)
        print(f"  Re-grounded mesh & joints by dZ={dz:+.4f}m")

    # Step 5B: Gently relax exaggerated conical flare on cloth shells into graceful natural vertical drape!
    print("Step 5B: Sculpting natural gravity drape on robe skirt & ribbons (with leg clearance)...")
    hip_center_y = posed_joints["Pelvis"][0].y
    l_th_h, l_ca_h, l_ft_h = posed_joints["L_Thigh"][0], posed_joints["L_Calf"][0], posed_joints["L_Foot"][0]
    r_th_h, r_ca_h, r_ft_h = posed_joints["R_Thigh"][0], posed_joints["R_Calf"][0], posed_joints["R_Foot"][0]

    def leg_axis_at_z(z):
        """Return left and right leg bone centerline (x, y) at height z."""
        if z >= l_ca_h.z:
            t = max(0.0, min(1.0, (l_th_h.z - z) / max(l_th_h.z - l_ca_h.z, 1e-4)))
            lp = l_th_h.lerp(l_ca_h, t)
            rp = r_th_h.lerp(r_ca_h, t)
        else:
            t = max(0.0, min(1.0, (l_ca_h.z - z) / max(l_ca_h.z - l_ft_h.z, 1e-4)))
            lp = l_ca_h.lerp(l_ft_h, t)
            rp = r_ca_h.lerp(r_ft_h, t)
        return lp, rp

    relaxed_count = 0
    for vi, grp in vert_cloth_group.items():
        v = mesh_obj.data.vertices[vi]
        p = v.co.copy()
        if p.z >= 0.94:
            continue
        # Smooth drape factor: 0 at waist (0.94), 1 at hem (0.20)
        f = smoothstep(0.94, 0.22, p.z)
        if grp == "coat":
            # Pull exaggerated 88cm conical flare ~26% inward radially toward graceful vertical hang
            rx = p.x
            ry = p.y - hip_center_y
            new_x = rx * (1.0 - 0.28 * f)
            new_y = hip_center_y + ry * (1.0 - 0.16 * f)
            p.x = new_x
            p.y = new_y
            p.z -= 0.015 * f  # subtle natural gravity stretch
        elif grp == "ribbon":
            # Pull stiff flying side/back ribbons ~38% inward & droop slightly downward like silk
            rx = p.x
            ry = p.y - hip_center_y
            p.x = rx * (1.0 - 0.36 * f)
            p.y = hip_center_y + ry * (1.0 - 0.22 * f)
            p.z -= 0.045 * f
        elif grp == "apron":
            # Keep white center apron hanging cleanly straight down in front of thighs
            p.x *= (1.0 - 0.08 * f)
            p.y = hip_center_y + (p.y - hip_center_y) * (1.0 - 0.06 * f)

        # Enforce minimum radial clearance outside both legs so zero leg vertices ever poke through!
        lp, rp = leg_axis_at_z(p.z)
        min_clear = 0.118 if p.z > 0.45 else 0.098
        for leg_p in (lp, rp):
            dx = p.x - leg_p.x
            dy = p.y - leg_p.y
            d_xy = math.hypot(dx, dy)
            if 1e-5 < d_xy < min_clear:
                push = min_clear / d_xy
                p.x = leg_p.x + dx * push
                p.y = leg_p.y + dy * push

        v.co = p
        relaxed_count += 1
    print(f"  Relaxed {relaxed_count} cloth vertices into natural vertical drape")

    # Re-add fresh Armature modifier & reset pose
    arm_mod = mesh_obj.modifiers.new(name="Armature", type='ARMATURE')
    arm_mod.object = arm_obj
    bpy.ops.object.select_all(action='DESELECT')
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='POSE')
    for pb in arm_obj.pose.bones:
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)
    bpy.ops.object.mode_set(mode='OBJECT')

    l_yaw_post = measure_boot_yaw(mesh_obj, "L_")
    r_yaw_post = measure_boot_yaw(mesh_obj, "R_")
    print(f"  Post-T-pose boot yaw from +Y: L={l_yaw_post:+.1f} deg, R={r_yaw_post:+.1f} deg")

    # Step 6: Align all 41 body bones to EXACT Ranger71 rest orientations & STRICT parent-tail continuity!
    print("Step 6: Aligning all 41 body bones to Ranger71 rest orientations with strict chain continuity...")
    bpy.ops.object.mode_set(mode='EDIT')
    ebones = arm_obj.data.edit_bones

    for bn, (ph, pt) in posed_joints.items():
        if bn in ebones and bn in ref:
            eb = ebones[bn]
            length = max((pt - ph).length, 0.025)
            eb.head = ph.copy()
            eb.tail = eb.head + ref[bn]["y_axis"] * length
            eb.align_roll(ref[bn]["z_axis"])

    for bn in midline_bones:
        if bn in ebones and bn in ref:
            eb = ebones[bn]
            l = max((eb.tail - eb.head).length, 0.025)
            eb.head.x = 0.0
            eb.tail = eb.head + ref[bn]["y_axis"] * l
            eb.align_roll(ref[bn]["z_axis"])

    for base in lr_bases:
        ln, rn = "L_" + base, "R_" + base
        if ln in ebones and rn in ebones and ln in ref and rn in ref:
            lb, rb = ebones[ln], ebones[rn]
            hx = (abs(lb.head.x) + abs(rb.head.x)) * 0.5
            hy = (lb.head.y + rb.head.y) * 0.5
            hz = (lb.head.z + rb.head.z) * 0.5
            ll = max((lb.tail - lb.head).length, 0.025)
            rl = max((rb.tail - rb.head).length, 0.025)
            avg_l = (ll + rl) * 0.5
            lb.head = mathutils.Vector((-hx, hy, hz))
            rb.head = mathutils.Vector((+hx, hy, hz))
            lb.tail = lb.head + ref[ln]["y_axis"] * avg_l
            rb.tail = rb.head + ref[rn]["y_axis"] * avg_l
            lb.align_roll(ref[ln]["z_axis"])
            rb.align_roll(ref[rn]["z_axis"])

    # Enforce STRICT parent->child head=tail continuity on legs & arms so localPos is purely (0, +len, 0)!
    for side in ("L_", "R_"):
        for parent_b, child_b in [("Thigh", "Calf"), ("Calf", "Foot"), ("Foot", "ToeBase"),
                                   ("Clavicle", "Upperarm"), ("Upperarm", "Forearm"), ("Forearm", "Hand")]:
            pb = ebones[side + parent_b]
            cb = ebones[side + child_b]
            cl = max((cb.tail - cb.head).length, 0.025)
            cb.head = pb.tail.copy()
            cb.tail = cb.head + ref[side + child_b]["y_axis"] * cl
            cb.align_roll(ref[side + child_b]["z_axis"])
        for limb in ("Upperarm", "Forearm", "Thigh", "Calf"):
            p = ebones[side + limb]
            p_len = (p.tail - p.head).length
            t1, t2 = ebones[side + limb + "Twist01"], ebones[side + limb + "Twist02"]
            t1.head = p.head.copy()
            t1.tail = t1.head + ref[side + limb + "Twist01"]["y_axis"] * (p_len * 0.5)
            t1.align_roll(ref[side + limb + "Twist01"]["z_axis"])
            t2.head = t1.tail.copy()
            t2.tail = t2.head + ref[side + limb + "Twist02"]["y_axis"] * (p_len * 0.5)
            t2.align_roll(ref[side + limb + "Twist02"]["z_axis"])

    # Step 7A: Add ALL 30 symmetric finger bones
    print("Step 7A: Adding all 30 finger bones fitted cleanly to the hero's T-posed hands...")
    r_hand_head = ebones["R_Hand"].head.copy()
    r_vg = mesh_obj.vertex_groups.get("R_Hand")
    r_hand_pts = []
    if r_vg:
        for v in mesh_obj.data.vertices:
            for g in v.groups:
                if g.group == r_vg.index and g.weight > 0.35:
                    r_hand_pts.append(v.co.copy())
                    break
    if r_hand_pts:
        r_max_x = max(p.x for p in r_hand_pts)
        hero_hand_len = max(r_max_x - r_hand_head.x, 0.12)
        ref_hand_len = max(ref["R_Index03"]["tail"].x - ref["R_Hand"]["head"].x, 0.12)
        hand_scale = max(0.75, min(1.30, hero_hand_len / ref_hand_len))
        print(f"  T-posed R_Hand span: wristX={r_hand_head.x:.3f} tipX={r_max_x:.3f} len={hero_hand_len:.3f} (scale={hand_scale:.3f})")
    else:
        hand_scale = 1.0

    finger_segments = {}
    ref_r_hand = ref["R_Hand"]["head"]
    ref_l_hand = ref["L_Hand"]["head"]
    hero_r_hand = ebones["R_Hand"].head.copy()
    hero_l_hand = ebones["L_Hand"].head.copy()

    for side, hero_h, ref_h in [("R_", hero_r_hand, ref_r_hand), ("L_", hero_l_hand, ref_l_hand)]:
        for f_name in FINGER_NAMES:
            parent_name = side + "Hand"
            for seg in (1, 2, 3):
                bname = f"{side}{f_name}{seg:02d}"
                rinfo = ref[bname]
                h_rel = (rinfo["head"] - ref_h) * hand_scale
                t_rel = (rinfo["tail"] - ref_h) * hand_scale
                if side == "L_":
                    r_bname = f"R_{f_name}{seg:02d}"
                    rr = ref[r_bname]
                    rh = (rr["head"] - ref_r_hand) * hand_scale
                    rt = (rr["tail"] - ref_r_hand) * hand_scale
                    h_pos = mathutils.Vector((hero_h.x - rh.x, hero_h.y + rh.y, hero_h.z + rh.z))
                    t_pos = mathutils.Vector((hero_h.x - rt.x, hero_h.y + rt.y, hero_h.z + rt.z))
                else:
                    h_pos = mathutils.Vector((hero_h.x + h_rel.x, hero_h.y + h_rel.y, hero_h.z + h_rel.z))
                    t_pos = mathutils.Vector((hero_h.x + t_rel.x, hero_h.y + t_rel.y, hero_h.z + t_rel.z))

                eb = ebones.new(bname)
                eb.parent = ebones[parent_name]
                eb.head = h_pos
                seg_len = max((t_pos - h_pos).length, 0.018)
                eb.tail = eb.head + rinfo["y_axis"] * seg_len
                eb.align_roll(rinfo["z_axis"])
                finger_segments[bname] = (eb.head.copy(), eb.tail.copy())
                parent_name = bname

    # Step 7B: Add 8x4 = 32 Dedicated Skirt Cloth Bones parented to Pelvis!
    print("Step 7B: Adding 8x4 = 32 dedicated skirt cloth bones parented to Pelvis...")
    pelvis_eb = ebones["Pelvis"]
    waist_y = pelvis_eb.head.y
    skirt_chain_bones = {}  # chain_name -> [(bone_name, head, tail), ...]
    seg_dz = (SKIRT_TOP_Z - SKIRT_BOT_Z) / float(SKIRT_SEGMENTS)

    for cname, ang_deg, rx_top, ry_top, flare_rad in SKIRT_CHAINS:
        rad = math.radians(ang_deg)
        dir_x = math.sin(rad)
        dir_y = math.cos(rad)
        outward = mathutils.Vector((dir_x, dir_y, 0.0)).normalized()
        parent_eb = pelvis_eb
        chain_list = []
        for s in range(SKIRT_SEGMENTS):
            bname = f"{cname}_{s + 1:02d}"
            f0 = float(s) / float(SKIRT_SEGMENTS)
            f1 = float(s + 1) / float(SKIRT_SEGMENTS)
            z0 = SKIRT_TOP_Z - s * seg_dz
            z1 = SKIRT_TOP_Z - (s + 1) * seg_dz
            # Slight graceful outward hang so bone rest pose sits cleanly inside the draped robe
            r0_x = rx_top + flare_rad * f0
            r0_y = ry_top + flare_rad * f0
            r1_x = rx_top + flare_rad * f1
            r1_y = ry_top + flare_rad * f1
            h_pos = mathutils.Vector((dir_x * r0_x, waist_y + dir_y * r0_y, z0))
            t_pos = mathutils.Vector((dir_x * r1_x, waist_y + dir_y * r1_y, z1))
            eb = ebones.new(bname)
            eb.parent = parent_eb
            eb.head = h_pos
            eb.tail = t_pos
            eb.align_roll(outward)
            chain_list.append((bname, h_pos.copy(), t_pos.copy()))
            parent_eb = eb
        skirt_chain_bones[cname] = chain_list

    bpy.ops.object.mode_set(mode='OBJECT')

    # Step 8A: Distribute smooth finger vertex weights from L_Hand & R_Hand
    print("Step 8A: Distributing smooth finger vertex weights from L_Hand & R_Hand...")
    for bname in finger_segments:
        if bname not in mesh_obj.vertex_groups:
            mesh_obj.vertex_groups.new(name=bname)

    for side in ("L_", "R_"):
        hand_vg = mesh_obj.vertex_groups.get(side + "Hand")
        if hand_vg is None:
            continue
        wrist_x = arm_obj.data.bones[side + "Hand"].head_local.x
        side_sign = 1.0 if side == "R_" else -1.0
        side_fingers = [b for b in finger_segments if b.startswith(side)]
        knuckle_start = 0.042 * hand_scale
        knuckle_full = 0.072 * hand_scale
        weighted_count = 0
        for v in mesh_obj.data.vertices:
            hw = 0.0
            for g in v.groups:
                if g.group == hand_vg.index:
                    hw = g.weight
                    break
            if hw < 0.02:
                continue
            dist_out = (v.co.x - wrist_x) * side_sign
            if dist_out <= knuckle_start:
                continue
            t_blend = smoothstep(knuckle_start, knuckle_full, dist_out)
            scores = [(point_to_segment_dist(v.co, *finger_segments[bn]), bn) for bn in side_fingers]
            scores.sort(key=lambda item: item[0])
            top = scores[:2]
            inv_w = [1.0 / (d * d + 0.00018) for d, _ in top]
            s_inv = sum(inv_w)
            finger_budget = hw * t_blend
            rem_hand = hw * (1.0 - t_blend)
            hand_vg.add([v.index], rem_hand, 'REPLACE')
            for (_, bn), w in zip(top, inv_w):
                share = finger_budget * (w / s_inv)
                if share > 0.002:
                    mesh_obj.vertex_groups[bn].add([v.index], share, 'REPLACE')
            weighted_count += 1
        print(f"  {side}Hand finger vertices weighted smoothly: {weighted_count}")

    # Step 8B: Re-skin ALL lower-body cloth shells cleanly onto the 32 Skirt Cloth Bones (ZERO leg glue!)
    print("Step 8B: Re-skinning cloth shells cleanly onto 32 skirt cloth bones (zero leg weights)...")
    for chain_list in skirt_chain_bones.values():
        for bname, _, _ in chain_list:
            if bname not in mesh_obj.vertex_groups:
                mesh_obj.vertex_groups.new(name=bname)
    if "Pelvis" not in mesh_obj.vertex_groups:
        mesh_obj.vertex_groups.new(name="Pelvis")

    # Pre-build ordered angular lookup for Left coat side & Right coat side
    # Both front slit AND center-back slit stay cleanly separated so left/right tails flutter independently!
    left_coat_chains = [("Skirt_FL", -38.0), ("Skirt_L", -90.0), ("Skirt_BL", -132.0), ("Skirt_BCL", -164.0)]
    right_coat_chains = [("Skirt_FR", +38.0), ("Skirt_R", +90.0), ("Skirt_BR", +132.0), ("Skirt_BCR", +164.0)]

    pelvis_vg = mesh_obj.vertex_groups["Pelvis"]
    all_vgs = mesh_obj.vertex_groups

    def get_vertical_seg_weights(z):
        """Return 2 smooth vertical segment indices (0..SKIRT_SEGMENTS-1) and normalized weights."""
        # Map SKIRT_TOP_Z..SKIRT_BOT_Z -> 0.0 .. SKIRT_SEGMENTS - 1.0
        u = (SKIRT_TOP_Z - z) / max(SKIRT_TOP_Z - SKIRT_BOT_Z, 1e-4) * float(SKIRT_SEGMENTS - 1)
        u = max(0.0, min(float(SKIRT_SEGMENTS - 1) - 1e-4, u))
        i0 = int(math.floor(u))
        i1 = min(SKIRT_SEGMENTS - 1, i0 + 1)
        frac = u - float(i0)
        # Smooth cubic blend between segments
        w1 = frac * frac * (3.0 - 2.0 * frac)
        return [(i0, 1.0 - w1), (i1, w1)]

    skinned_cloth = 0
    for vi, grp in vert_cloth_group.items():
        v = mesh_obj.data.vertices[vi]
        p = v.co
        # Clear ALL existing vertex weights on this cloth vertex (completely detaches from thighs/calves!)
        for vg in list(v.groups):
            all_vgs[vg.group].remove([vi])

        # Smooth waist anchor blend: Z >= 0.96 -> 100% Pelvis, Z <= 0.87 -> 100% Skirt cloth chains
        cloth_w = smoothstep(0.97, 0.86, p.z)
        pelvis_w = 1.0 - cloth_w

        # Choose angular chain weights based on cloth group (preserving front slit cleanly!)
        chain_weights = {}
        if grp == "apron":
            chain_weights["Skirt_F"] = 1.0
        else:
            ang = math.degrees(math.atan2(p.x, p.y - waist_y))  # -180..+180
            if p.x < 0.0:
                # Left coat/ribbon/tassel -> interpolate strictly along left_coat_chains (never bridges front slit!)
                a = min(-38.0, ang) if ang <= 0.0 else -180.0
                # Find bracketing pair in descending angle order [-38, -90, -138, -180]
                if a >= -38.0:
                    chain_weights["Skirt_FL"] = 1.0
                else:
                    for k in range(len(left_coat_chains) - 1):
                        n0, a0 = left_coat_chains[k]
                        n1, a1 = left_coat_chains[k + 1]
                        if a0 >= a >= a1:
                            t = (a0 - a) / max(a0 - a1, 1e-4)
                            t = t * t * (3.0 - 2.0 * t)
                            chain_weights[n0] = 1.0 - t
                            chain_weights[n1] = t
                            break
                    if not chain_weights:
                        chain_weights["Skirt_BCL"] = 1.0
            else:
                # Right coat/ribbon/tassel -> interpolate strictly along right_coat_chains
                a = max(+38.0, ang) if ang >= 0.0 else +180.0
                if a <= 38.0:
                    chain_weights["Skirt_FR"] = 1.0
                else:
                    for k in range(len(right_coat_chains) - 1):
                        n0, a0 = right_coat_chains[k]
                        n1, a1 = right_coat_chains[k + 1]
                        if a0 <= a <= a1:
                            t = (a - a0) / max(a1 - a0, 1e-4)
                            t = t * t * (3.0 - 2.0 * t)
                            chain_weights[n0] = 1.0 - t
                            chain_weights[n1] = t
                            break
                    if not chain_weights:
                        chain_weights["Skirt_BCR"] = 1.0

        seg_weights = get_vertical_seg_weights(p.z)
        final_w = {}
        if pelvis_w > 0.005:
            final_w["Pelvis"] = pelvis_w
        for cname, cw in chain_weights.items():
            if cw < 0.005:
                continue
            for seg_idx, sw in seg_weights:
                w = cloth_w * cw * sw
                if w > 0.005:
                    bn = f"{cname}_{seg_idx + 1:02d}"
                    final_w[bn] = final_w.get(bn, 0.0) + w

        # Keep top 4 influences and normalize strictly to 1.000 (glTF standard!)
        top4 = sorted(final_w.items(), key=lambda kv: kv[1], reverse=True)[:4]
        s_tot = sum(w for _, w in top4)
        if s_tot > 1e-6:
            for bn, w in top4:
                all_vgs[bn].add([vi], w / s_tot, 'REPLACE')
        else:
            pelvis_vg.add([vi], 1.0, 'REPLACE')
        skinned_cloth += 1
    print(f"  Re-skinned {skinned_cloth} cloth vertices cleanly onto skirt chains")

    # Step 9: Rig integrity, symmetry & chain continuity audit!
    print("Step 9: Running final rig integrity, symmetry & leg continuity audit...")
    bones = arm_obj.data.bones
    expected_total = 71 + len(SKIRT_CHAINS) * SKIRT_SEGMENTS
    print(f"  Total exported bones: {len(bones)} (expected {expected_total}: 71 body+fingers + 32 skirt)")
    missing = [bn for bn in ref if bn not in bones]
    print(f"  Missing Ranger71 ref bones: {missing}")

    max_mid_err = max(abs(bones[bn].head_local.x) for bn in midline_bones if bn in bones)
    max_sym_err = 0.0
    for bn in bones.keys():
        if bn.startswith("L_"):
            rn = "R_" + bn[2:]
            if rn in bones:
                lh, rh = bones[bn].head_local, bones[rn].head_local
                err = max(abs(lh.x + rh.x), abs(lh.y - rh.y), abs(lh.z - rh.z))
                max_sym_err = max(max_sym_err, err)

    max_axis_deg = 0.0
    for bn in ref:
        if bn in bones:
            m3 = bones[bn].matrix_local.to_3x3().normalized()
            y_cur = (m3 @ mathutils.Vector((0.0, 1.0, 0.0))).normalized()
            z_cur = (m3 @ mathutils.Vector((0.0, 0.0, 1.0))).normalized()
            dy_deg = math.degrees(math.acos(max(-1.0, min(1.0, y_cur.dot(ref[bn]["y_axis"])))))
            dz_deg = math.degrees(math.acos(max(-1.0, min(1.0, z_cur.dot(ref[bn]["z_axis"])))))
            max_axis_deg = max(max_axis_deg, dy_deg, dz_deg)

    # Verify zero lateral/forward local offset on L/R Calf & Foot!
    for bn in ("L_Calf", "L_Foot", "R_Calf", "R_Foot"):
        b = bones[bn]
        local_m = b.parent.matrix_local.inverted() @ b.matrix_local
        lp = local_m.to_translation()
        print(f"  Chain localPos {bn:8s}: ({lp.x:+.4f}, {lp.y:+.4f}, {lp.z:+.4f})")

    # Audit skirt vertex weights explicitly so ZERO cloth chains can ever be unweighted!
    vgs_by_idx = {vg.index: vg.name for vg in mesh_obj.vertex_groups}
    skirt_vert_counts = {}
    for v in mesh_obj.data.vertices:
        if v.groups:
            top_name = vgs_by_idx[max(v.groups, key=lambda g: g.weight).group]
            if top_name.startswith("Skirt_"):
                prefix = "_".join(top_name.split("_")[:2])
                skirt_vert_counts[prefix] = skirt_vert_counts.get(prefix, 0) + 1
    print(f"  Skirt chain primary-weighted vertices: {skirt_vert_counts} (total={sum(skirt_vert_counts.values())})")

    zs_final = [v.co.z for v in mesh_obj.data.vertices]
    print(f"  Midline X max error:    {max_mid_err:.6f} m")
    print(f"  L/R symmetry max error: {max_sym_err:.6f} m")
    print(f"  Rest axis max error:    {max_axis_deg:.3f} deg (vs Ranger71)")
    print(f"  Final mesh height:      {max(zs_final) - min(zs_final):.3f} m (Z=[{min(zs_final):+.4f}, {max(zs_final):+.4f}])")

    # Step 10: Export clean GLB for Godot 4!
    os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    arm_obj.select_set(True)
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_skins=True,
        export_all_influences=False,
        export_def_bones=False,
        export_materials='EXPORT',
        export_image_format='AUTO',
        export_animations=False,
    )
    print(f"EXPORT_SUCCESS: {OUT_GLB} ({os.path.getsize(OUT_GLB) / (1024*1024):.2f} MB)")

if __name__ == "__main__":
    process_hero()
