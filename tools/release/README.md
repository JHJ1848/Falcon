# 夜隼多平台候选包

这套工具将本机游戏导出到版本目录，生成桌面压缩包、Android 预览 APK、图形素材包、说明与 `SHA256SUMS.txt`。不创建 Git 标签，不上传文件。原有 Windows 正式发行流程仍使用 [build_windows.py](../build_windows.py) 和独立的 17 组检查。

## 准备环境

- 安装 [Godot 4.7.2 stable 与同版标准导出模板](https://godotengine.org/download/archive/4.7.2-stable/)，使用 Python 3.11 或更新版本。项目里的图标、字体和平台预设已经生成。
- 如需 Android，按 [Godot Android 导出说明](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html) 将 JDK 17 和 Android SDK 路径配置到编辑器。设置 `JAVA_HOME`、`ANDROID_HOME`。本次使用 SDK Platform 36、Build Tools 36.1.0 和 Platform Tools。
- `--preview-key` 只接受本机的 Android 调试签名密钥，使用默认别名 `androiddebugkey`。密钥保存在仓库和发行目录以外，复用同一密钥才能覆盖上一个同包名的测试版。此工具不处理商店签名。
- 预留约 8 GB 的构建空间。可分别指定 `--work` 和 `--out` 指向其他磁盘。

## 从仓库根目录执行

以下 PowerShell 示例假定 Godot 控制台程序已经设置为环境变量 `GODOT`。路径含空格时保留双引号。

```powershell
python -X utf8 tools/release/build.py --platform windows linux macos
python -X utf8 tools/release/build.py --platform windows --iscc "C:\Program Files\Inno Setup 7\ISCC.exe"
python -X utf8 tools/release/build.py --preview-key "$env:APPDATA/Godot/keystores/debug.keystore"
```

第一条只打桌面压缩包。第二条生成 Windows 便携版和安装版。第三条打四个平台，追加 `--iscc` 也可同时打 Windows 安装版。只要 Android 时追加 `--platform android`。可通过 `--sdk-build` 指定含 `zipalign`、`aapt2` 和 `lib/apksigner.jar` 的工具目录。

安装版使用 [Inno Setup 7](https://jrsoftware.org/isdl.php) 和简体中文消息文件，构建时仅打入已导出的 EXE、PCK 和说明文件。请在全新的输出目录创建候选版，避免混入旧产物。后续版本保持 `AppId` 和安装范围不变，并递增 Windows 四段式文件版本。安装和卸载支持 `/VERYSILENT /SUPPRESSMSGBOXES /NORESTART`。发布前在测试账户下验证初装、同版本修复、启动、卸载和存档保留。当前脚本不签名，正式分发前需对程序、卸载器和安装器使用可信签名和时间戳，并在签名完成后计算校验和。

默认工作区为 `work/rc`，输出至 `artifacts/v版本号`。不要将工作区内的未签名 APK 发给玩家。Windows 和 Linux 包保留程序旁的 PCK。macOS 将说明放在应用包外，避免改动已签名的资源。Android 包保留两种启动图标 XML 引用，附带许可，完成 16 KB 对齐后执行 APK 签名与验证。

## 升级版本与重建标志

1. 同步 [project.godot](../../game/project.godot) 的版本、[release.json](../../game/brand/release.json) 的构建号和 [export_presets.cfg](../../game/export_presets.cfg) 的各平台版本。桌面应用名与旧存档目录分开配置，详见 [Godot 的数据目录说明](https://docs.godotengine.org/en/stable/tutorials/io/data_paths.html)。
2. 更新 [发版说明](../../reference/release/RELEASE.md) 和 [试玩说明](../../reference/career/试玩说明.txt)。个人标志、署名、电话和邮箱随包公开，在发布前核对这些字段。
3. 如果新增汉字，先用 `fonttools` 和 [Noto Sans SC 可变字体原文件](https://github.com/google/fonts/tree/main/ofl/notosanssc) 重建字体子集。字体使用 [SIL OFL 1.1](../../reference/release/OFL-NotoSansSC.txt)。
4. 用 [falcon.svg](../../game/brand/falcon.svg) 编辑隼首，用 [wordmark.svg](../../game/brand/wordmark.svg) 编辑字标。运行 `brand.cjs` 重建启动图、Windows ICO、Apple ICNS、Android 自适应图标、发版封面和开发者名片。

```powershell
python -X utf8 tools/release/font_subset.py "NotoSansSC.ttf"
npm install --prefix work/brand --no-save @resvg/resvg-js@2.6.2
$env:NODE_PATH = (Resolve-Path "work/brand/node_modules").Path
node tools/release/brand.cjs
```

## 最小验证

```powershell
& $env:GODOT --headless --path game --import
& $env:GODOT --headless --path game --audio-driver Dummy --fixed-fps 60 --script ../tools/release/check_input.gd -- --career-sim
& $env:GODOT --headless --path game --audio-driver Dummy --fixed-fps 60 --script ../tools/verify_sorties.gd -- --career-sim --deployment --systems
```

第一组验证覆盖主菜单「关于」、三种键鼠操控、旧配置回退、双指起飞、返场构型、摄影和回放。第二组验证菜单出动、起飞和任务系统。两组都使用隔离档案。导出后可以在解压目录运行游戏本身的无窗口测试。

```powershell
.\Nightfalcon.exe --headless --audio-driver Dummy --fixed-fps 60 -- --career-test --free-test --low-fx
```

```sh
./Nightfalcon.x86_64 --headless --audio-driver Dummy --fixed-fps 60 -- --career-test --practice --low-fx
```

检查日志中出现 `CAREER_CHECK true` 且没有脚本错误。候选包采用 Windows 未签名、[macOS 临时签名且未公证](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_macos.html)、Android 调试密钥签名。无窗口检查不覆盖显卡、实际触感或设备上的安装体验。
