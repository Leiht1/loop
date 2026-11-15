# 突进斩 V1

在 Godot 中运行 `Loopbound/project.godot`，在现有训练场面向木桩并按 **Q**。默认前进 **4.5 m**，撞到墙或木桩时提前停止。普通轻击为 25，突进斩为 **45**（1.8 倍），每次施放对每个目标结算一次。正式游戏当前冷却为 **0 秒**，收招后可立即再次按 Q。距离、倍率与粒子数量及颜色均可在对应脚本的导出参数中调整。

| 物理时间 | 行为 |
| --- | --- |
| 0.00–0.10 s | 锁定朝向、收剑起手 |
| 0.10–0.32 s | 碰撞约束的突进，实际发生水平位移时发射冷色拖尾 |
| 0.35–0.49 s | 共用刀刃扫掠查询，打开剑光，命中时播放受击反馈和火花 |
| 0.49–0.78 s | 回收剑势，混合回移动或待机 |
| 0.78 s 后 | 恢复普通攻击和闪避；普通攻击完整恢复后可以施放 |

默认冲步前半段走约 1 米，后半段加速走完余下约 3.5 米，再减速落脚。刀刃在冲步结束后开始横扫。刀刃接近目标时加速扫过，随后减速收势。冲步的脚后扬尘贴地扩张，使用噪声塑形和场景深度淡化边缘。剑身电弧带分叉、白热亮芯和局部蓝色照明。剑弧宽度随剑尖速度变化，带细纹、冷蓝外缘和白热刀锋。命中叠加局部闪光、破碎冲击环、沿挥斩方向飞散的火花与跟随镜头震动。

冲步时右臂横收至左胸前，剑尖朝左后方。右手掌心朝下，横扫期间保持同一握姿。到位后右肩与大臂先打开，小臂随后伸展，将刀刃沿胸甲外侧从更靠左的位置扫到右侧。锁骨、右大臂、小臂和手腕使用烘焙的关键帧 `Loopbound/assets/animations/DashSlashCrossGuard.tres`，运行时沿用原有握剑骨骼挂点。

## 记录与重播接口

每个角色的 `Combat/DashSlash` 管理独立施放编号、朝向、时间与冷却。`try_cast(direction)` 走同一套施放门槛、动作、位移、命中判定和特效。`started` 给出物理帧、起点和方向，`hit` 给出物理帧、相对时间、目标和命中点，`ended` 给出物理帧和技能时长。每次施放的去重由武器查询持有。未来重播者可按记录方向调用施放入口，由其自身武器与特效实例执行。

## 实时预览

在 Godot 打开 `res://scenes/test/dash_slash_preview.tscn` 并按 F6。点击「重播突进斩」会复位角色和木桩并立即施放，默认使用游戏跟随镜头，可切换原速、1/2 速、1/4 速与侧面视角。也可以在训练场按 Q 手动试招。下列 AVI 是初版归档，当前动作与特效以实时预览场景为准。

## 初版录像归档

- [动作预览（半速）](../local_previews/dash_slash/motion.avi)
- [粒子与剑光（原速）](../local_previews/dash_slash/effects.avi)
- [实机演示（原速）](../local_previews/dash_slash/gameplay.avi)
- [木桩命中（半速）](../local_previews/dash_slash/hit.avi)
- [自动验证日志](../local_previews/dash_slash/verification.log)
- [动作和特效资产登记](../assets_source/AnimationLibrary/Catalog/dash_slash_v1.json)

录像由 Godot 实际运行训练场并录制，使用脚本触发与玩家相同的输入动作。动作预览隐藏粒子和木桩。训练场木桩显示 100 → 55，实机录像演示冷却期间重复请求及接续普通攻击和闪避。已有敌对目标接口为第 3 物理层上的 `receive_hit(amount)`，命中验证使用训练木桩。

在项目目录可用 `godot --headless --script res://tests/dash_slash.gd` 和 `godot --headless --script res://scripts/combat/verify_combat.gd` 重跑。

## 文件清单

| 路径（相对 loop） | 变更 |
| --- | --- |
| `Loopbound/project.godot` | 增加 Q 键输入映射 |
| `Loopbound/scripts/player/player_controller.gd` | 接受技能输入并让出技能期间的位移控制 |
| `Loopbound/scripts/combat/player_combat.gd` | 注册动作，统一推进技能与武器物理帧 |
| `Loopbound/scripts/combat/weapon.gd` | 共用判定增加施放倍率、障碍遮挡与命中目标信号 |
| `Loopbound/scripts/combat/sword_feedback.gd` | 突进斩剑光 |
| `Loopbound/scripts/combat/arena.gd` | 训练场操作提示 |
| `Loopbound/scripts/combat/dash_slash.gd` | 施放、碰撞位移、阶段与记录事件 |
| `Loopbound/scripts/combat/dash_slash_effects.gd` | 突进拖尾与命中火花 |
| `Loopbound/assets/animations/DashSlashBake.glb` | Ranger71 动作导出 |
| `Loopbound/assets/vfx/dash_slash/` | Kenney 贴图、许可证、剑弧与命中冲击着色器 |
| `Loopbound/assets/animations/DashSlashCrossGuard.tres` | 横胸持剑和大幅横扫的右臂关键帧 |
| `Loopbound/scenes/test/dash_slash_preview.tscn` 与 `Loopbound/scripts/combat/dash_slash_preview.gd` | 实时预览，默认游戏跟随视角 |
| `Loopbound/tests/dash_slash.gd` | 技能验证 |
| `assets_source/AnimationLibrary/Retargeted/anim-cbaf059c55f2d2e37444b453-Ranger71.*` | Blender 候选及重定向记录 |
| `assets_source/AnimationLibrary/Catalog/{animations,reviews,dash_slash_v1}.json` | 动画索引、验收记录及资源清单 |
| `docs/{ANIMATION_LIBRARY,DASH_SLASH_V1}.md` | 文档入口与交付 |
| `local_previews/dash_slash/` | 本地录像与验证日志 |

Godot 随新脚本和导入素材生成对应的 `.uid` / `.import` 文件。

