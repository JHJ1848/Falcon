# 海隼号 CV-18 维护说明

潮汐海岸航母使用 Bob 建造舰体、钢结构和舰岛，Forma 建造机械机构与甲板车辆。`native/` 内含 6 份 Bob 工程和 6 份 Forma 工程。每份都可以单独打开，整舰的装配、运动与材料由 `game/airfields/carrier/carrier.gd` 负责。

| 源文件 | 内容 |
| --- | --- |
| `frames_and_sheer.pipe` | 船底、水线、舭部、推进轴、艏艉结构 |
| `flight_deck.pipe` | 分舷甲板、弹射槽、挡焰板凹坑、拦阻索导槽 |
| `cantilever_frames.pipe` | 悬挑梁、三角支撑、舷侧检修走道、管道 |
| `aircraft_lifts.pipe` | 双侧壁机库、维修平台、导轨及升降机、滑门 |
| `superstructure.pipe`、`sensor_spine.pipe` | 两层外倾指挥舱、舰号、桅杆、阵列、天线 |
| `catapult.forma` | 前轮牵引叉、滑车、挡焰板及液压撑杆、拦阻索、甲板嵌件 |
| `glide_lens.forma`、`mast_gear.forma` | 光学助降镜、雷达、风向袋 |
| `deck_services.forma` | 防护网、栏杆、发电机组和压力容器 |
| `aircraft_tractor.forma`、`foam_tender.forma` | 牵引车、消防车及独立车轮 |

## 从原生工程回打包

本机使用 Bob 1.2.1、Forma 0.4.5、Python 3.12，Python 依赖为 NumPy、SciPy 和 Pillow。将两个建模程序加入 PATH，打包工具也会检查 Windows 本机的 `~/.local/bin/bob.exe` 和 `~/Apps/Forma/forma.exe`。以下命令在仓库根目录执行。

```powershell
python -B tools/airfields/carrier/build.py --from-cad --only models
```

修改 `native/` 后用此命令更新 `Tideway.glb` 与 `FlightSystems.glb`。也可在 `--from-cad` 后指定另一个工程目录。每行定义一个独立实体，首个下划线前的名字决定网格分组和运动关节。可以在原分组内增删或改形，每个名字应唯一。运行时材质使用 `mat` 的名称查找 `yard.py` 中的 `FINISH`。改动金属度、颜色和光源强度时相应修改此表。

## 参数化重建

`hull.py`、`island.py`、`machinery.py` 与 `vehicles.py` 生成原生程序。`textures.py` 独立生成整舰涂装和海洋涂层数据。直接执行 `build.py` 会从 Python 参数重新导出两份 GLB 与两张纹理，不会读取手工编辑过的原生模型。用 `--cad` 指定输出目录还会保存新的原生程序，此操作会覆盖目标目录中的同名工程。

```powershell
python -B tools/airfields/carrier/build.py --cad tools/airfields/carrier/native
python -B tools/airfields/carrier/build.py --only maps
python -B tools/airfields/carrier/build.py --only check
```

构建过程串行执行原生严格检查，保留关节原点，按功能合批，再读取导出三角面检查甲板高程、两侧主轮、双前轮、弹射叉与升降平台净空。`--only check` 仅读取已导出的 GLB。

## 坐标及材质约定

- 长度为米。原生工程 +Z 向上，+Y 指向舰艏。Godot 使用 +Y 向上、−Z 指向舰艏。甲板表面为 y = 0，海面为 y = −18，跑道轴线为 x = 0。
- 舰艏 z = −150，舰艉 z = 162，起飞位 z = 112，弹射释放 z = −93。返航从舰艏驶向舰艉，正常着舰目标 z = −102，索位为 −66、−56、−46。尾钩在机体原点后 6.30 米。
- 装配约定为 `build(economy)`、`advance(dt, wind, thrust, jet)`。上层负责飞行物理、碰撞索引和停放战机。此模块交出 `solids` 与 `stands`，并驱动舰载设备。升降机、滑门和巡逻车辆按装置自身周期运行，活动件不计入静态碰撞索引。
- GLB 的 `COLOR` 为线性反射色，`UV` 为金属度和粗糙度，`UV2` 为遮蔽和发光强度。实际涂层由 Godot 的共享材质还原。
- `deck_plan.png` 每米 16 像素，RGBA 分别为白漆、黄漆、红漆和磨痕遮罩。`marine.png` 的 RG 为微表面法线分量，BA 为颗粒和盐蚀分布。两张图都按线性数据读取。若修改甲板平面轮廓，同步修改铺装、碰撞分段与舰体水线。
