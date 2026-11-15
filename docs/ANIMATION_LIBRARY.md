# 回环动画资产库 V1

资产库位于 [assets_source/AnimationLibrary](../assets_source/AnimationLibrary)。现有文件原地索引，新增包通过 Incoming 校验复制。Godot 接入资源、角色、骨骼和控制逻辑沿用开工时的工作区。

## 库存与授权

扫描 **105 个路径**，得到 **98 个内容唯一文件**。其中 **94 个动画文件、512 条片段记录**，另有 4 个文件未发现骨骼动画。7 个重复路径已归到同一 SHA-256 记录，扫描错误为 0。片段数按文件内容和片段槽计数，包含不同格式及普通 / Root Motion 版本，也包含参考姿势。

| 资源 | 动画文件 | 片段 | 授权依据 |
| --- | ---: | ---: | --- |
| Quaternius UAL1 Standard | 4 | 172 | [发行页](https://quaternius.itch.io/universal-animation-library)，CC0 |
| Quaternius UAL2 Standard | 4 | 172 | [发行页](https://quaternius.itch.io/universal-animation-library-2)，CC0 |
| KinemIQ 免费包 | 36 | 36 | 随包 README，CC0。含 35 个动作以及人偶文件内的站立动作 |
| KinemIQ UAL2 方向导出 | 5 | 5 | 随包 sources.json 和 GLB 版权字段，CC0 |
| Tripo 工程历史参考 | 2 | 8 | 原始来源与发行授权待确认 |
| Tripo 2517cca1 合并导出 | 1 | 32 | 用户提供的原文件，发行授权待确认 |
| Ranger 现有工程与重定向候选 | 42 | 87 | 衍生作品与角色发行授权待确认。Walk_Loop 候选另记录原动作的 CC0 来源 |
| Mocap ATLAS | 0 | 0 | [官方免费资源页](https://www.mocapatlas.com/collections/free-mocap-animations)。Take 001 有历史查阅记录，本地未找到原始动画，授权待确认 |

未知授权清单可用 `search --license pending --limit 500` 导出。它覆盖 Tripo 两份含动作参考，以及尚待核实角色或衍生权利的 Ranger 记录。KinemIQ 的在线库同时含 CC0 与要求署名的作品，新增下载应读取随文件来源和许可字段。[KinemIQ 官方授权说明](https://kinemiq.app/free-game-animations/)

## 检索、复用和缺口

- **A，项目中可以直接复用。** 当前站立、走路、奔跑、左右横移、后退、四向闪避和单手剑三连击，共 11 条游戏使用记录。用 `--retarget in_game` 查看。该状态表示技术接入情况。
- **B，需要重定向或复核。** UAL、KinemIQ 的源动画可按已有来源配置筛选。转好的候选另有 `adapted` 状态，查看脚底、关节和武器后再决定是否使用。
- **C，可修改或组合。** 空中剑斩先找起跳、空中、落地与剑斩，核对腾空时间、骨盆速度和挥砍关键帧。重武器先找双手重击，再评估单手大幅度攻击的重量感和握持改造。闪避攻击先比较四向闪避、翻滚和攻击姿势，核对支撑脚、速度、攻击准备及恢复时间。
- **D，需要专业素材或原创。** V1 尚未确认可直接使用的空中武器斩击、专门的双手重武器攻击、带攻击判定的复杂闪避、一套 Boss 专用动作或完整元素施法。若候选在关节姿势、接触时序或重心上无法合理衔接，转入专项制作。

搜索按可核对的分类和属性排序，并提高已看预览的候选排名。没有满足所有动作条件的记录时显示 RELATED，并保持时长、Root Motion、适配状态和授权筛选。RELATED 表示满足部分条件，须看画面。横斩的刃面与接触目标没有视觉证据时保留空值。

## 工具用法

在 `loop` 根目录运行。需要 Python 3.11+ 和支持相应导入器的 Blender，已用 Blender 5.3 验证。本机可用 `D:/Blender/5.3/python/bin/python.exe`，也可用系统 Python。

```powershell
$env:BLENDER_BIN = 'D:/Blender/blender.exe'
$cli = 'assets_source/AnimationLibrary/Tools/library.py'
python $cli scan
python $cli search 单手剑 横斩 轻攻击 --category Combat
python $cli search --category Locomotion/Walk --retarget in_game
python $cli search --category Locomotion/Run --max-seconds 2
python $cli search --category Dodge
python $cli search --weapon sword --hands 1 --direction horizontal
python $cli search Walk_Loop --root-motion yes --license commercial
python $cli search --license pending --limit 500
python $cli preview anim-7d380706e0a417c7d730e79b --extra-views
python $cli retarget anim-998164d4d62af3eadaa372bb --profile Ranger71
```

- `scan --refresh` 重新读取所有资产；平常按内容哈希复用本地缓存。扫描支持 GLB、glTF、FBX、BLEND、BVH 和 DAE，旧格式需要本机对应导入器。Godot 独立 Animation 资源从文本读取长度、根通道和可识别采样率。无法确认源帧率的 GLB 记录 Blender 导入采样率，源帧率留空。
- `preview` 可一次传多个动作 ID，也可以选同一个包内的多个片段。浏览器打开输出的 index.html，切换原速、半速、暂停、拖动和逐帧。支持正侧面，`--extra-views` 增加背面和 45°。只有骨骼的素材显示骨架代理，源网格在场时使用原人物。Godot .tres 请选其 Blender / GLB 对照。预览使用本地 PNG 帧，索引可由扫描重新识别可用预览。
- `retarget` 选择 [Ranger71 配置](../assets_source/AnimationLibrary/RetargetProfiles/Ranger71.json)，在 Retargeted 中输出独立候选。已有同名候选需归档后才能重新生成。首个实跑候选 Walk_Loop 使用 71 骨、22 个映射骨、30 FPS、41 帧，并已渲染核对。它是现有动作的复用样例。新版本导入器、不同骨架和 FBX 需先校准静止矩阵，再添加来源配置。
- 检索参数支持名称、路径对应的来源、动作分类、武器、单双手、动作方向或攻击方向、最短/最长时长、Root Motion、适配状态和授权。`--retarget ready` 同时包含适配候选和游戏已接入动作。

## 新包入库

1. 将解压后的完整包放进 `Incoming/包目录`，保留外部贴图与 glTF 缓冲文件。可以提供 `pack.json` 记录 `name`、`author`、`url`、`license`、`commercial`、`attribution`、`evidence`。
2. 运行 `python $cli import 包目录 --pack lowercase-pack-name`。工具逐文件校验 SHA-256，复制到 Sources，保留原 Incoming 与伴随文件。相同内容只建立一组片段 ID，资产仍保留原文件和所有已知路径。重复执行相同导入会复用原档案。
3. 新动作会标记待预览及重定向。未知授权使用 `pending`，无法通过 `--license commercial`。查看预览后，在 Catalog/reviews.json 中按 ID 记录动作属性和质量状态，再运行 scan。
4. 授权证据写入 packs.json，动作上的例外或来源链写入 reviews.json。animations.json 是生成结果；taxonomy.json 是受支持的分类词表。质量标记区分元数据、人工预览检查和游戏验证。Root Motion 默认指骨架根或对象上的平移/转动变化，骨盆自身摆动不自动算根运动。

## 验证

Blender 实扫、索引重建、分类和授权检索已运行。隔离库使用已有真实素材实测一份重复动作和一份新动作，验证校验复制、原文件保留、稳定 ID、重复导入和授权待确认。生成 8 组预览，共 798 张 PNG。UAL2 三连击与 Ranger 三连击有四视角预览，走路、跑步、前闪和 KinemIQ 剑斩等提供正侧视角。Godot 战斗回归 21 项全部通过。

### 突进斩 V1

Quaternius UAL2 Standard 的 `Sword_Dash` 已重定向到 Ranger71 并接入训练场。动作、Kenney CC0 粒子贴图、项目复用特效及各自预览见[突进斩资产登记](../assets_source/AnimationLibrary/Catalog/dash_slash_v1.json)。[技能参数与验收](DASH_SLASH_V1.md)记录实机路径与文件清单。

### Tripo 合并包

原始 GLB 存于 Sources 的 tripo-2517cca1 包，文件哈希与用户原件一致。32 个原始片段与 32 个 Ranger71 候选逐条关联。候选在同一 Blender 文件中，打开动作编辑器可切换 Ranger71 动作。使用源静止矩阵补偿、腿轴修正、24 FPS 原时序和整段地面高度修正。保留骨盆相对位移，目标 71 骨静止矩阵保持一致。姿势、手脚接触和循环衔接按动作进一步验收，候选未接入 Godot。
