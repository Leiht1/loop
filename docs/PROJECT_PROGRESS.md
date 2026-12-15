# 《回环》LOOPBOUND 项目当前进度报告

> **更新日期**：2026-12-15  
> **当前分支 / 基线提交**：`main` @ `976acc5`（本地含战斗系统 Phase 1–3 未提交改动，全部 13 项自动化测试已通过）  
> **引擎与渲染**：Godot 4.7（Forward+，GodotPhysics3D + 物理插值开启）  
> **默认主场景**：`Loopbound/scenes/training/valley_training_preview.tscn`  
> **项目定位**：Windows PC 纯单机第三人称 3D 东方幻想动作 Roguelite（键鼠操作、居中跟随镜头）

---

## 一、总体进度概览

项目已从早期灰盒控制原型演进为具备**高品质仙侠主角、实时织锦布料物理、统一动作取消与输入缓冲框架、数据驱动双武器实时切换（直剑 / 长刀）、直剑 5 段连招 + 7 技能、长刀 3 段重斩 + Hit-Confirm + 闪避派生 + 3 个无属性技能、以及肉鸽附魔与时间分身预留接口**的可玩动作系统原型。

| 模块领域 | 当前状态 | 关键成果摘要 |
|---|---|---|
| 角色资产与物理 | 已完成 V2 换模 | 仙侠主角 `xianxia_hero.glb`（身高 1.84m）+ 9 链 36 骨实时 Verlet 长袍布料物理 |
| 移动、镜头与闪避 | 已完成并升级 | 走/跑/四向轻功滑行闪避、按武器自适应奔跑持握（直剑反手拖剑 `-38°` / 长刀侧后拖刀 `-26°`）、居中弹簧臂镜头 + 震动/FOV |
| **动作取消与手感框架（Phase 1）** | **已完成** | `ActionCancelProfile` 统一取消窗口、全局优先级输入缓冲（顿帧不吞键）、`0.08–0.12s` 短淡出、WASD 惯性移动软取消、Hit-Confirm 与霸体窗 |
| **双武器架构与预留钩子（Phase 2）** | **已完成** | `WeaponData` 资源驱动、`equip_weapon` + `1/2/Tab` 战斗中实时切换（接入取消门禁）、`element_type` / `hit_landed` 信号 / `last_executed_skill_record` |
| **直剑战斗套件** | 已迁移至 `WeaponData` | 青冥直剑 `straight_sword.tres`：5 段动捕连招（闪避保段）+ 7 个主动技能（`Q/E/R/F/G/T/V`） |
| **长刀战斗套件（Phase 3）** | **已完成原型** | 玄铁长刀 `long_blade.tres`（CC0 太刀模型 + 7 个 CC0 成品重定向动作）：3 段重斩（`1.2/1.6/2.5x`，`70/90/120ms` 顿帧 + Hit-Confirm）、闪避拔刀上挑派生（`1.3x`）+ 3 个无属性冷钢技能（`Q/E/F`） |
| 训练场景与敌人 | 已完成原型 | 山谷遗迹试炼场（HDR 日光、石台、瀑布、遗迹、树林）+ 遗迹守卫（五状态 AI / 受击反馈） |
| 自动化回归测试 | **13 / 13 通过** | 覆盖基础移动、训练场、直剑 5 连招与 7 技能、取消流（Phase 1）、武器切换与钩子（Phase 2）、长刀完整战斗（Phase 3） |
| Roguelite 核心循环 | 接口已就绪 | 已预留技能附魔 `element_type`、全局 `hit_landed` 与 `last_executed_skill_record`，待进入 Phase 4 玩法实装 |

> 战斗系统三阶段详细架构、取消窗口参数表与开源资产溯源见专项报告：[COMBAT_SYSTEM_PHASE1_3_PROGRESS.md](COMBAT_SYSTEM_PHASE1_3_PROGRESS.md)。

---

## 二、开发里程碑演进

1. **`db244d6` 初始化与规范建库**：搭建 Godot 工程、规范文档体系（`docs/`）与第一阶段灰盒控制。
2. **`f94c064` → `c5aa3bd` 角色与骨架基线**：完成游侠原型绑定、6 动作重定向与 71 骨握拳/武器挂点基准方案。
3. **`7ff75a7` → `2a3a6eb` 战斗与山谷训练场接入**：落地方向移动、武器握持校正、山谷试炼场、骷髅遗迹守卫与早期战斗技能。
4. **`c4c7623` → `cedc40c` 打击感与首批终极技**：强化全局命中顿帧/反馈、Forward+ HDR Glow、四向轻功闪避与「万剑归宗（`F`）」。
5. **`976acc5` 主角换模与直剑全技能**：上线仙侠主角 + 36 骨布料物理、青冥直剑、5 段动捕连招与三大终极技（`G/T/V`）。
6. **2026-12-15 战斗系统 Phase 1（动作取消与流畅衔接）**：引入 `ActionCancelProfile`、全局优先级输入缓冲、WASD 移动软取消（保留惯性 + 短淡出）、Hit-Confirm 解锁与霸体窗机制。
7. **2026-12-15 战斗系统 Phase 2（双武器数据架构与钩子）**：建立 `WeaponData` 体系、迁移直剑配置、实现 `equip_weapon` 与 `1/2/Tab` 实时切换（硬锁帧防穿帮），并落地技能附魔 `element_type`、统一命中信号 `hit_landed` 与上一招记录器 `last_executed_skill_record`。
8. **2026-12-15 战斗系统 Phase 3（长刀实装）**：自动寻源并重定向 7 个 CC0 1.0 成品长刀动作，校准 Poly Pizza CC0 太刀模型为玄铁长刀 `long_blade.glb`，落地 3 段重斩（Hit-Confirm 差异手感）、闪避拔刀上挑派生及 `Q` 居合破军、`E` 裂地纵劈、`F` 断空霸斩 3 个无属性技能。

---

## 三、双武器与主动技能清单

### 1. 武器配置清单（`Loopbound/assets/weapons/`）
| 快捷键 | 武器 ID / 名称 | 配置文件 | 模型场景 | 定位与特色 |
|---|---|---|---|---|
| `1` | `straight_sword` / **青冥直剑** | `straight_sword.tres` | `straight_sword_model.tscn` | 灵动快剑；5 段动捕连招、`dodge_preserves_combo = true`、奔跑反手拖剑 `-38°`、7 技能槽全满 |
| `2` | `long_blade` / **玄铁长刀** | `long_blade.tres` | `long_blade_model.tscn` | 沉重高伤；3 段重斩（`1.2/1.6/2.5x`，`70/90/120ms` 重顿帧 + Hit-Confirm 提前取消）、`dodge_preserves_combo = false`、闪避拔刀上挑派生（`1.3x`）、奔跑侧后拖刀 `-26°` |
| `Tab` | 循环切换 | — | — | 接入 Phase 1 取消门禁：待机/移动随时可切，动作中仅在 `move_cancel_at` / `skill_cancel_at` 后允许切换 |

### 2. 青冥直剑技能（7 个）
| 按键 | 技能名称 | 定位 / 配色主题 | 代码与测试 |
|---|---|---|---|
| `Q` | **突进斩**（Dash Slash） | 常规位移技 / 雷电青（`1.8x`） | `dash_slash.gd` / `tests/dash_slash.gd` |
| `E` | **回旋斩**（Spin Slash） | 常规持续 AOE / 苍风墨白 | `spin_slash.gd` / `tests/spin_slash.gd` |
| `R` | **剑气贯刺**（Energy Thrust） | 常规远程技 / 炽焰赤橙（`2.0x`） | `energy_thrust.gd` / `tests/energy_thrust.gd` |
| `F` | **万剑归宗·冰霜剑域** | 终极技 #1 / 极光冰蓝 | `frost_sword_rain.gd` / `tests/frost_sword_rain.gd` |
| `G` | **斩月·空间断界** | 终极技 #2 / 冷银水墨黑 | `moon_cleave.gd` / `tests/moon_cleave.gd` |
| `T` | **剑气化龙·苍龙破云** | 终极技 #3 / 翡翠玉青×鎏金 | `azure_dragon.gd` / `tests/azure_dragon.gd` |
| `V` | **八方剑影·绯红绝杀** | 终极技 #4 / 绯红朱砂×玄墨 | `phantom_blade_dance.gd` / `tests/phantom_blade_dance.gd` |

### 3. 玄铁长刀技能（首批 3 个，默认无属性 `element_type = &"none"`）
| 按键 | 技能名称 | 核心机制与手感亮点 | 代码与测试 |
|---|---|---|---|
| `Q` | **居合破军**（Iai Dash） | 低伏蓄势 → 高速突进横斩（`2.2x`、`95ms` 顿帧、强击退），开启 `allow_hit_confirm_cancel` | `long_blade_iai_dash.gd` / `tests/long_blade_combat.gd` |
| `E` | **裂地纵劈**（Earth Cleave） | 跃起下砸（霸体窗 `0.12..0.88s`），落地前方扇形/直线震地（`2.6x`、`105ms` 顿帧）+ 冷钢裂纹冲击波 | `long_blade_earth_cleave.gd` / `tests/long_blade_combat.gd` |
| `F` | **断空霸斩**（Sky Breaker） | 凌空蓄力（全程霸体 `0.00..1.72s`，躲避地面攻击）→ 巨型冷钢刀罡二段爆伤（`2.4x + 2.3x = 4.7x`），收尾支持移动与闪避取消 | `long_blade_sky_breaker.gd` / `tests/long_blade_combat.gd` |

### 4. 当前操作键位
- **基础控制**：`WASD` / 方向键移动 ｜ `Shift` 奔跑 ｜ `Space` 四向轻功闪避 ｜ `Alt` 自由视角 ｜ 鼠标滚轮缩放 ｜ `F5` 重开
- **武器切换**：`1` 切青冥直剑 ｜ `2` 切玄铁长刀 ｜ `Tab` 循环切武器
- **攻击与技能**：`鼠标左键` / `J` 普攻连招（长刀闪避后按攻击触发拔刀上挑派生）｜ `Q / E / R` 常规技能 ｜ `F / G / T / V` 终极技

---

## 四、自动化测试验证状态（13 / 13 PASS）

| # | 测试脚本 | 状态 | 覆盖范围 |
|---|---|---|---|
| 1 | `phase_1.gd` | **PASS** (10/10) | 基础移动、奔跑、闪避、镜头与碰撞基线 |
| 2 | `ruins_training.gd` | **PASS** (19/19) | 训练场加载、敌人 AI 交互与战斗回合流程 |
| 3 | `five_hit_combo.gd` | **PASS** (12/12) | 直剑 5 段普攻连招衔接、伤害递增与收尾终结 |
| 4 | `dash_slash.gd` | **PASS** (20/20) | 直剑 `Q` 突进斩位移、判定、缓冲衔接与撞墙 |
| 5 | `spin_slash.gd` | **PASS** (223/223) | 直剑 `E` 回旋斩持续伤害、移动控向与闪避取消 |
| 6 | `energy_thrust.gd` | **PASS** (19/19) | 直剑 `R` 剑气贯刺蓄力、弹道命中与阻挡 |
| 7 | `frost_sword_rain.gd` | **PASS** (11/11) | 直剑 `F` 万剑归宗伤害、范围、定身与取消窗口 |
| 8 | `moon_cleave.gd` | **PASS** (10/10) | 直剑 `G` 斩月穿敌位移、二段延迟爆伤与取消窗口 |
| 9 | `azure_dragon.gd` | **PASS** (12/12) | 直剑 `T` 苍龙破云三段伤害、安全落点与取消窗口 |
| 10 | `phantom_blade_dance.gd` | **PASS** (12/12) | 直剑 `V` 八方剑影 8 段连斩 + 终结伤害与取消窗口 |
| 11 | `combat_cancel_flow.gd` | **PASS** (20/20) | **Phase 1**：闪避取消保段、WASD 移动软取消、输入缓冲自动释放、取消优先级仲裁、Hit-Confirm 钩子 |
| 12 | `weapon_switch_and_hooks.gd` | **PASS** (32/32) | **Phase 2**：`WeaponData` 加载、双武器往返切换、硬锁帧禁切、节点防泄漏、`element_type`、`hit_landed`、`last_executed_skill_record` |
| 13 | `long_blade_combat.gd` | **PASS** (15/15) | **Phase 3**：长刀模型与碰撞体、3 段重斩递进、挥空 vs 命中 Hit-Confirm 差异、闪避拔刀派生、`Q/E/F` 技能与霸体 |
| — | `ranger_asset.gd` | LEGACY FAIL | 旧版换模前游侠未绑定资产校验脚本，换用 `xianxia_hero.glb` 后已过时，待归档或按新主角重写 |

---

## 五、下阶段规划建议

1. **近期收尾项**：
   - 审阅并提交 Phase 1–3 战斗系统改动至 Git；
   - 在实机场景（`valley_training_preview.tscn`）微调长刀手部握姿、补充武器切换 HUD 提示；
   - 视需要从 Mixamo 下载单段 `"Great Sword Jump Attack"` 替换 `long_blade_sky_breaker.tres`（当前由 UAL2 组合重定向并标注了 `TODO`）。
2. **Phase 4 核心玩法推进**：
   - **时间分身重播（Echo/Clone Replay）**：直接消费 `last_executed_skill_record`，实现“分身复制上一招”核心机制；
   - **秘境技能元素附魔**：通过肉鸽掉落道具动态改写 `element_type`，结合 `hit_landed` 信号驱动元素异常与共鸣反应；
   - **敌人与关卡循环**：扩展多敌人波次、Boss 破防机制与正式冷却/能量 HUD。
