extends "res://scripts/training/ruins_training.gd"

const FORT := preload("res://assets/environment/jungle_court/modular-fort/modular_fort_01_1k.gltf")

func build_arena() -> void:
	open_combat_lane()
	place_gate()
	add_surface_collision($LostCity, true)
	add_surface_collision($Target)

	# Keep the combatants on the authored plaza and leave the render camera free.
	barrier(Vector3(-12.4, 1.1, -1.9), Vector3(0.3, 2.8, 19.2))
	barrier(Vector3(11.4, 1.1, -1.9), Vector3(0.3, 2.8, 19.2))
	barrier(Vector3(-0.5, 1.1, -11.5), Vector3(24, 2.8, 0.3))
	barrier(Vector3(-0.5, 1.1, 7.7), Vector3(24, 2.8, 0.3))

func build_camera() -> void:
	super.build_camera()
	camera_rig.distance = 4.1
	camera_rig.arm.spring_length = camera_rig.distance
	camera_rig.pitch.rotation_degrees.x = -9.0

func open_combat_lane() -> void:
	# Reuse the source props at the edge of the yard, outside the player-to-guard line.
	var placements := {
		"139-stone-brazier": Vector3(-7.4, 0.14, -5.35),
		"146-carved-stela-toppled": Vector3(-7.25, 0.14, 0.8),
		"181-stone-wall-collapsed": Vector3(-7.8, 0.14, 6.15),
		"182-stone-corner-pier": Vector3(-9.45, 0.14, 6.15),
	}
	for fragment in placements:
		var item := $LostCity.find_child("*" + fragment, true, false) as Node3D
		if item:
			item.global_position = placements[fragment]

func place_gate() -> void:
	var kit := FORT.instantiate() as Node3D
	var gate := kit.find_child("modular_fort_01_wall_thin_gate_01", true, false) as Node3D
	if gate == null:
		push_error("Jungle court preview could not find the fort gate module.")
		kit.free()
		return
	gate.get_parent().remove_child(gate)
	kit.free()
	$GatePlacement.add_child(gate)
	gate.position = Vector3.ZERO
	add_surface_collision(gate)

func add_surface_collision(root: Node3D, skip_foliage := false) -> void:
	# One static mesh body preserves joints and stairs without filling the doorways.
	var faces := PackedVector3Array()
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.push_front(root)
	var to_root := root.global_transform.affine_inverse()
	for item in meshes:
		var mesh_instance := item as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		if skip_foliage and is_foliage(mesh_instance):
			continue
		var local := to_root * mesh_instance.global_transform
		var mesh_faces := mesh_instance.mesh.get_faces()
		for point in mesh_faces:
			faces.push_back(local * point)
	if faces.is_empty():
		return
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	var body := StaticBody3D.new()
	body.name = "SurfaceCollision"
	body.add_child(collider)
	root.add_child(body)

func is_foliage(mesh_instance: MeshInstance3D) -> bool:
	var group_name := String(mesh_instance.get_parent().name)
	for fragment in ["fern", "undergrowth", "vine-curtain", "moss-draped", "palm-sapling"]:
		if fragment in group_name:
			return true
	return false
