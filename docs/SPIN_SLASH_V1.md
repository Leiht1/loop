# 回旋斩 · 刀刃风暴版

在 Godot 4.7.2 运行 `res://scenes/test/combat_test_arena.tscn`，进入回旋斩训练区，站到木桩中央按 **E**。

| 时间 | 动作与特效 |
| --- | --- |
| 0–1 秒 | 双手抬剑，角色开始加速，螺旋风墙和刀光渐入 |
| 1–4 秒 | 原地持续旋转，每秒 1.5 圈，刀刃扫掠有效 |
| 4–5 秒 | 减速、落剑，风墙和刀光渐隐 |

三条独立的螺旋风带勾勒旋涡。风雾使用空间密度采样，腰胸高度最浓，越往上越疏。场景深度裁掉墙面和木桩后方的雾，刀锋转到近侧时会照亮局部。褐色地尘在离地约 2.5 厘米的同一平面内混合，从错开的起点分别向外扩散、减速、消散。地尘使用自己的时钟，高处的风带、刀弧和高速碎屑沿旋涡运动。

旋转阶段每次命中 10 点，单个目标的两次命中间隔至少 0.50 秒。硬直 0.30 秒，默认无冷却，收招后可立即再次施放，1 秒后可用空格取消。判定沿横向刀光扫掠。

## 验收

四个近距离木桩分别受到 5、4、4、5 次伤害，2.5 米处对照木桩无伤。特效录像在 Godot Forward+ 下实录，启动时关闭鼠标捕获。

- [特效实录](../local_previews/spin_slash/effects.avi) · [跟随镜头实机](../local_previews/spin_slash/gameplay.avi)
- [正面](../local_previews/spin_slash/front.avi) · [侧面](../local_previews/spin_slash/side.avi) · [45°](../local_previews/spin_slash/angle45.avi)
- [回旋斩日志](../local_previews/spin_slash/test-spin_slash.log) · [突进斩日志](../local_previews/spin_slash/test-dash_slash.log) · [普通战斗日志](../local_previews/spin_slash/test-verify_combat.log)

## 资源与文件

视觉参考包括 Blizzard 对 Whirlwind 刀光、地尘与可读性的拆解，以及 Epic 的实时体积云采样说明。项目的体积雾使用自写的程序化密度场。[Diablo IV 特效拆解](https://news.blizzard.com/en-us/article/23746639/diablo-iv-quarterly-updatedecember-2021) · [Epic 体积云](https://dev.epicgames.com/documentation/en-us/unreal-engine/volumetric-cloud-component-in-unreal-engine)

举剑姿态基于项目 Ranger71 站姿和 Quaternius 的 CC0 剑连击姿态，叠加双臂姿态修正和转身关键帧。原包与重定向路径见[资源登记](../assets_source/AnimationLibrary/Catalog/spin_slash_v1.json)。[Quaternius 发行页](https://quaternius.com/packs/universalanimationlibrary2.html)

风墙与多层刀弧是项目制作的网格和着色器。命中火花沿用 Kenney CC0 贴图，尘埃与命中闪光沿用项目材质。[Kenney Particle Pack](https://kenney.nl/assets/particle-pack)

- `Loopbound/assets/animations/SpinSlash.tres` 更新为 5 秒双手姿态与根骨转身动画。
- `Loopbound/scripts/combat/spin_slash.gd` 更新施放时序，并向特效传入动作转角。
- `Loopbound/scripts/combat/spin_slash_effects.gd` 更新风墙、三层刀光和贴地粒子。
- `Loopbound/assets/vfx/spin_slash/` 新增风墙着色器，更新刀光着色器。
- `Loopbound/tests/spin_slash.gd` 更新新节奏、旋转和消散验收。
- `assets_source/AnimationLibrary/Catalog/` 更新回旋斩登记和动画索引。
- `local_previews/spin_slash/` 更新烘焙与录制脚本、录像、截图和验证日志。

