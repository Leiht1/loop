# 《回环》山谷遗迹训练场预览

## 运行

在 Godot 4.7.2 中按 F5 运行项目，默认进入 `Loopbound/scenes/training/valley_training_preview.tscn`。WASD 移动，空格闪避，左键或 J 连击，Q 突进斩，E 回旋斩，R 剑气贯刺，游戏内按 F5 重开。原训练场 `Loopbound/scenes/training/ruins_training_field.tscn` 可在编辑器中打开并按 F6 单独运行。

## 场景改动

- 建立 20 × 23 米的独立石坪，在中心绘制圆形铭纹。石坪使用旧石照片材质的颜色、环境遮蔽和法线贴图，湿区粗糙度由场景材质控制。
- 主拱门、左右残墙和远处残垣来自同一套古堡模块。对旗帜、火盆、碎石和草靶分别修复材质。保留草靶原模型的顶点颜色。
- 原创山谷地形、两侧流水、风动草丛、藤蔓、野花与分层日照。树冠、蕨类、蘑菇和经过风化的岩石使用已授权模型。
- 角色与守卫复用原训练场的控制、战斗、技能、动画及界面。出生点设在石坪，边界外留出相机观察空间。石坪、地形、主要石构和外围部分道具有实体碰撞。
- 本版本的山体轮廓和瀑布采用简化三维远景，已保留树冠遮挡和雾中远近分层。植被形态和岩壁细节与目标参考图仍有差距。

## 原始资源与授权

资源登记在 `assets_source/ASSET_REGISTRY.json`。源文件按原格式保存在 `Loopbound/assets/environment/valley_training` 及共享的 `Loopbound/assets/environment/jungle_court`。Poly Haven 岩石文件进入项目时改名，原网格和引用贴图保留。

- 古堡石材、苔藓岩石和天空来自 Poly Haven，CC0 1.0。 [Modular Fort 01](https://polyhaven.com/a/modular_fort_01) · [Rock Moss Set 01](https://polyhaven.com/a/rock_moss_set_01) · [Alps Field](https://polyhaven.com/a/alps_field)
- 石坪扫描贴图来自 ambientCG，CC0 1.0。 [Paving Stones 131](https://ambientcg.com/view?id=PavingStones131)
- 火盆、旗帜及碎石由 Cozy Ronin 制作。森林植物由 Winged Relay Asset Studio 制作。两者允许成品用于商业项目并允许修改，限制资源单独分发。 [Ashen Shrine](https://cozy-ronin.itch.io/ashen-shrine) · [Enchanted Wilds Free Forest](https://ritzman99.itch.io/enchanted-wilds-free-forest)
- Archery Target by Polyfork，CC BY 4.0。保留模型，Godot 材质启用了原顶点颜色并调整粗糙度。 [原资源](https://polyfork.dev/asset/archery-target-762034) · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

## 实机证据

截图及战斗演示位于 `local_previews/valley_training`，使用 Godot 游戏窗口渲染，1280 × 720。为便于观察美术，取景时隐藏了 HUD。俯视和石构细节使用场景中的取景相机，正常第三人称和战斗画面使用玩家相机。

在 Godot 4.7.2 Forward+ 实测，主角和守卫在各自出生点成功落地。以主角出生区向主门方向做 12 米直线查询，环境碰撞层没有命中。战斗演示通过游戏输入触发技能，守卫生命值由 220 降到 105。导出视频为 1280 × 720、30 帧每秒、约 6.8 秒，已解码检查。
