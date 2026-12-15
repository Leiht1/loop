# 《回环》训练场景 V2 成品环境筛选

2026 年 11 月 15 日

本轮筛选了下表 9 个成品场景或带完整演示的环境包。按参考图评估同一个第三人称机位能否同时看到开阔的石质战斗区、细节丰富的遗迹、自然的植被和日照，以及有空气透视的山谷远景。战斗空间还须能容纳约 12 米的无遮挡剑气路线，并留出近战周旋和相机移动的余量。这些距离必须以源工程或本地实机测量为准。

## 优先复核的三个候选

| 候选与实际看到的内容 | 参考图匹配度与战斗空间 | 源文件和 Godot 风险 |
| --- | --- | --- |
| [Arena: Forest Ruins](https://www.fab.com/listings/6d016fa5-7f06-4d51-801d-49b46f5790f0) · [发布者的场景画面](https://media.fab.com/image_previews/gallery_images/b133c789-9d94-486b-b6e2-98d3afd8d0df/ff18fb11-0221-47f8-ab73-b4673c695223.jpg) · [场景预告](https://youtu.be/4SQXydAdU7Q) | 布局最接近。现成圆形石坪、拱门、雕像、旗帜和火盆，外围有树冠及藤蔓，中心留白清晰。植物和石材的细节偏卡通，远景主要被树冠封住，缺少参考图的峡谷、瀑布和远处遗迹层次。石坪净尺寸未核实。 | 页面仅列 Unreal 工程，使用颜色与植被图集、顶点风动和粒子。即使能导出网格，也需要迁移整关布局并重建原生着色、灯光和特效。付费，需核对所选授权和源工程权限。 |
| [Colossal Ancient Ruins](https://www.fab.com/listings/e433a82d-7842-4852-b745-de2d4533066b?lang=en) · [前庭画面](https://media.fab.com/image_previews/gallery_images/de9eb68f-d9f0-47ed-95d3-567169dff8f0/307f2e63-73d7-4800-82be-c3a7cc4d7659.jpg) | 完整山腰神殿。前庭石面、长阶、石构立面和后方坡体形成层次，另有梯级水景。色调和扫描石材偏写实，植被集中在台阶侧面，最开阔的前庭尺度仍需单独量测。 | 提供完整 Blender 场景和 Unity 第一人称关卡，作者还列出 LOD、碰撞及光照贴图 UV。Blender 场景有机会保留整关几何布局。阴影、烘焙光照、流水和旗帜效果仍须逐项确认。付费，作者标出的 CC0 材质和模型仅覆盖部分组件，整关授权以所选商品许可为准。 |
| [Fantasy Worlds: Forest](https://www.fab.com/listings/7c1ba1b0-8bd3-4af1-9fd3-b7adfc42f908?lang=en) · [林地与遗迹画面](https://media.fab.com/image_previews/gallery_images/c8515547-7522-435f-a27a-7c60efc0070b/4535b0fd-16b9-4f18-be84-b6aaf79fe354.jpg) · [作者的 Windows 演示包](https://drive.google.com/file/d/1nGk4ucCLB_ZvhCrkr8CPshA-sWH1LayN/view?usp=sharing) | 森林与遗迹风格最接近。粗树干、草丛和碎石构成近景，远处有城墙残段与开阔林缘，原版林下光影更有层次。已查看的开阔区域是草地和土路，未确认有参考图式的大型连续铺石战斗区。 | 付费，仅列 Unreal 工程。材质混合、地形植被、岩石过渡、光照与原生渲染功能有关。Windows 演示包可供评估原版画面，整关移植须另验源工程。 |

## 其余候选

| 候选 | 展示内容与取舍 | 来源与授权状态 |
| --- | --- | --- |
| Dreamscape Nature Mountains | 演示封面显示针叶林、彩色地被和山谷空气透视，空间方向相近。作者列有瀑布材质和完整开放地图，未确认具有开阔石坪和成组遗迹。 | Godot 4.4.1+，依赖 Terrain3D。付费下载列出 413 MB 的 Godot 压缩包和 README，公开 itch.io 页面未展示商业许可全文。 [原始下载页](https://polyartstudios.itch.io/mountains) · [作者视频](https://www.youtube.com/watch?v=Xj93P43Bk_o) |
| Enchanted Wilds: Ancient Ruins | 实际浏览器游戏截图显示雕刻石像、拱门、完整铺地和实景阴影。石缝图案重复，树冠形态雷同且远景趋平，中心通道上还有多件陈设。 | 免费浏览器演示，付费包提供完整 Godot 4.6.3 源工程、GLB、Blender 和地面贴图。作者许可成品游戏商用，限制单独分发资源。 [实机截图和浏览器演示](https://ritzman99.itch.io/ancient-ruins-courtyard) · [源文件与授权](https://ritzman99.itch.io/enchanted-wilds-ancient-ruins) |
| Stylized Nature with Ruins | 展示画面里拱门、林缘和山脊构图接近，中心是一条进门步道。环境配色明快，草木与铺地细节和战斗区开阔度不足。 | 商店列 Unity 和 Unreal 演示及单独 FBX。FBX 可用于迁移模型，整关布局、材质参数和光照需另行迁移。付费，报价档及许可证以购买页为准。 [商品和原始文件入口](https://www.fab.com/listings/c47c6be5-c820-4fd0-b933-59d8d3c4aa89) · [作者演示](https://youtu.be/2F-sQoRDVwM) |
| Stylized Enchanted Forest | 林谷俯视图和瀑布画面可见多层林冠、溪谷、岩块与林中建筑。画面重心是林地探索，已查看的画面未见可直接作为训练场的石坪。 | 列出 Blender 和 Unreal 格式，完整演示地图明确列在 Unreal 内容内。Blender 文件是否保留地图级布局待核实。付费。 [商品与原始文件入口](https://www.fab.com/listings/0d2a72c5-161e-4225-a781-c0809c919f9f?lang=en) |
| Stylized Indian Temple Garden Ruins | 场景图可见多层神殿、湖岸、红黄树冠和雪山，建筑轮廓和秋色与参考图差异较大。主视觉区域由台阶、水面和平台分段，连续战斗面未核实。 | Unreal/UEFN；植被风动依赖蓝图。付费源文件和公开演示是不同下载，导出后仍需复核原场景光照与地形。 [商品](https://www.fab.com/listings/13b86097-f031-4881-b80c-d4b3f107bcd8?lang=de) · [预告](https://youtu.be/Vq8mOksfzYE) · [作者演示包](https://drive.google.com/file/d/1cMC-MxsS-wGj2YE1EnM5y90MlfocgxfD/view?usp=sharing) |
| Mountain - Stylized Fantasy Environment | 展示图可见明亮草地、山坡、松树和桥，建筑与植被形态的覆盖有限。缺少遗迹庭院。 | 免费。提供 Unity 演示及 Blender、FBX、GLB/glTF 等格式，公开清单里的可移植格式不能据此确认包含整个演示关。 [原始下载页](https://www.fab.com/listings/60487a72-3f20-4bb2-aa78-247ed1582656) · [作者视频](https://www.youtube.com/watch?v=zbcf4zwipc8) |

Fab 的商品抓取页面未显示各条目的具体许可档位。适用 Fab Standard License 时，其条款允许商用、修改、随游戏分发和在兼容工具中使用，限制单独转售或分发资产。参考档只提供引用。 [Fab 授权条款](https://www.fab.com/eula)

## 本轮结果

根据已核实的画面和交付格式，本轮没有选定正式资源。此次证据来自发布者的场景图、部分视频封面及已发布的 Godot 浏览器演示实机截图。表内视频和演示包提供复核入口。本地没有运行或导入这些候选的源工程，Godot 中的材质、法线、透明度、粗糙度、阴影、碰撞、镜头遮挡与 12 米技能路线均未实测。

保留现有入口 `Loopbound/scenes/training/ruins_training_field.tscn`。本轮只新增本报告，未采购、登记或导入场景资产，无新场景原始文件路径、独立 Godot 场景路径、场景接入改动、《回环》V2 实机截图或战斗录像。

## 已选定 Fantasy Worlds: Forest

用户已选定该包作为训练场与后续户外关卡的共用环境。上面的筛选结果保留为当时的评审记录，接入仍需取得可编辑源包。Fab 商品页明确列有完整演示地图、预组装遗迹和模块化城堡组件，公开清单没有明确列出可直接使用的大块铺石地面。Windows 演示包用于查看原版关卡效果，接入需要可编辑的完整工程。 [完整资源](https://www.fab.com/listings/7c1ba1b0-8bd3-4af1-9fd3-b7adfc42f908) · [Windows 演示](https://drive.google.com/file/d/1nGk4ucCLB_ZvhCrkr8CPshA-sWH1LayN/view?usp=sharing)

接入方案以演示地图的林缘空地作为战斗区，保留原地形、树林和远景。优先沿原路或林缘摆放一组预组装遗迹作主视觉，利用同套残墙收边。源包如有合适的铺地模块，仅铺战斗区和入口，以原场景地面材质衔接石坪边缘。有开阔缓坡或林间草地时，可以先验证其战斗尺度和镜头效果，再决定铺地范围。用第三人称实测约 12 米的连续无遮挡剑气路线，并检查横向闪避空间及相机绕行。完整源包也有 Unity 商店版本，两个商店的交付内容需按实际取得的版本核对。 [Unity 完整版](https://assetstore.unity.com/packages/3d/environments/fantasy/fantasy-worlds-forest-stylized-forest-environment-open-world-268941)

## 免费源文件复查

Arena: Forest Ruins 和 Colossal Ancient Ruins 的官方 Fab 页面均提供购买入口，未找到发布者提供的免费完整源文件。

- **Lost City Plaza** 已从发布方 CDN 下载并确认是 5.8 MiB 的 GLB 2.0 文件。发布方标明 CC0，含完整广场，整场约 40 × 43 米。展示图中建筑以阶梯金字塔为主，整场是边缘清晰的小型场景，植被、石材和远景层次与参考图有明显差距。 [场景页及授权](https://3dassets.dev/assets/jungle-temple-and-stone-city-lost-city-p-d9f41cec-starter-scene)
- **Ashen Shrine** 已下载发布者的两个 ZIP 并检查清单，含完整 Blender 场景及单件 GLB。实际 Blender 渲染图显示为带火盆和发光柱的夜色小神殿，石台之外缺少完整自然地形和远景。GLB 未烘焙原程序纹理。发布者允许商用及修改，限制资产单独分发。 [源文件与授权](https://cozy-ronin.itch.io/ashen-shrine)
- **Godot Stylized Forest** 提供公开 Godot 工程，仓库采用 MIT 并单列外部岩石与声音来源。其定位是风格化树林演示，尚无配套可用的开阔遗迹庭院证据。 [项目和源码](https://github.com/Scaryrocker8/godot-stylized-forest)

已下载资源仅用于本地筛选。免费候选尚无通过参考图验收的环境，工程内没有新增运行场景或替换入口。

## 跨来源拼接候选

用户已同意从多个来源取用素材并进行拼接。Lost City Plaza 和 Ashen Shrine 继续保留。下一步可先用有坡地和林缘的自然场景定第三人称机位，再在林缘加入一组石门和残墙。中心保留连续战斗面，草靶和火盆摆在两侧。主构图以参考图的灰暖石材、前景树影和远方山谷为准。

| 用途 | 候选 | 下载与适配 |
| --- | --- | --- |
| 自然底景首选 | [Procedural Forest Demo](https://godotengine.org/asset-library/asset/5013) | 原生 Godot 4.6，含地形、植被、天空及光束。作者仓库整体 CC BY 4.0，外部模型需逐项核对。ZIP 下载曾超时，完整可用性和可布置的林缘尺度待验证。 |
| 自然底景备选 | [Poly Haven Pine Forest](https://polyhaven.com/collections/pine_forest) | CC0，有完整 Blender 场景。官方 ZIP 地址实测返回 HTTP 200，文件约 2.75 GB，尚未拉取整包。偏写实，需验证第三人称帧率及与角色画风的协调性。 |
| 石门和残墙 | [Poly Haven Modular Fort 01](https://polyhaven.com/a/modular_fort_01) | CC0，已下载 1K glTF、网格数据和所有引用贴图。确认源文件内有可独立摆放的门、厚墙、薄墙与墙角节点。用朝向和局部遮挡减弱军事堡垒外形。 |
| 石质战斗区 | [ambientCG Paving Stones 131](https://ambientcg.com/view?id=PavingStones131) | CC0，旧石铺面 PBR，含颜色、法线和粗糙度。用于与地形连接的石坪，需实测第三人称距离的纹理尺度。 |
| 战斗区边缘道具 | [Polyfork Archery Target](https://polyfork.dev/asset/archery-target-762034) | 已下载并确认 GLB 2.0 文件完整。草靶放在场地边缘，CC BY 4.0，采用时须署名。 |
| 山谷背景备选 | [Poly Haven Alps Field](https://polyhaven.com/a/alps_field) | CC0，可作远处天空和光照参考。是全景图，山体没有可游玩的几何或视差。若需要能从不同机位看到的悬崖和瀑布，须另找模型。 |

本轮完成资源筛选及部分实际下载，尚未实测跨来源组合在 Godot 里的光照、颜色、碰撞和战斗尺度。
