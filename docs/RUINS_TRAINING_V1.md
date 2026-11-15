# 遗迹试炼 V1

Godot 4.7.2 项目默认入口为 [遗迹试炼](../Loopbound/scenes/training/ruins_training_field.tscn)。按 F6 可在编辑器直接运行旧的 [木桩场](../Loopbound/scenes/test/combat_test_arena.tscn)。实机按 **F5** 重开；WASD移动，Shift 奔跑，空格翻滚，鼠标转向，Alt 自由看，滚轮缩放，左键或 J 连击，Q 突进斩，E 回旋斩，R 剑气贯刺。

遗迹位于松林边缘。磨损石坪和平整碎草带留出约 29 × 34 m 的活动范围，较高的拱门与树木位于边缘，中心没有遮挡。石构件与大块碎石有碰撞，场地边界阻止出界但不截断镜头。玩家出生在南侧，守卫在北侧；原地可观察待机，向前走触发发现和追击。

[守卫](../Loopbound/scenes/enemies/ruins_guard.tscn)可独立实例化；宿主向其 `target` 传入玩家，连接 `attack_resolved` 处理伤害。守卫使用原有武器层和受击接口，带前摇地环、受击动作、短暂闪色、生命条和死亡动作。死亡后立即从伤害层移除，保留尸体到重开。玩家受击一次扣 20 HP，翻滚状态不受该攻击伤害。场景在任意一方落败后给出重开提示。

## 第三方资源

| 用途 | 资源及作者 | 用到的文件/片段 | 授权 |
| --- | --- | --- | --- |
| 环境、材质 | Kenney，[Fantasy Town Kit 2.0](https://kenney.nl/assets/fantasy-town-kit)，[作者的 ZIP](https://opengameart.org/sites/default/files/kenney_fantasy-town-kit_2.0.zip) | 圆门 `wall-doorway-round`、残墙 `wall-broken`、石柱 `pillar-stone`、岩石 `rock-large`、宽岩 `rock-wide`、两种松树 `tree-high` / `tree-high-crooked`、`lantern`，均为 GLB；配套 `Textures/colormap.png` | [随包许可证](../Loopbound/assets/environment/ruins/License.txt)：CC0 1.0，免费、可商用、不要求署名 |
| 敌人、武器、贴图、动画 | Kay Lousberg，[KayKit Skeletons](https://kaylousberg.itch.io/kaykit-skeletons)，[实际取用的官方 1.0 仓库版本](https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Skeletons-1.0/tree/15b62b9bad122f72926c10fb14d622c73819fa54) | `Skeleton_Warrior.glb`，`Skeleton_Blade.gltf` / `.bin`，`skeleton_texture.png`；模型内置 `Idle`、`Running_A`、`1H_Melee_Attack_Chop`、`Hit_A`、`Death_A`。另有 Godot 从 GLB 提取的同源角色贴图 | [随包许可证](../Loopbound/assets/enemies/skeleton/LICENSE.txt)：CC0 1.0，免费、可商用、不要求署名 |

也查找了 [Quaternius 遗迹包和 Blender 预览](https://quaternius.com/packs/ultimatemodularruins.html)、[Kenney Nature Kit](https://kenney.nl/assets/nature-kit) 与 [ambientCG 地面材质](https://ambientcg.com/view?id=Ground037)。Quaternius 的预览更适合看模块展示，仍需重排战斗空间；选用 Kenney 的一套现有模型及统一色表便于快速组合。地表石砖、草地和试炼圆纹由项目内的地面材质绘制。未使用这些候选包，也未新增外采音效。

来源和文件已登记在 [统一资产清单](../assets_source/ASSET_REGISTRY.json)；守卫动作也进入 [动画目录](../assets_source/AnimationLibrary/Catalog/animations.json)，五条实用动作在 JSON 中标记为 `pack: kaykit-skeletons`、`retarget: in_game`。

## 本轮文件

- 默认入口：`Loopbound/project.godot`（仅切换主场景），新增 `Loopbound/scenes/training/ruins_training_field.tscn`、`Loopbound/scripts/training/ruins_training.gd`。
- 敌人：新增 `Loopbound/scenes/enemies/ruins_guard.tscn`、`Loopbound/scripts/enemies/ruins_guard.gd`。
- 资源：新增 `Loopbound/assets/environment/ruins/`、`Loopbound/assets/enemies/skeleton/` 下表列模型、贴图、授权、本项目 `courtyard.gdshader` 及 Godot 导入元数据。
- 测试：新增 `Loopbound/tests/ruins_training.gd`，可跑断言或用 `-- --demo` 回放实机对局。新增脚本均含 Godot UID。
- 资产索引：新增 `assets_source/ASSET_REGISTRY.json`；更新 `AnimationLibrary/Tools/library.py` 以及 `Catalog/packs.json`、`reviews.json`、`animations.json`、`scan_cache.json`。动画目录重新扫描无报错。
- 文档：新增本文，更新 `docs/README.md` 入口。

## 运行验证

新场景固定 60 物理帧验证：玩家与守卫落地、行走与奔跑、追击和出刀、玩家掉血、翻滚避开、三段轻击逐段命中、突进斩命中、剑气在约 8 m 初始距离命中、回旋斩命中、死亡动作完成并移出伤害层、玩家落败、F5 复战、边界不掉落。录像走同一个 Godot 场景和实时战斗逻辑，通过模拟操作录下追击、对攻、翻滚、三技能和守卫死亡。

原木桩场的 `verify_combat.gd`、`dash_slash.gd`、`spin_slash.gd`、`energy_thrust.gd` 均通过。更早的 `phase_1.gd` 对原灰盒主场景有三项速度/位移阈值失败，含要求跑速 >5.5 而现有游侠跑速为 4.0；这轮未改动该场景、控制器或旧断言。

实机截图与录像位于本地 `local_previews/ruins_training/`。复跑集成测试：

```powershell
godot --headless --path Loopbound --fixed-fps 60 --script res://tests/ruins_training.gd
```

## 后续可优化

守卫直接追击并受视线约束，玩家借残墙绕到背面时可脱战；V1 没有绕路寻敌、第二招或进阶行为。骷髅包的原始卡通比例与游侠仍有风格差距；已调运行比例，且未替换模型。V1 普通移动可穿过守卫的受击体，突进斩沿用既有目标阻挡；后续若需要更强身体对抗，可独立拆分角色阻挡与伤害检测层。仅在本机 Forward+ 实机检查，未做低端 GPU 或导出包测试。



