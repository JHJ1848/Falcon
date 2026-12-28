# 夜隼多平台构建与正式更新渠道

[build.py](build.py) 导出桌面压缩包、Windows 安装程序、Android ARM64 预览 APK、宣传素材、说明和校验文件。[channel.py](channel.py) 生成差量、签名清单和最终校验文件。这两个命令均在本地执行，标签和 GitHub Release 另行发布。

## 从候选版迁移

RC.2 及更早版本需要手动升级一次。安装版复用相同 AppId 和当前用户安装目录，便携版完整解压到新目录。Android 预览版沿用同包名和同证书，递增 versionCode。独立的 HUD QA 包和平台测试样板不参与正式分发。历史发行包和标签用于核对升级起点及恢复。正式频道读取 GitHub Latest，禁止将测试包标为 Latest。

## 准备环境

- 安装 [Godot 4.7.2 stable 与同版标准导出模板](https://godotengine.org/download/archive/4.7.2-stable/)，使用 Python 3.11 或更新版本。项目里的图标、字体和平台预设已经生成。
- 如需 Android，按 [Godot Android 导出说明](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html) 将 JDK 17 和 Android SDK 路径配置到编辑器。设置 `JAVA_HOME`、`ANDROID_HOME`。本次使用 SDK Platform 36、Build Tools 36.1.0 和 Platform Tools。
- `--preview-key` 只接受本机的 Android 调试签名密钥，使用默认别名 `androiddebugkey`。密钥保存在仓库和发行目录以外，复用同一密钥才能覆盖上一个同包名的测试版。此工具不处理商店签名。
- 桌面更新器使用 Go 标准库（当前构建使用 Go 1.27.5），把 go 放入 PATH 或设置 GOEXE。构建脚本关闭外部模块下载、CGO 和工具链自动切换。签署发布清单还需要 Windows、Python 的 cryptography 和 pywin32。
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
## 正式版签署和发布

1. 同步游戏、桌面 PE、Android 版本、`game/brand/release.json` 和 [history.json](../../game/updates/history.json)。长期使用同一把渠道密钥。安装器和 APK 仍需各自独立的签名流程。
2. 在干净的版本目录打出所有目标。保留上一版原始桌面 ZIP 和 `SHA256SUMS.txt`，在构建前比对上一版公开摘要。指定上版目录可生成按资源复用的增量 ZIP。仅发全量时，省略 `--base` 和 `--old-build` 两个参数。
3. `FALCON_FEED_KEY` 指向仓库外当前 Windows 用户保护的 DPAPI 文件。签署流程核对公钥与程序内置值一致。首次建立全新独立渠道才会用到 `init-key`。沿用既有渠道时不要覆盖密钥，换钥须先提供客户端迁移版本。清单签名与 Windows 发布者身份是两个独立检查。

```powershell
python -X utf8 tools/release/build.py --iscc "$env:ISCC" --preview-key "$env:FALCON_ANDROID_KEY"
python -X utf8 tools/release/channel.py seal --key "$env:FALCON_FEED_KEY" --out artifacts/v0.1.0 --base "$env:FALCON_PREVIOUS" --old-build 1002
& $env:GODOT --headless --path game --audio-driver Dummy --script ../tools/release/check_updates.gd -- --career-sim "--feed=$PWD/artifacts/v0.1.0/nightfalcon-stable.json"
```

4. 核对目标包的文件名、体积、签名清单和 SHA-256。验证篡改拒绝、断点、完整包回退、存档保护和启动确认。Windows、Linux 更新器只处理程序目录中经过签名清单认证的游戏文件。新主菜单回执超时或启动失败时还原备份。若断电留下未完成事务，退出游戏后使用完整 Setup 修复或将便携版解压到新目录。
5. 按提交打标签，先建草稿并上传清单所列附件及 `SHA256SUMS.txt`，逐项核对 [GitHub 的附件元数据](https://docs.github.com/en/rest/releases/assets)。再公开为 Latest。保持 `nightfalcon-stable.json` 名称不变。避免对已签署的相同版本重新打包。
6. 使用隔离档案加 `--live-release` 核对当前版本。针对首次迁移，可给上面的验证脚本传入 `--live-release --legacy --download --interrupt --install-root=<旧版解压测试目录>` 模拟有检查能力的旧客户端，或加 `--target=android-arm64`。旧版副本需要放入当前更新器才能读取 Windows 代理设置。不要对玩家安装目录运行。只在 Android 隔离设备上做安装授权、取消、重试与重启验证。

更新检查和下载使用匿名 HTTPS。客户端通过 [Godot Crypto](https://docs.godotengine.org/en/4.7/classes/class_crypto.html) 和内置公钥核验签名，再验包体。桌面辅助程序独立重新检查。Android 预览 APK 采用 [PackageInstaller.Session](https://developer.android.com/reference/android/content/pm/PackageInstaller.Session)，连接权限及安装来源声明仅用于侧载更新流程。商店包需要单独适配渠道。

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

## 移动屏幕与多指预览

使用 Godot 4.7.2 stable。先按上面的导入命令生成资源缓存，设置 GODOT 指向本机可执行文件。预览跳过正式存档读写，关闭窗口后丢弃预览里的配置。需要检查跨进程持久化时使用独立的测试用户。

```powershell
python -X utf8 tools/release/mobile.py --choose
python -X utf8 tools/release/mobile.py --device iphone-island --landscape-right --start flight --map 3 --language en
python -X utf8 tools/release/mobile.py --device ipad --scale 0.5 --start menu
```

- F5 切换安全区与触点轮廓，F10 交换横屏方向。模拟屏幕的像素、非对称边距和圆角参考线见 [布局表](../../game/systems/hud_layout.gd) 和 [预览图层](preview_glass.gd)。触控预览使用桌面显卡和桌面输入。
- 鼠标模拟一个触点。I、J、K、L 驱动摇杆，F6 按住推力，F7 收翼，F8、F9 触发两项技能。虚拟手指可同时按下。
- `--map 0/3/6` 选海岸、峡谷或雪岭第一条航线。可选择每个地区的其他变体。用 `--help` 查看设备、语言及画质选项。
- 正式游戏内的「设置 → HUD / 触控」允许桌面端编辑布局。预览会话不会把修改写入玩家的档案。

## 移动回归与帧时间

```powershell
python -X utf8 tools/release/check_locale.py
& $env:GODOT --headless --path game --audio-driver Dummy --fixed-fps 60 --script ../tools/release/check_mobile.gd -- --career-sim
& $env:GODOT --headless --path game --audio-driver Dummy --fixed-fps 60 --script ../tools/release/check_language.gd -- --career-sim
& $env:GODOT --headless --path game --audio-driver Dummy --fixed-fps 60 --script ../tools/release/check_input.gd -- --career-sim
python -X utf8 tools/release/mobile.py --device android --scale 0.9 --bench 60 --seconds 45 --language en
python -X utf8 tools/release/mobile.py --device iphone-se --bench 60 --compatibility --seconds 30
python -X utf8 tools/release/mobile.py --device ipad --map 6 --scale 0.5 --bench 60 --seconds 28 --cycles 3
```

前三个引擎脚本跑隔离档案。性能测试必须有图形设备。测量采用单进程、关闭垂直同步、按真实时间驱动的航班，建议逐条运行。可选 Python 包 `psutil` 增加进程常驻内存采样。报告默认写入 `work/mobile/` 下的独立目录，`--out` 可指定新目录。以 `benchmark.json` 的实际窗口尺寸为准。如果未离地、四触点未同时生效、飞行失败、引擎报错或切换时旧场景未释放，脚本会返回失败。测试桌面 Vulkan、OpenGL 时分别使用默认选项和 `--compatibility`。

每个成功的 `--bench` 目录包含逐帧 `benchmark.json` 和离线 `frame-report.html`。打开报告可载入另一轮 JSON，叠加帧时间、切换观察组并定位最慢帧。[空白评测页](frame_report.html) 也可直接打开，选择单轮或[本轮汇总记录](../../reference/release/benchmarks/windows-mobile-20261228.json)。所有记录由浏览器在本机读取。文件中的设备名表示模拟的屏幕规格。

新增中文内容要同步 [英文语料](../../game/i18n/en.json) 并重建字体子集。新增通话还要同步 [双语字幕](../../game/i18n/radio.json)、两种录音和素材来源。游戏离线读取已经完成的录音，玩家无需安装语音引擎。

## iOS 工程

在本机 Godot 安装同版本 iOS 导出模板。用以下命令在不同的新目录生成可转移的 Xcode 工程，详见 [移动端适配与评测](../../reference/release/移动端适配与评测.md)。

```powershell
python -X utf8 tools/release/ios_project.py --out work/ios-device
python -X utf8 tools/release/ios_project.py --out work/ios-sim --simulator
python -X utf8 tools/release/ios_project.py --out work/ios-device --check-only
python -X utf8 tools/release/ios_project.py --out work/ios-sim --simulator --check-only
```

生成脚本在临时副本中满足 Godot 导出器的团队字段非空检查。导出后清除临时标记及签名配置，写入应用名称的英、简中本地化，并校验横屏、隐私清单、启动画面、图标、引擎架构和包内实际资源。禁止在预设或生成脚本中填入私钥或签名口令。需要重新生成 iOS 图标时按上面步骤准备 Resvg，安装 FFmpeg，然后运行 `node tools/release/brand.cjs --ios-only`。

将包含 PCK、工程、框架、资源和隐私清单的**完整目录**拷到 Mac。先对模拟器目录执行以下命令。在 Xcode 里选择可用的 iPhone 和 iPad 模拟器分别运行。

```sh
xcodebuild -list -project Nightfalcon.xcodeproj
xcodebuild -project Nightfalcon.xcodeproj -scheme Nightfalcon -configuration Release -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

在真机目录用 `open Nightfalcon.xcodeproj` 打开工程。选中应用 Target，检查签名团队、唯一 Bundle ID、开发配置及实际连接的设备，经账号所有人授权再签名运行。单独核对实际设备的 Metal、纹理、系统手势和音频恢复。发布时切换正式标识，递增构建号，核对隐私、图标、签名和分发配置，再按 [Apple TestFlight 说明](https://developer.apple.com/testflight/) 在获准的账号上归档、验证及上传。仓库脚本不联系外部构建机或分发平台。
