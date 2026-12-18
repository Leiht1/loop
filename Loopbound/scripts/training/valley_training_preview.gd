extends "res://scripts/training/ruins_training.gd"

## 主入口训练场（valley_training_preview.tscn）：
## 复用基类工业级暗色 VFX 特效测试场（暗碳灰玄武岩 1m 虚线网格 + 1/2/3/4/5/10m 刻度环与标尺、
## -65° 冷月低照度主光 + ACES 暗夜环境光、外围暗色玄武岩剪影与 360° 虚化黑幕、地面专属 Decal 层），
## 并完整保留本场景的出生点、相机距离、战斗判定、守卫 AI、弹反、连招与 HUD。

func build_arena() -> void:
	super.build_arena()

func build_camera() -> void:
	super.build_camera()
	camera_rig.pitch.rotation_degrees.x = -6.0
	camera_rig.distance = 4.5
	camera_rig.arm.spring_length = 4.5
