# 机载硬件的可编辑源文件

从仓库根目录使用 Python 3、NumPy、SciPy、Pillow 和 Forma CLI 0.4.5。Godot 运行和导出只依赖 game 内已生成的资源。

```powershell
python -B -X utf8 tools/hangar/forge/build.py
python -B -X utf8 tools/hangar/forge/inserts.py
python -B -X utf8 tools/hangar/forge/sounds.py
```

- `parts.py` 定义毫米制零件、材料与装配节点。Forma 使用 X 向右、Y 向前、Z 向外。改动接口前核对 `game/fleet/ports.gd` 中的基座姿态和两侧镜像。
- `machines.py` 保存插件、专属和突破组件的参数化构造。全量构建生成 32 组装配。只改一件时可以执行 `build.py gimbal`，或用 `--forma` 指定 CLI。单件构建只汇总本批次。
- `work/hangar/fleet/` 存放可在 Forma 继续编辑的 .forma 原件、未合批 GLB 和 meshes.json。此目录为本地生成文件，重建同名组件会覆盖源副本，手工修订先另存或回写生成器。
- `game/fleet/units/` 按运动组打包近景，`mounted/` 去掉微小附件并把同一组件合成单网格，适用于整机、飞行与回放。两套网格共享原点、轮廓和材质协议。颜色通道保存底色与金属度，UV 保存粗糙度和通电标识，UV2 保存等级、铰链位置与运动组。更改编码时一并调整 `alloy.gdshader`。
- `inserts.py` 使用已打包组件离线绘制六张接口卡，输出 `game/career/relay/addons.png`。顺序与 `catalog.gd` 的 36 至 41 号图位一致。`sounds.py` 输出单声道 32 kHz 的原创机械与电子短音，时间点由 `foley.gd` 和装配动作驱动。

更名或新增组件时，保持存档用的英文键稳定，检查 `depot.gd`、`design.gd`、`ports.gd` 和卡片接口表。重新导入资源后使用隔离存档运行 `tools/flight/verify_fleet.gd` 和 `tools/flight/verify_relay.gd` 核对装配预算、结算与接力切换。
