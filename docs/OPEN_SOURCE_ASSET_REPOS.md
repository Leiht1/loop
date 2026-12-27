# LOOPBOUND 商用安全开源/免费资产库与全项目优化指南

> 整理日期：2026-12-27  
> 适用引擎：Godot 4.7.2 (Forward+) · 3D 动作战斗（仙侠/武侠水墨 + HDR 风格）  
> **收录原则：本文档内全部仓库/平台均已筛选为「可商用」授权（`CC0-1.0` / `MIT` / `Apache-2.0` / 明确允许商用的免费平台），已剔除所有 `NC（非商用）` 资源。**

---

## 一、已验证的高效 VFX 复刻工作流（减少返工）

1. **找标杆（在线选型）**：在 [Eteru-ThreeJS-VFX](https://sunnev.github.io/Eteru-ThreeJS-VFX/)（Apache-2.0）按元素与分类挑选特效，切 `Ink & Glow` / `Stylized` 风格并调出目标配色，逐帧拆解**爆发阶段、空间尺度与层次结构**。
2. **原生 Godot 4 3D 复刻**：不直接依赖低清 2D 纸片图集做主爆破，而是复用项目既有 3D 网格（`vfx_mesh_shockwave_skirt.glb`、`vfx_mesh_vortex_column.glb` 等）+ 高清贴图 + `GPUParticles3D`（`proximity_fade` 软粒子羽化）+ `.gdshader` 实现高清真 3D 效果。
3. **避坑准则**：
   - 大量 `BLEND_MODE_ADD` 易过曝发白，必须用 `BLEND_MODE_MIX` 浓墨烟云打底并控制单枚火焰透明度；
   - 3D 透明球体/网格使用 `cull_back` 避免双面排序条纹；
   - 保留单一地面 Decal 印记，避免双印记重叠。
4. **留开关验收**：在 [vfx_factory.gd](file:///d:/codex项目/3D/loop/Loopbound/scripts/vfx/vfx_factory.gd) 留模式开关，先 `Godot --headless --check-only` 过语法，再 F5 实机检验。

---

## 二、商用安全资产总库

### 1. 技能特效 / 武器特效 / 着色器（Godot 4）

| 名称 | 地址 | 授权 | 商用说明 | 本项目最适用场景 |
| :--- | :--- | :--- | :--- | :--- |
| **Eteru-ThreeJS-VFX** | https://github.com/SunneV/Eteru-ThreeJS-VFX/ <br> 在线：https://sunnev.github.io/Eteru-ThreeJS-VFX/ | **Apache-2.0** | 可商用/修改（发布保留 LICENSE 声明） | 5,000+ 预设，作为所有元素共鸣、技能与 Boss 大招的视觉标杆与节奏参考。 |
| **GODOT-VFX-LIBRARY** | https://github.com/haowg/GODOT-VFX-LIBRARY | **MIT** | 可商用/修改（发布保留版权声明） | 35+ Godot 4 动作游戏粒子 + 17+ `.gdshader`（刀光拖尾、冲刺、受击、法术、火把/雨雪）。 |
| **reeboo-stylized-vfx-free** | https://github.com/reeboolabs/reeboo-stylized-vfx-free | **MIT** | 可商用/修改（发布保留版权声明） | 风格化 3D 斩击、受击火花、闪光，纯 GPU 粒子 + 着色器无重贴图。 |
| **BasicParticleEffects** | https://github.com/Bonkahe/BasicParticleEffects | **CC0-1.0** | 公有领域，商用免署名 | Godot 4 轻量爆炸与粒子网格配置模板。 |
| **Godot Shaders 数据库** | https://godotshaders.com/ | **MIT / CC0**（入库时核对单页标注） | 仅选用标注 MIT / CC0 的片段 | 检索刀光、水墨描边、扭曲、溶解、地面法阵等现成 `.gdshader`。 |
| **Sword Slash VFX Pack (Rigmatik)** | Godot Asset Library 搜索 `Sword Slash VFX` | **MIT**（入库时核对插件页） | 可商用/修改 | 动态跟随武器挥砍轨迹的刀光拖尾绑定参考。 |

### 2. 人物模型 & 敌人模型

| 名称 | 地址 | 授权 | 商用说明 | 本项目最适用场景 |
| :--- | :--- | :--- | :--- | :--- |
| **KayKit 角色与地牢系列** | https://kaylousberg.itch.io/ <br> Godot Asset Library 搜索 `KayKit` | **CC0-1.0** | 公有领域，商用免署名 | 独立**弓箭手、法师、骑士、精英怪、Boss** `.glb` 模型与护甲配件，解决当前全员复用同一套骷髅模型的问题。 |
| **Quaternius 3D 角色与怪物包** | https://quaternius.com/ | **CC0-1.0** | 公有领域，商用免署名 | 标准人形绑骨角色与奇幻 Boss/怪物 `.glb`，导入 Godot 4 即用。 |
| **Free Rigged Game Characters** | https://github.com/founden-bot/free-rigged-game-characters | **CC0-1.0** | 公有领域，商用免署名 | 自带基础动画的 `.glb` 奇幻人形怪物，快速补齐小怪种类。 |
| **Godot 4 第三人称剑斗原型** | https://github.com/Snaiel/Godot4ThirdPersonCombatPrototype | **MIT** | 可商用/修改 | 参考剑斗状态机、受击硬直、锁定相机与 AI 编排。 |

### 3. 动作模型 & 动捕库

| 名称 | 地址 | 授权 | 商用说明 | 本项目最适用场景 |
| :--- | :--- | :--- | :--- | :--- |
| **Quaternius UAL1 / UAL2** | https://quaternius.com/ | **CC0-1.0** | 公有领域，商用免署名 | 本项目已接入基础移动/转身，继续补全交互与通用姿态。 |
| **KayKit Character Animations** | https://kaylousberg.itch.io/ | **CC0-1.0** | 公有领域，商用免署名 | 160+ 挥剑、格挡、拉弓、施法、受击、死亡动画，与 KayKit 敌人无缝匹配。 |
| **Mixamo (Adobe)** | https://www.mixamo.com/ | **免费商用**（不可二次分发原 FBX） | 可用于商业游戏，需经 Blender 重定向为自有 `.tres` | 单手剑/长刀/斩马刀连招、居合、受击、格挡、翻滚、Boss 重劈最全动捕来源。 |

### 4. 武器、场景、PBR 材质与战斗音效（全 CC0）

| 类别 | 名称与地址 | 授权 | 本项目最适用场景 |
| :--- | :--- | :--- | :--- |
| **武器 & 道具** | **Kenney.nl** (`https://kenney.nl/assets`) <br> **Itch.io**（筛选 `CC0 + 3D`）<br> Godot Asset Store 搜索 `Chinese Sword Pack` / `PBR Arming Sword` | **CC0-1.0** | 扩充剑/刀/长弓/箭矢/石灯笼/古建道具。 |
| **高精度场景 & 天空** | **Poly Haven** (`https://polyhaven.com/`) | **CC0-1.0** | 4K PBR 石柱、岩石、古建道具 `.gltf` 与 HDRI 天空，升级庭院与秘境场景质感。 |
| **PBR 材质与噪点** | **ambientCG** (`https://ambientcg.com/`) | **CC0-1.0** | 2,000+ 无缝 PBR 材质（青石板、熔岩裂纹、冷钢金属、布料），直接对接 Godot `ORMMaterial3D`。 |
| **战斗 & 环境音效** | **Kenney Audio** (`https://kenney.nl/assets?q=audio`) <br> **Freesound.org**（必须勾选 `CC0` 筛选） | **CC0-1.0** | 挥剑破风、弹反金铁交鸣、雷火共鸣爆破、弓弦发射、脚步与 UI 音效。 |

---

## 三、下一步全项目优化落地建议（按收益排序）

1. **特效全面升级**：按今天的 Eteru 参考 + 原生 Godot 3D 流程，依次升级其余元素共鸣（火+冰、雷+冰、火+墨、雷+墨）以及三武器 `1~4` 技能的命中爆发与刀光。
2. **敌人视觉与动作差异化**：引入 **KayKit (CC0)** 独立弓箭手/精英/Boss 模型与动作，告别不同兵种共用同一套骷髅模型的现状。
3. **场景材质与光影精修**：用 **Poly Haven + ambientCG (CC0)** 替换庭院与秘境地砖、石柱、山岩的 PBR 贴图与法线细节。
4. **打击感音效闭环**：用 **Kenney Audio + Freesound (CC0)** 补齐三武器挥砍、精准弹反、破架势虚弱、各元素共鸣的专属层次音效。

---

## 四、商用合规检查清单（打包前必核）

- [ ] `CC0-1.0` 资源：直接商用，无需署名。
- [ ] `MIT` / `Apache-2.0` 资源（如 Eteru、GODOT-VFX-LIBRARY、reeboo）：在发布目录的 `THIRD_PARTY_LICENSES.txt` 中保留原版权与协议文本。
- [ ] `Mixamo` 动画：仅打包重定向后的游戏运行资源（`.tres` / `.glb`），不对外分发原始 Mixamo FBX 包。
