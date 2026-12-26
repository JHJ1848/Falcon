# 夜隼 · Falcon

一款用 Godot 制作的中文单机飞行游戏。穿过海岸风机和峡谷大桥，贴地收集信标，带着奖励回机库改装战机。也可以关闭竞速目标，自由探索三片空域。

**[下载 Windows 64 位版](https://github.com/JHJ1848/Falcon/releases/download/v0.0.1/Falcon-v0.0.1-Windows-x86_64.zip)** · [v0.0.1 发行说明](https://github.com/JHJ1848/Falcon/releases/tag/v0.0.1) · [操作与存档](reference/career/试玩说明.txt)

## 第一次起飞

解压整个 Windows 包，打开 `Nightfalcon/Nightfalcon.exe`。请将同名的 `.pck` 文件留在旁边。运行时无需联网，渲染使用 Forward+ 与 Vulkan。

- **生涯** · 从破晓航线开始。A / D 左右移动，W / S 调高度，Shift 加力。先瞄准航门，等机尾也通过再转弯。按 P 看示范，R 重新起飞。通过第一道门后，每局有一次按 F 复飞的机会。
- **自由飞行** · 直接进入任一空域，A / D 倾斜转弯，W / S 控制俯仰。P 改平，G 切换地标。Tab 直切驾驶舱，C 轮换机位，F2 进入摄影模式。
- **设备负荷偏高** · 在设置中选择节能画质、85% 渲染比例和 30 帧上限。更改 3D 渲染比例时，仪表和文字仍按窗口分辨率显示。

| 模式 | 玩法 |
|---|---|
| 竞速生涯 | 三片空域、九条航线、27 枚勋章。贴地补能，选择稳妥的高线或挑战低空双标。 |
| 无限接力 | 通关首条航线后开放。每段选一次补给，继续挑战或安全返航。 |
| 自由飞行 | 不限通关进度。探索九处地标，每处首次抵达奖励 450 CR。 |
| 战机机库 | 夜隼、霜矛、玄鳐共享资金。每架飞机有八个部位，各自从一级升到五级。 |
| 动力试车 | AX-72A 启停、加力、剖视、展开和 20 道装配演示。 |
| 经典裂谷 | 独立的五门狭谷和收翼挑战。 |

机型与性能为虚构设定。生涯采用街机式辅助飞行，自由飞行可自主转向。为兼容既有存档，用户数据目录继续使用「夜隼 · 裂谷穿行」。

## 从源码运行

克隆后用 **Godot 4.7.2 stable** 导入 [game/project.godot](game/project.godot)，等待初次资源导入完成，再按 F5。游戏源码、航线、模型、材质、声音、菜单实录及预烘焙资源都在仓库中。使用编辑器运行游戏无需安装 Python。

```sh
git clone https://github.com/JHJ1848/Falcon.git
cd Falcon
godot --editor --path game
```

在 Windows 上使用 Python 3.11 或更新版本构建。为相同版本的 Godot 安装 Windows 导出模板，准备好 PATH 中的 `godot`，也可以在命令后加 `--godot "Godot 控制台程序的完整路径"`。

```powershell
python tools/build_windows.py --release
```

去掉 `--release` 会只导出 `work/ship/Nightfalcon.exe` 和配套资源。加上它还会串行执行 17 组发行检查并生成 `artifacts/Nightfalcon_Windows.zip`。检查需要能运行游戏的显卡和桌面环境，使用隔离的测试存档。已有解压好的模板可加 `--templates` 指向包含 Windows x86_64 调试与发行模板的文件夹。

## 游戏资源与许可

[素材来源](reference/career/夜隼素材来源.md) · [Godot 与第三方许可](reference/career/GODOT_LICENSES.txt)

仓库仅维护 Godot 游戏、运行资源、Windows 构建与验证脚本和随包说明。主菜单需要的循环背景位于 `game/menu/canyon.ogv`。非运行时制作素材与本地导出目录不会进入版本库。
