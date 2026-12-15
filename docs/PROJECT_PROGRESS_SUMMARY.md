# 《回环》（LOOPBOUND）原始设计与开发进度总览

> 文档整理时间：2026-12-12  
> 对应仓库分支与提交：`main` @ `90fdd91`（与 `origin/main` 同步）

---

## 一、游戏原始核心设计

综合 [项目章程](PROJECT_CHARTER.md)、[第一阶段规格](PHASE_1_SPEC.md)、[美术方向](ART_BIBLE.md)、[决策记录](DECISIONS.md) 与 [主角视觉风格规范 V1.0](art/CHARACTER_VISUAL_STYLE.md)，本项目的最初定位与核心设计如下：

### 1. 产品定位与边界
- **类型与平台**：Windows PC **纯单机**第三人称 3D 动作 Roguelite。
- **操作与镜头**：首版采用键鼠操作、第三人称居中跟随摄像机（`SpringArm3D` 防穿墙 + 俯仰限位 + 滚轮缩放 + `Alt` 自由观察）。
- **明确排除项**：永久排除联机、服务器、同步、网络、房间大厅与多人数据。

### 2. 核心玩法支柱（《回环》的差异化机制）
1. **完整动作记录与时间分身重播**：记录玩家过去的位移、连击与技能行为，召唤“时间分身”以独立轮廓、透明度与时间拖影语言重播动作，与本体协同作战。
2. **元素形态与元素共鸣**：不同技能以鲜明的形态和材质语言区分元素属性，未来结合本体与时间分身触发多层次元素共鸣反馈。
3. **Roguelite 构筑与成长循环**：多阶段关卡/试炼、多样敌人与 Boss、遗物/装备/构筑词条选择、完整局内与局外成长及存档系统、正式 UI 体系。

### 3. 世界观、美术与主角规范
- **世界观与美术风格**：**东方幻想高品质风格化 3D**。强调清晰手绘感、体块阅读、人物精度与空间层次；避免写实 PBR 堆叠、过密金属雕饰或过度 Q 版卡通。
- **主角设定**：男性青年游侠，约 178cm、7.5 头身；米白色为主、深青蓝/墨蓝为辅、赭红点缀；简洁东方服饰配长剑兵器。

### 4. 技术基线
- **引擎与渲染**：Godot `4.7.2` + `Forward+` 渲染管线（支持 HDR Glow 与自定义着色器）。
- **资产管线**：Blender `5.2.2` 编辑源，工程目录位于 `Loopbound/`，规范与决策文档集中存放于仓库根目录 `docs/`。

---

## 二、当前整体开发进度（对照原始设计）

| 模块 | 当前状态 | 已完成内容 | 距离原设计的主要缺口 |
| --- | --- | --- | --- |
| **1. 基础移动与摄像机系统** | ✅ **已完成并精修** | WASD 相机相对移动、`Shift` 全方向自然奔跑转向与动态重心倾侧；`SpringArm3D` 平滑跟随、滚轮缩放、`Alt` 自由看；高速突进/滑步纵向阻尼稳态优化；自动化脚本防鼠标捕获保护（`--no-mouse-capture` / `--script` 自动跳过捕获） | 锁敌（Lock-on）视角、进阶镜头脚本演出 |
| **2. 主角模型与 71 骨动作系统** | ✅ **核心就绪** | 96,284 三角面青年游侠入库并扩展至 **71 骨（含双手 30 根手指骨）**；待机、走、跑、环顾、左右后移完整接入；握剑角度与腕部解剖对齐修复；**四向独立轻功滑步闪避（前/后/左/右独立姿态 + 后闪不转身 + 单步舒展滑行 + 云青残影）** | 主角正式三视图精修、姓名与背景设定、最终标志性武器造型待定 |
| **3. 普攻、技能与战斗手感** | ✅ **远超一期范围** | 共享武器碰撞检测 `weapon.gd`、统一技能基类 `active_sword_skill.gd`、输入缓冲、闪避取消、硬直/击退/受击闪光/卡肉顿帧；<br>• **三段轻击（左键 / `J`）**：前踏惯性、递增硬直与顿帧、银青剑光弧线与细碎火花<br>• **突进斩（`Q`）**：雷霆电青高速突刺、残影、地面焦痕、镜头减晃<br>• **回旋斩（`E`）**：玄墨银岚水墨笔锋龙卷 + 3D 银白风刃<br>• **剑气贯刺（`R`）**：绯红裂空黑体烈焰十字斩波 + 黑烟余烬<br>• **万剑归宗·冰（`F`）**：向后跃空悬停（参考图仙人合拢单膝微曲姿态 + 左手胸前道家剑诀结印）、68 柄递增加速插地棱面冰剑、`9.5m` 冰晶巨剑、全场 3D 冰屑大冰爆与分层音效 | [大招技能规划留档](ULTIMATE_SKILLS_ROADMAP.md) 中其余 3 个大招（斩月·空间断界、剑气化龙、霜华绝域）待实现；独立正式音效与配乐资产待替换当前变调复用音效 |
| **4. 场景与训练场** | 🟡 **单试炼场成型** | 默认入口 `Loopbound/scenes/training/valley_training_preview.tscn`（山谷古堡石坪、流水、植被、HDR Glow，已修复石台四缘高低差卡碰撞回台问题）；另有 `ruins_training_field.tscn` 与木桩场 `combat_test_arena.tscn`；本地存有未入库的 `jungle_court` 场景预研资源 | 缺少多房间/多关卡的 Roguelite 流程地图、场景切换与环境互动机制 |
| **5. 敌人与 AI** | 🟡 **单原型占位阶段** | 1 个近战原型敌人 `Loopbound/scenes/enemies/ruins_guard.tscn`（KayKit 骷髅守卫占位模型：警戒、追击、预警地环劈砍、受击硬直/击退/闪光、死亡与血条） | 缺少东方幻想风格正式敌人模型、远程/精英/Boss 敌人及多阶段招式 AI |
| **6. 核心机制：时间分身与回环** | ⬜ **尚未动工** | `dash_slash.gd` 已预留可传入录制方向施法的接口；`CombatVFX.spawn_afterimage` 已具备残影烘焙渲染基础 | **游戏核心卖点尚未开发**：动作与时间轴录制器、时间分身实体与回放驱动、独立时间轮廓与拖影视觉语言 |
| **7. 元素共鸣与 Roguelite 成长** | ⬜ **尚未动工** | 现有四个技能已形成清晰的四元素视觉区隔（雷 / 风墨 / 火 / 冰） | 元素附着与共鸣反应规则、技能冷却/能量循环、遗物/词条构筑系统、局内三选一 UI、局外成长与存档系统 |
| **8. 自动化测试与验证体系** | ✅ **基础扎实** | 已具备 `verify_combat.gd`、`tests/dash_slash.gd`、`tests/spin_slash.gd`、`tests/energy_thrust.gd`、`tests/frost_sword_rain.gd`、`tests/ruins_training.gd`、`tests/ranger_asset.gd` 等多套 headless 回归测试 | 随时间分身、元素共鸣与 Boss 战引入持续扩充集成测试 |

---

## 三、关键开发里程碑（Git 演进记录）

1. **`db244d6`** — 初始化 LOOPBOUND 工程与规范库，确立东方幻想世界观及主角视觉风格 V1.0。
2. **`f94c064` → `c5aa3bd` → `7ff75a7`** — 主角模型入库、骨架扩至 71 骨（含手指）、走跑重心精调与定向动作接入。
3. **`2a3a6eb`** — 集成山谷遗迹训练场、骷髅守卫原型及 `Q / E / R` 三个基础战斗技能。
4. **`c4c7623`** — 升级全局打击感、Forward+ HDR Glow 以及突进斩动作与雷霆特效。
5. **`cedc40c`** — 重构回旋斩（水墨风刃）与剑气贯刺（黑体烈焰）特效；全面优化移动奔跑、四向轻功滑步闪避 + 残影、握剑姿态、普攻手感与特效、突进斩镜头稳态、山谷石台边缘碰撞及防鼠标捕获；落地冰属性大招「万剑归宗」（`F`）及配套测试。
6. **`90fdd91`** — 新增 [ULTIMATE_SKILLS_ROADMAP.md](ULTIMATE_SKILLS_ROADMAP.md)，归档后续三个大招设计方案与通用验收规范。

---

## 四、当前项目结构速览

- **核心玩法与控制**：
  - `Loopbound/scripts/main.gd`（主场景构建与动画树装配）
  - `Loopbound/scripts/player/player_controller.gd`（移动、转向、四向滑步闪避、残影）
  - `Loopbound/scripts/animation/animation_driver.gd`、`wuxia_dodge_builder.gd`（动画混合与轻功闪避构建）
  - `Loopbound/scripts/camera/camera_controller.gd`（跟随、阻尼、震动/FOV 脉冲、自动化防捕获鼠标）
- **战斗与技能**：
  - `Loopbound/scripts/combat/player_combat.gd`、`weapon.gd`、`active_sword_skill.gd`、`sword_feedback.gd`、`combat_vfx.gd`
  - 技能实现：`dash_slash*.gd`（雷）、`spin_slash*.gd`（风墨）、`energy_thrust*.gd`（火）、`frost_sword_rain*.gd`（冰）
  - 专属着色器：`Loopbound/assets/vfx/{common,dash_slash,spin_slash,energy_thrust,frost_sword_rain}/`
- **场景与敌人**：
  - `Loopbound/scenes/training/valley_training_preview.tscn`（当前默认入口）
  - `Loopbound/scenes/training/ruins_training_field.tscn`、`Loopbound/scenes/test/combat_test_arena.tscn`
  - `Loopbound/scenes/enemies/ruins_guard.tscn`
- **自动化测试**：
  - `Loopbound/scripts/combat/verify_combat.gd`
  - `Loopbound/tests/{dash_slash,spin_slash,energy_thrust,frost_sword_rain,ruins_training,ranger_asset,phase_1}.gd`

---

## 五、下一步推进路线建议

当前底层角色控制、动作表现、打击感与技能特效管线已相当成熟，后续可按需求在两条主线中择一优先推进：

### 路线 A：落地《回环》核心玩法闭环（推荐优先验证玩法灵魂）
1. **动作录制与时间分身 V1**：录制过去 `4–6s` 的移动、普攻与技能输入/状态帧，触发回环后生成半透明时间轮廓分身重播协同输出。
2. **四元素附着与共鸣系统**：基于现有雷 / 风墨 / 火 / 冰四系技能，建立基础元素附着标记与共鸣反应（如冰+火融爆、冰+雷超导、风墨扩散），并与时间分身联动触发组合技。
3. **最小 Roguelite 循环**：波次刷怪 → 清场三选一词条/强化 → 冷却与能量资源循环 → 正式局内 HUD。

### 路线 B：继续扩展大招内容与 Boss 试炼体验
1. 按 [ULTIMATE_SKILLS_ROADMAP.md](ULTIMATE_SKILLS_ROADMAP.md) 依次实现 **斩月 · 空间断界**、**剑气化龙 · 苍龙破云**、**霜华绝域 · 冰莲绽裂**。
2. 升级敌人与 Boss 试炼：为守卫补充多段招式/破防机制，或引入东方幻想风格正式敌人/首个 Boss 原型与正式音效包。
