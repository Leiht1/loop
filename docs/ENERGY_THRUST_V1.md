# 剑气贯刺 V1

在 Godot 4.7.2 打开战斗训练场。出生时面向远处木桩，按 **R** 施放。按 **F6** 在正常速度和四分之一速度之间切换。右臂沿身体右上至左下斜砍，0.50 秒时从剑尖沿施放朝向放出剑气，约 0.92 秒收招。施放期间锁定朝向，0.18 秒后可用空格闪避。释放前闪避会取消剑气，已经发射的剑气独立飞行。

初始调参为 零冷却、29 米/秒飞行速度、从剑尖起 14 米射程、50 点伤害和 0.23 秒硬直。剑气穿过多个敌人，每个敌人只结算一次，墙体会截断飞行。木桩位于出生点前约 9 米。

## 动作和特效来源

- Cosindra 在线可商用的左手刺击候选需要账号下载。项目采用本地 AnimationLibrary 中 Quaternius UAL2 的右手单手剑 Sword_Dash，从现有 Ranger71 重定向版本取弓步姿势，离线烘焙举剑、斜砍和恢复，沿用右手武器挂点及握剑手指。 [Cosindra 下载与授权](https://cosindra.ai/motionsmith/motions/sword-thrust-left-hand) · [Quaternius UAL2 CC0](https://quaternius.itch.io/universal-animation-library-2)
- Inspiredsloth 的 CC0 Projectile Effects 提供二维弹道候选。实装采用已有的 Kenney CC0 星火贴图及 Godot 空间材质。蓄力用向心粒子与收缩光环，飞行用交叉能量面、白核、蓝色边缘和双层世界空间拖尾，出剑、命中和射程终点使用不同强度的闪光、扩张环和粒子。 [二维候选](https://inspiredsloth.itch.io/projectile-effects) · [Kenney CC0](https://kenney.nl/assets/particle-pack)

[动作资源](../Loopbound/assets/animations/EnergyThrust.tres) · [离线烘焙脚本](../assets_source/characters/ranger/bake_energy_thrust.gd) · [技能回归脚本](../Loopbound/tests/energy_thrust.gd)

在 Loopbound 下运行离线烘焙脚本可更新现有动作资源。

    godot --headless --path . --script ../assets_source/characters/ranger/bake_energy_thrust.gd

运行技能回归。

    godot --headless --path . --script tests/energy_thrust.gd
