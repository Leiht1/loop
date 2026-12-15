# 《回环》LOOPBOUND 战斗系统 Phase 1–3 演进与进度报告

> **更新日期**：2026-12-15  
> **适用范围**：战斗手感底层取消框架（Phase 1）、双武器数据驱动架构与预留钩子（Phase 2）、长刀原型落地与首批无属性技能（Phase 3）  
> **验证状态**：**13 / 13** 项 headless 自动化测试 100% PASS（0 失败，直剑与原有系统零退化）

---

## 一、三阶段核心成果总览

| 阶段 | 主题目标 | 核心交付物 | 验证脚本 | 状态 |
|---|---|---|---|---|
| **Phase 1** | 统一动作取消窗口、输入缓冲与流畅衔接 | `ActionCancelProfile` 资源、全局取消优先级仲裁、WASD 移动软取消（惯性继承 + 0.08–0.12s 短淡出）、`allow_hit_confirm_cancel` 与 `hyper_armor_window` 钩子 | `tests/combat_cancel_flow.gd` | **已完成** |
| **Phase 2** | 双武器数据架构、实时切换与肉鸽/分身钩子 | `WeaponData` 资源类、`straight_sword.tres` 正式迁移、`equip_weapon` 与快捷键 `1 / 2 / Tab` 实时切换（接入取消门禁）、`element_type` / `hit_landed` 信号 / `last_executed_skill_record` | `tests/weapon_switch_and_hooks.gd` | **已完成** |
| **Phase 3** | 长刀开源成品动画入库、Hit-Confirm 手感与首批无属性技能 | 7 个 CC0 1.0 成品动作重定向入库、CC0 太刀模型校准、`long_blade.tres` 正式配置、3 段重斩（70/90/120ms 顿帧 + Hit-Confirm）、闪避拔刀上挑派生、无属性 `Q/E/F` 技能 | `tests/long_blade_combat.gd` | **已完成** |

---

## 二、Phase 1：统一动作取消框架与流畅衔接

### 核心改动
1. **统一取消配置资源（`Loopbound/scripts/combat/action_cancel_profile.gd`）**
   - 定义 `ActionCancelProfile`（`class_name ActionCancelProfile extends Resource`），统一以“当前动作已播放秒数”描述 4 类取消时间窗：`dodge_cancel_at`、`skill_cancel_at`、`combo_cancel_at`、`move_cancel_at`。
   - 预留两大进阶战斗钩子：
     - `allow_hit_confirm_cancel`：命中敌人并在顿帧结束瞬间立即提前解锁闪避/技能取消；
     - `hyper_armor_window: Vector2`：动作霸体起止时间窗（由 `player_combat.is_in_hyper_armor()` 统一查询）。
2. **输入预缓冲与全局取消优先级仲裁（`player_combat.gd`）**
   - 统一维护 `input_buffer`（基础缓冲窗 `0.15s`，普攻段内连招预输入窗 `0.26s`，且在命中顿帧冻结期间自动顺延缓冲寿命避免吞键）。
   - 全局仲裁优先级：**闪避 (`Space`) > 终极技 (`F/G/T/V`) > 常规技能 (`Q/E/R`) > 武器切换 (`1/2/Tab`) > 普攻派生 (`LMB/J`) > 移动软取消 (`WASD`)**。
3. **平滑动画短淡出与移动惯性继承（`animation_driver.gd`、`player_controller.gd`）**
   - 动作取消时通过 `apply_cancel_fadeout()` 应用 `0.08s–0.12s` 短交叉淡出；
   - 收招阶段进入 `move_cancel_at` 后按下 `WASD` 可平滑打断收招并触发 `on_move_cancel_from_combat()` 继承速度惯性，彻底消除收招站桩僵硬感。

---

## 三、Phase 2：双武器数据架构、实时切换与肉鸽/分身预留钩子

### 1. 数据驱动武器资源（`WeaponData`）
- **脚本路径**：`Loopbound/scripts/combat/weapon_data.gd`（`class_name WeaponData extends Resource`）
- **核心配置项**：
  - 身份与外观：`weapon_id`、`display_name`、`weapon_scene`、`model_scale`
  - 挂点与奔跑持握：`hand_offset_position`、`hand_offset_rotation_deg`、`sprint_grip_enabled`、`sprint_hand_offset_position`、`sprint_grip_rotation_deg`
  - 战斗特性：`dodge_preserves_combo`、`base_damage`、`hit_radius`、`blade_length`、`hit_center_y`
  - 普攻与闪避派生：`combo_animation`、`combo_cancel_profiles`、`combo_swing_ends`、`combo_hit_windows`、`combo_damage_multipliers`、`combo_stagger/knockback/hitstop/player_hitstop`、`dodge_attack_*`
  - 技能槽位绑定：`skill_bindings: Dictionary`（按 `Q / E / R / F / G / T / V` 映射技能 ID 或脚本路径）
- **已入库资源**：
  - `Loopbound/assets/weapons/straight_sword.tres`（青冥直剑正式配置，完整迁移 5 段普攻与 7 技能绑定）
  - `Loopbound/assets/weapons/long_blade.tres`（玄铁长刀正式配置，Phase 3 接管默认槽位 2）
  - `Loopbound/assets/weapons/long_blade_stub.tres`（保留供 Phase 2 占位切换测试回归）

### 2. 战斗中实时切换（`equip_weapon` + 取消窗口门禁）
- `player_combat.equip_weapon(new_weapon: WeaponData) -> bool`：
  - 安全中止进行中的技能与普攻、清空残余缓冲与状态；
  - 经由 `weapon.apply_weapon_data()` 卸载旧武器模型节点（无孤立节点残留），实例化新武器模型并同步刷新 `query_shape` 碰撞体尺寸与手部挂点偏移；
  - 同步刷新普攻动画、取消配置、`allow_dodge_preserve_combo`、奔跑持握参数与技能槽位映射，发出 `weapon_equipped(weapon_data)` 信号。
- **操作键位与门禁**：
  - 数字键 `1`（切直剑）、`2`（切长刀）、`Tab`（循环切换），已写入 `project.godot`（`weapon_slot_1` / `weapon_slot_2` / `weapon_cycle`）。
  - 待机/移动时随时可切；攻击或技能释放中仅在进入 `move_cancel_at` 或 `skill_cancel_at` 后允许切换，防止硬锁出伤帧换模穿帮。

### 3. 肉鸽技能附魔与时间分身预留钩子（轻量化接口）
- **技能元素属性（`active_sword_skill.gd`）**：新增 `@export var element_type: StringName = &"none"` 与 `set_element_type(new_element: StringName)`，默认无属性不影响现有视觉表现。
- **统一命中信号（`player_combat.gd`）**：新增 `signal hit_landed(target: Node, damage: float, element_type: StringName, is_skill: bool, skill_id: StringName)`，已全量打通直剑/长刀普攻、闪避派生以及全部 10 个主动技能（直剑 7 个 + 长刀 3 个）的近战、投射物与范围伤害通道。
- **上一招记录器（`player_combat.gd`）**：新增 `last_executed_skill_record: Dictionary`（含 `skill_id`、`element_type`、`weapon_id`、`cast_position`、`cast_direction`、`timestamp`），每次主动技能成功起手时自动写入，供后续「时间分身复制上一招」直接读取。

---

## 四、Phase 3：长刀开源成品动画、模型、Hit-Confirm 手感与无属性技能

### 1. 外部开源资产寻源与入库（全部 CC0 1.0 Public Domain）
- **长刀 3D 模型**：
  - 来源：Poly Pizza — `Katana` by **Pichuliru**（`15A7InejC7`，CC0 1.0），源文件存档于 `assets_source/weapons/long_blade/katana_pichuliru_cc0.glb`。
  - 经 `assets_source/weapons/long_blade/build_long_blade.py` 校准为全长 `1.57m`（刀尖 `+1.31m`）、加厚刀背、中性冷钢/暗铁 PBR 材质，导出至 `Loopbound/assets/weapons/long_blade.glb`，封装为 `Loopbound/scenes/test/long_blade_model.tscn`。
- **7 个长刀成品动作重定向**（脚本 `tools/retarget_long_blade_animations.py`，目标骨架 `Ranger71`，输出至 `Loopbound/assets/animations/long_blade/`）：

| 招式 | 源资产（CC0 1.0） | 源动作片段 | 入库文件 | 备注 |
|---|---|---|---|---|
| 普攻 1 段（重斜劈） | Quaternius `UAL2_Standard.glb` | `Sword_Heavy_Combo` (`0..18f`) | `long_blade_combo.tres` (`0.00..0.72s`) | 成品重定向 |
| 普攻 2 段（大横扫） | Quaternius `UAL2_Standard.glb` | `Sword_Heavy_Combo` (`34..50f`) | `long_blade_combo.tres` (`0.72..1.52s`) | 成品重定向 |
| 普攻 3 段（过头重砸纵劈） | Quaternius `UAL2_Standard.glb` | `Sword_Heavy_Combo` (`50..104f`) | `long_blade_combo.tres` (`1.52..3.32s`) | 成品重定向 |
| 闪避派生（拔刀上挑斩） | Quaternius `UAL2_Standard.glb` | `Sword_Regular_A` + `A_Rec` | `long_blade_dodge_attack.tres` (`0.63s`) | 成品重定向 |
| `Q` 居合破军 | Quaternius `UAL2_Standard.glb` | `Sword_Dash` (`0..37.6f`) | `long_blade_iai_dash.tres` (`1.07s`) | 成品重定向 |
| `E` 裂地纵劈 | KayKit `Skeleton_Warrior.glb` | `1H_Melee_Attack_Jump_Chop` (`0..32f`) | `long_blade_earth_cleave.tres` (`1.30s`) | 成品重定向 |
| `F` 断空霸斩 | Quaternius `UAL2_Standard.glb` | `NinjaJump_Start/Idle` + `Sword_Heavy_Combo` 过头重砸段 | `long_blade_sky_breaker.tres` (`2.33s`) | **组合重定向（TODO：后续可用 Mixamo `"Great Sword Jump Attack"` 单段升级）** |

### 2. 长刀数值与取消窗口总表
- **武器设定**：`dodge_preserves_combo = false`、奔跑侧后沉稳拖刀（`sprint_grip_rotation_deg = -26.0°`）、基础伤害 `25.0`、刀身碰撞 `blade_length = 1.20m` / `hit_radius = 0.16m`。
- **Hit-Confirm 差异手感**：长刀 3 段普攻与闪避派生、居合斩均开启 `allow_hit_confirm_cancel = true`——挥空时取消点较晚（体现大刀挥空破绽）；一旦命中敌人，在 `70ms / 90ms / 120ms` 重顿帧结束瞬间立即解锁闪避与技能取消（较挥空提前 `100ms+`）。

| 招式 | 时长 | 倍率 / 伤害 | 玩家顿帧 | `dodge_cancel_at` | `skill_cancel_at` | `combo_cancel_at` | `move_cancel_at` | Hit-Confirm | 霸体窗 |
|---|---|---|---|---|---|---|---|---|---|
| 普攻 1 段（重斜劈） | `0.72s` | `1.2x` (`30.0`) | `70ms` | `0.60s` | `0.62s` | `0.62s` | `0.64s` | 开启 | 无 |
| 普攻 2 段（大横扫） | `0.80s` | `1.6x` (`40.0`) | `90ms` | `0.64s` | `0.66s` | `0.66s` | `0.68s` | 开启 | 无 |
| 普攻 3 段（重砸纵劈） | `1.80s` | `2.5x` (`62.5`) | `120ms` | `1.24s` | `1.28s` | `INF` | `1.32s` | 开启 | 无 |
| 闪避派生（拔刀上挑） | `0.62s` | `1.3x` (`32.5`) | `55ms` | `0.36s` | `0.38s` | `0.40s` | `0.42s` | 开启 | 无 |
| `Q` 居合破军 (`long_blade_iai_dash.gd`) | `1.05s` | `2.2x` (`55.0`) | `95ms` | `0.66s` | `0.70s` | `0.72s` | `0.72s` | 开启 | 无 |
| `E` 裂地纵劈 (`long_blade_earth_cleave.gd`) | `1.28s` | `2.6x` (`65.0`) | `105ms` | `0.88s` | `0.92s` | `0.94s` | `0.92s` | 开启 | `0.12..0.88s` |
| `F` 断空霸斩 (`long_blade_sky_breaker.gd`) | `2.30s` | `2.4x + 2.3x = 4.7x` (`117.5`) | `95ms / 115ms` | `1.80s` | `1.84s` | `1.88s` | `1.84s` | 关闭 | `0.00..1.72s` |

### 3. 长刀无属性特效底座
- 新增 `Loopbound/scripts/combat/long_blade_skill_effects.gd`，所有长刀技能与普攻采用中性冷钢、破风气浪、白金刀罡与地面钢白裂纹特效，默认 `element_type = &"none"`，为下一阶段秘境元素附魔留出干净视觉基底。

---

## 五、全量自动化测试验证清单（13 / 13 PASS）

| # | 测试脚本（`Loopbound/tests/`） | 所属阶段 | 结果 | 断言统计 |
|---|---|---|---|---|
| 1 | `phase_1.gd` | 基线 | **PASS** | `pass=10, fail=0` |
| 2 | `ruins_training.gd` | 基线 | **PASS** | `pass=19, fail=0` |
| 3 | `five_hit_combo.gd` | 直剑基线 | **PASS** | `pass=12, fail=0` |
| 4 | `dash_slash.gd` | 直剑 `Q` | **PASS** | `pass=20, fail=0` |
| 5 | `spin_slash.gd` | 直剑 `E` | **PASS** | `pass=223, fail=0` |
| 6 | `energy_thrust.gd` | 直剑 `R` | **PASS** | `pass=19, fail=0` |
| 7 | `frost_sword_rain.gd` | 直剑 `F` | **PASS** | `pass=11, fail=0` |
| 8 | `moon_cleave.gd` | 直剑 `G` | **PASS** | `pass=10, fail=0` |
| 9 | `azure_dragon.gd` | 直剑 `T` | **PASS** | `pass=12, fail=0` |
| 10 | `phantom_blade_dance.gd` | 直剑 `V` | **PASS** | `pass=12, fail=0` |
| 11 | `combat_cancel_flow.gd` | **Phase 1** | **PASS** | `pass=20, fail=0` |
| 12 | `weapon_switch_and_hooks.gd` | **Phase 2** | **PASS** | `pass=32, fail=0` |
| 13 | `long_blade_combat.gd` | **Phase 3** | **PASS** | `pass=15, fail=0` |

---

## 六、下阶段衔接建议（Phase 4 方向）

1. **实机体验与视觉微调**：在山谷试炼场实机测试直剑与长刀切换手感、检查长刀手部握柄与布料穿插，并视需要用 Mixamo 单段动捕升级 `F` 断空霸斩动画。
2. **秘境技能元素附魔（基于 Phase 2 `element_type` + `hit_landed`）**：实现局内词条/道具动态改写技能 `element_type`（如雷/火/冰/风），并按元素动态着色刀罡/冲击波及触发元素异常/共鸣反应。
3. **时间分身复制上一招（基于 Phase 2 `last_executed_skill_record`）**：读取记录器中的 `skill_id / element_type / weapon_id / cast_position / cast_direction`，召唤时间残影分身重放上一招形成《回环》核心战斗闭环。
4. **武器与技能 HUD 反馈**：在训练场 HUD 增加当前装备武器名、槽位冷却提示及切换提示（`1` 直剑 / `2` 长刀 / `Tab` 切武器）。
