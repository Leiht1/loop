# SPDX-License-Identifier: Apache-2.0
# Attach this to a MeshInstance3D with a QuadMesh and a ShaderMaterial.
extends MeshInstance3D

@export var speed := 1.0
@export var playing := true
var age := 0.0
var effect: ShaderMaterial

func _ready() -> void:
    var source := get_active_material(0) as ShaderMaterial
    if source == null:
        push_error("Assign the Eteru VFX ShaderMaterial to this QuadMesh first.")
        set_process(false)
        return
    effect = source.duplicate() as ShaderMaterial
    material_override = effect
    seek(age)

func seek(seconds: float) -> void:
    age = maxf(0.0, seconds)
    if effect != null:
        var span := maxf(0.000001, float(effect.get_shader_parameter("duration_seconds")))
        if effect.get_shader_parameter("looping"):
            age = fposmod(age, span)
        else:
            age = minf(age, span)
        effect.set_shader_parameter("age_seconds", age)

func restart() -> void:
    seek(0.0)
    playing = true

func _process(delta: float) -> void:
    if playing:
        seek(age + delta * speed)
