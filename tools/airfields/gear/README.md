# 夜隼起落架与控制面

三机型共用机腹骨架，分别按主轮距、主轴位置、轮胎半径和前轮站位装配。飞机局部坐标为 +X 向右、+Y 向上、−Z 朝机头。表内尺寸为米，停机压缩量取 0.65。

| 机型 | 机体原点离地 | 全行程 | 主轮半径 | 主轮中心 X | 主轮 Z | 前轮 Z |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Nightfalcon | 2.28 | 0.28 | 0.385 | ±2.18 | 1.38 | −4.50 |
| KX27 | 2.36 | 0.31 | 0.410 | ±2.21 | 1.48 | −4.76 |
| VX09 | 2.32 | 0.30 | 0.400 | ±2.22 | 1.34 | −4.38 |

前轮左右胎半径均为 0.274，中心 X 为 ±0.137。直行时前轮拖销比轮轴高 0.024、前移 0.124。尾钩全伸时，索接触点 Z 为 6.30，停机高度下离地 0.04。平地上机体原点高度取 HEIGHT + (0.65 − compression) × TRAVEL。

## 制作与修改

- assembly.forma 是可在 Forma 单独打开的 KX27 检修总装，地面为 Z = 0，单位毫米。它包含 683 个实体，覆盖三机型用到的全部零件种类。
- parts.py 保存参数化造型。轮胎用车削断面形成四道纵沟，轮毂带贯穿冷却孔。制动盘、卡钳、液压套筒、剪刀连杆、舱门、舵面与尾钩分组制作。
- build.py 从 gear.gd 读取装配尺寸，由 Forma 严格求值，再按活动关节合批。程序生成底色、遮蔽与粗糙度及金属度通道、切线空间法线图，嵌入 GLB。材质中的油迹和磨痕由固定种子生成。
- 要把改动带回游戏，请修改 parts.py 或 build.py。重建会覆盖 assembly.forma，直接修改该总装时应另存一份。
- 为兼容原机体及碰撞体，轮舱沿实测机腹断面增加衬板和铰链，保留原封闭机身网格。轮架折入衬板后停止绘制。NF 沿用原 FlapL、FlapR，KX27 和 VX09 分别增加单段、双段后退式襟翼。

在仓库根目录运行。使用 Forma 0.4.5、Python 3.12、NumPy、Pillow 和 trimesh。可通过 FORMA_BIN 环境变量指定可执行文件。

~~~powershell
python -B tools/airfields/gear/build.py
~~~

只导出某机型的可编辑检修总装可追加 --cad 0、--cad 1 或 --cad 2。此时不会更新游戏资源。

## 运行时约定

将 gear.gd 实例挂在 ship 下，调用 build(frame, economy)。近景和节省性能模式分别加载 gear.glb 和 gear_lite.glb，各自共享 27 个网格。停机坪调用 build_parked(frame)，parked.glb 每架只使用一个静态表面。各模型库中的三个根节点为分隔展示而沿 X 排布，装配时自动归零。

在原有舵面更新后调用 pose(extension, compression, wheel_angle, brake, flap, steer)。除转角和转向外，输入均取 0 到 1。wheel_angle 为向前滚动的累计主轮弧度，前轮按半径自动换算。steer 取 −1 到 1。尾钩独立调用 hook(extension)。

## 离线检查

在仓库根目录使用 Godot 4.7 的命令行程序。此检查按原始文件读取 GLB，在内存装配，不启动游戏或读取玩家存档。

~~~powershell
$parts = (Resolve-Path -LiteralPath game/airfields/gear).Path
godot --headless --path tools/airfields/gear --quit-after 8 --script verify.gd -- "$parts"
~~~

检查覆盖三架原机体的舵面节点、两档活动模型和停机合批模型，验证轮心、胎面接地、旋向、收放、连杆闭合、油缸行程、尾钩位置和材质通道。画面表现须在实际游戏内观察。
