# 起飞基地与机场设施

从 Godot 打开 [game/project.godot](../../game/project.godot) 即可使用已经导出的 GLB、材质和声音。只在改造资产时需要 Bob、Forma 或对应目录列出的 Python 依赖。

## 资产入口

| 场景 | 可编辑工程和制作记录 | Godot 装配 |
| --- | --- | --- |
| 海隼号 CV-18 | [舰体、舰岛、甲板、升降机和弹射器](carrier/README.md) | [carrier.gd](../../game/airfields/carrier/carrier.gd) |
| 岩巢、霜线 | [机库、塔台、雷达、岩洞和积雪工事](land/README.md) | [land.gd](../../game/airfields/land/land.gd) |
| 陆地道面与地勤 | [滑行道、检修区、灯阵、除冰车和消防车](ground/README.md) | [ground.gd](../../game/airfields/ground/ground.gd) |
| 三型战机 | [起落架、轮舱、减速板、襟翼和尾钩](gear/README.md) | [gear.gd](../../game/airfields/gear/gear.gd) |
| 停机坪 | [生产机体静态合批脚本](../flight/parked.py) | [facility.gd](../../game/airfields/facility.gd) |
| 开放空域 | [六座地标、事件器材和地形接缝](../expedition/README.md) | [world.gd](../../game/expedition/world.gd) |

编辑各目录中的 `.pipe` 或 `.forma` 后按对应说明执行构建。保留装配件名称、轴向、关节原点和材质槽。光源、雷达、车辆、风向袋和机库门的运动在 Godot 运行时绑定。战机主模型修改后，可在仓库根目录执行 `python tools/flight/parked.py` 更新停机坪合批模型，依赖 NumPy 和 trimesh。

## 坐标和飞行

Godot 使用米为单位，+Y 向上，战机朝 −Z 起飞，沿 +Z 反向进近。基地局部原点位于道面中心。海隼号甲板基准高 18 米，陆地道面随航线高程变化。出生点、轮心高度与地形过渡共用 [site_plan.gd](../../game/airfields/site_plan.gd)。地面滑跑、离地、返航、补给由 [airfield.gd](../../game/airfields/airfield.gd) 驱动，进近计算见 [approach.gd](../../game/airfields/approach.gd)。

| 基地 | 起飞位局部 Z | 道面基准长度 | 回收方式 |
| --- | ---: | ---: | --- |
| 海隼号 | +112 m | 300 m | 放轮联动尾钩，甲板接索 |
| 岩巢 | +428 m | 1 000 m | 轮刹 |
| 霜线 | +528 m | 1 200 m | 轮刹 |

在机库选择战机，从「自由飞行」选择机场。停机时按 Tab 切入座舱，C 切换外部机位。用 F2 打开摄影，F 切换自由相机。其余操作见[试玩说明](../../reference/career/试玩说明.txt)。

## 定向回归

在仓库根目录使用已导入资源的 Godot 4.7 项目。以下脚本使用隔离档，直接驱动生产场景和物理步进。

```powershell
$test = (Resolve-Path -LiteralPath tools/verify_sorties.gd).Path
godot --headless --path game --fixed-fps 60 --script $test -- --career-sim --all
```

以 `--all --emergency` 检查各航线单发迫降，或以 `--emergency --advanced` 检查三座机场的手动放轮、襟翼与制动。其他独立入口包括 `--deployment`、`--systems`、`--limits`、`--remote`、`--passages`、`--high`、`--classic`。无窗口回归只验证游戏逻辑和数据，无法判断光照、音效或显卡性能。
