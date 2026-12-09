extends StaticBody3D
@export var max_health := 100.0
var health := 100.0
var label: Label3D
var material: StandardMaterial3D
var flash := 0.0
var body_mesh: MeshInstance3D
var recoil := 0.0
var recoil_axis := Vector3.FORWARD
var hitstop_timer := 0.0
var shake_phase := 0.0
var flash_color := Color(1.0, 0.88, 0.48)
var stagger_remaining := 0.0
func _ready() -> void:
	collision_layer = 4
	collision_mask = 0
	material = StandardMaterial3D.new()
	material.albedo_color = Color("936342")
	material.emission_enabled = true
	material.emission = Color.BLACK
	material.emission_energy_multiplier = 0.0
	var mesh := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.23
	cylinder.bottom_radius = 0.3
	cylinder.height = 1.7
	body_mesh = mesh
	mesh.mesh = cylinder
	mesh.position.y = 0.85
	mesh.material_override = material
	add_child(mesh)
	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.3
	shape.height = 1.7
	collision.shape = shape
	collision.position.y = 0.85
	add_child(collision)
	label = Label3D.new()
	label.position.y = 2.1
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(label)
	health = max_health
	update_label()
func update_label() -> void:
	label.text = "Training  %d / %d" % [health, max_health]
func receive_hit(amount: float) -> void:
	health = maxf(0, health - amount)
	flash = 0.16
	recoil = 1.0
	flash_color = Color(1.0, 0.90, 0.55)
	update_label()
func apply_hit_reaction(impulse_dir: Vector3, knockback: float, hitstop_sec: float, tint: Color) -> void:
	hitstop_timer = maxf(hitstop_timer, hitstop_sec)
	var flat := Vector3(impulse_dir.x, 0.0, impulse_dir.z)
	if not flat.is_zero_approx():
		recoil_axis = flat.normalized()
	recoil = clampf(maxf(recoil, 0.95 + knockback * 0.25), 0.0, 1.8)
	flash_color = tint.lerp(Color.WHITE, 0.45)
	flash = maxf(flash, 0.15)
func apply_stagger(duration: float) -> void:
	stagger_remaining = maxf(stagger_remaining, duration)

func _process(delta: float) -> void:
	stagger_remaining = maxf(0.0, stagger_remaining - delta)
	flash = maxf(0, flash - delta)
	if hitstop_timer > 0.0:
		hitstop_timer = maxf(0.0, hitstop_timer - delta)
		shake_phase += delta * 170.0
		body_mesh.position = Vector3(sin(shake_phase) * 0.065, 0.85, cos(shake_phase * 1.3) * 0.055)
	else:
		body_mesh.position = body_mesh.position.lerp(Vector3(0.0, 0.85, 0.0), 1.0 - exp(-24.0 * delta))
		recoil = move_toward(recoil, 0.0, delta * (3.2 if stagger_remaining > 0.0 else 5.6))
	var tilt := sin(recoil * PI * 2.2) * recoil * 0.20
	body_mesh.rotation.x = recoil_axis.z * tilt
	body_mesh.rotation.z = -recoil_axis.x * tilt
	if flash > 0.0:
		var glow := clampf(flash / 0.16, 0.0, 1.0)
		material.albedo_color = Color("936342").lerp(Color.WHITE, glow * 0.85)
		material.emission = flash_color
		material.emission_energy_multiplier = 3.8 * glow
	else:
		material.albedo_color = Color("936342")
		material.emission = Color.BLACK
		material.emission_energy_multiplier = 0.0
	if health <= 0 and flash == 0:
		health = max_health
		update_label()
