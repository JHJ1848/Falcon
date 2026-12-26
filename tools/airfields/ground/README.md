# 赤岩盆地与白夜雪岭地勤模型

这里的 Bob 和 Forma 文本是可直接修改的原始 CAD 模型，长度单位为米。原生坐标中 Z 向上、Y 指向起飞方向，导出后对应 Godot 的 +Y、−Z。道面高程为 0，地基设计高程为 −0.12。

| 原始文件 | 用途 |
| --- | --- |
| `pavement.pipe` | 10 米跑道单元，混凝土板、伸缩缝、道肩、排水沟与可拆格栅 |
| `pads.pipe` | 两区停机坪、滑行口、塔台地坪、车道、油库及隧道出入口。平面点已按 Godot 的 X、Z 填写 |
| `depot.pipe` | 油罐、罐顶栏杆与爬梯、围堰、汇流管、串联支座 |
| `banks.pipe` | 吹雪堆与风积沙的放样截面 |
| `lights.forma`、`signals.forma` | 嵌入灯、进近灯、坡度指示灯、指示牌及风向袋 |
| `service.forma` | 泵站、发电机、警示桩和投光灯 |
| `tender.forma`、`tow.forma`、`deicer.forma` | 消防车、共用车轮、牵引车、登高除冰车 |

## 重建

使用 Python 3.10 以上、NumPy、SciPy 及本机 Bob 和 Forma 命令行。编译器优先从 PATH 查找，其次使用用户目录下的 `.local/bin/bob.exe`、`Apps/Forma/forma.exe`。从仓库根目录执行以下命令。

```powershell
python tools/airfields/ground/build.py
```

脚本依次调用两个建模工具的严格导出模式，合并刚性组件、烘焙近距环境遮蔽、生成远景版本，回读并检查面索引、面法线和关键尺寸。输出为 `game/airfields/ground/apron.glb`。只改道面绘制或运行逻辑无需重建 GLB。

## 编辑对应关系

- 原生对象按首个下划线拆成总成名与部件名。移动、转向或远景筛选依赖这些名称。修改部件名时同步 `build.py` 的 `DISTANT` 列表。
- GLB 的每个命名节点保留自身装配原点，同一时刻会在库中重叠。实际摆位、轮轴、碰撞、灯距及巡逻路线在 `game/airfields/ground/ground.gd`。机库与战机停放点由相邻的 `land/land.gd` 提供。
- 每个总成使用一个绘制表面。顶点 RGB 存储线性基色，Alpha 存储环境遮蔽，UV.x 存储金属度或光学类别，UV.y 存储折叠粗糙度。Godot 运行时应用 `paving.gdshader` 和 `equipment.gdshader`，纹理复用项目现有混凝土、沙砾与雪地资源。
- 赤岩跑道长 1000 米，雪岭长 1200 米，承重区宽 46 米。36 号朝 −Z，18 号朝 +Z。起飞等待位距南端 72 米，36 号标记中心距南端 109.5 米。修改长度时同步道面平面、灯位和项目的 `site_plan.gd`。
