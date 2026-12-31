# 夜隼第一人称座舱 | 复建与验收

先看游戏中低头、左右侧视和滚转时的实际画面。Blender 总装用于检查形体、骨架和材质。渲染、动态照明和仪表数值以 Godot 为准。

## 造型依据

| 公开证据 | 在游戏中可核对的部分 | 限制 |
| --- | --- | --- |
| [洛马训练资料封面](https://sustainability.lockheedmartin.com/content/dam/lockheed-martin/rms/documents/f35-training/F-35-Lightning-II-PC-bifold-Blue_2015.pdf#page=1)及[另外三组展品照片](shell/REFERENCES.md) | 拱框、密封条、遮光罩、面板转角、两侧不同的开关和屏下设备 | 公开模拟器有不同批次。采用最清楚可见的轮廓和装配关系 |
| [洛马任务系统论文第 12–14 页](https://www.f35.com/content/dam/lockheed-martin/eo/documents/webt/F-35_Mission_Systems_Design_Development_and_Verification.pdf#page=13) 和 [Military Aerospace 的英寸规格](https://www.militaryaerospace.com/computers/article/55248092/lockheed-martin-mitigating-obsolescence-in-f-35-cockpit-displays-avionics) | 单块 20 × 8 英寸宽屏，按 508 × 203.2 mm 标定。四区依次显示发动机、姿态、地形和舵面 | 公开硬件为 2560 × 1024。游戏仪表以实时 1600 × 640 或 1000 × 400 渲染，按游戏需求组织页面，采用公开介绍中的窗口组合方式 |
| [Collins 第三代头显](https://www.rtx.com/collinsaerospace/what-we-do/industries/military-and-defense/displays-and-controls/airborne/helmet-mounted-displays/f-35-gen-iii-helmet-mounted-display-system) | 默认跟随视线，按视线投影实际速度方向，低头读表时淡出 | 单目屏幕效果。传感器视场以 40° 水平、30° 垂直投射，默认移除固定组合平显 |
| [PPG 座舱透明件](https://www.ppg.com/en-US/aerospace/product/f-35/PLP0000018730) | 曲面舱盖、掠射角反光、近太阳散射和实际主屏的弱反射 | 透明件采用近似曲面，单次反射。未声称复现实际镀膜配方或全息光学硬件 |
| [Wraith Systems 全尺寸模拟操纵器，第 3–5、10–12 页](https://wraithsystems.com/wp-content/uploads/2021/12/Wraith-Systems-F-35-HOTAS-User-Guide-v1.3.pdf#page=3) | 左手油门，右手侧杆，帽形开关、护圈、拇指托位和掌托 | 非真机生产图。握把角度、活动行程与踏板位置按游戏手型和驾驶视角匹配 |
| [GS/FRP-2 掌背实物](https://gearrack.com/products/usaf-summer-flyers-gloves-type-gs-frp-2)和 [Valley Apparel CWU-27/P](https://valleyapparel.net/pdfs/27P.pdf) | 手背连续针织物、包指皮革和双排压线、袖口搭带、袖片接缝 | 手型、骨长、受力褶皱按中性持握姿势拟合。没有实物扫描或动捕 |
| [Propper 黑色 CWU 27/P 各部位与缝制](https://www.propper.com/media/wysiwyg/page-images/2016_Propper_Full_Line_Catalog.pdf#page=26)和 [Nordic Safety Systems 黑色 GS/FRP-2 材料说明](https://www.nordicsafety.se/files/pdf/nss-pds-nomex-gs-frp-2-flight-gloves.pdf#page=1) | 收口、拉链袋、贴合的薄皮手掌与针织手背。黑色分主布、搭扣、织带和皮革 | 合身程度、各处黑色深浅与磨损按游戏视角调整。不能据此判断特定 F-35 部队的配发服装 |

保留模拟器可辨认的差异。没有引入未经证实的歼-20 舱内布局、实际军用航电软件或隐藏功能。按钮、护盖与脚蹬表现空间层次，不能逐个点击。头显、舵面、姿态、导航、引擎参数和手臂跟随游戏。桌面版可用 Tab 入舱，鼠标直控时按 S 低头，其他模式用 Alt + S。F6 切换显示方式。

## 这次可以直接操作的部分

- 座舱默认在视野中绘制单色飞行符号。F6 保留旧组合平显，F7 自动回到头盔。姿态线参考世界地平线，速度方向取飞行器的实际速度向量。移开视线时，机头和航迹偏出视场会变成边缘指示，低头阅读实体屏幕时正常头显淡出。
- F7 在白天、NV 和 DAS 之间循环。[联合项目办公室](https://www.jsf.mil/hmds)说明了真实的六路红外拼接，参考[公开试飞录像](https://www.twz.com/12297/navy-presents-new-f-35-helmet-display-videos-and-flight-test-dangers)核对转头时的表现。NV 依据照度调整对比度和增益。DAS 按视轴单独渲染外景，剔除机身与内舱，允许约 104° 侧望和 78° 下视。用颜色与明度近似白热风格，未测算真实温度。只在 DAS 开启时绘制第二视图，暂停及离舱时停止。项目没有接入实物头盔、红外摄像机或双目光学。
- [全景触屏](https://www.jsf.mil/cockpit)和[试飞员介绍](https://www.codeonemagazine.com/f35_article.html?item_id=35)支持对多窗口的重排。游戏将 F8 设为四窗、混合与两宽窗切换。F9 聚焦实体屏，鼠标点击主区放大或收回，点底部箭头换位，点中央页签轮换隐藏内容，点顶栏切换布局。右键、Esc 或 F9 退出。聚焦时飞机仍在飞，鼠标用于读屏，键盘和手柄可继续操纵。触屏从更多菜单进入仪表。F10 在节、英尺、英尺每分、海里和公制之间切换，物理量本身保持不变，切换只影响当前架次中的仪表。
- 屏下独立备用姿态仪参考[公开座舱访谈](https://militaeraktuell.podigee.io/23-inside-the-f-35-cockpit)，从游戏姿态数据绘制。模拟器的输入手势、窗口内容、显示符号和备用表画面都是面向本游戏的实现。深俯视可见的坐姿、腿袋、腰带、拉链及座椅说明见 [lap/SOURCES.md](lap/SOURCES.md) 和 [shell/REFERENCES.md](shell/REFERENCES.md)。飞行员下身采用固定坐姿，踏板没有独立脚部 IK。

## 纹理和许可

布料和皮革的九张 1K 贴图位于 game/career/cockpit/surfaces。三组都是 [Poly Haven CC0](https://polyhaven.com/license)，来源尺寸、通道、作者及 SHA-256 见 [surfaces.json](surfaces.json)。没有将资料照片、厂商标志、PDF 或其他游戏资产嵌入场景。

- weave 使用 [Stretch Poplin](https://polyhaven.com/a/stretch_poplin)，knit 使用 [Cotton Jersey](https://polyhaven.com/a/cotton_jersey)，分别近似飞行服织纹和手套针织物。摄影为 colormass，处理为 Rico Cilliers。
- hide 使用 Rob Tuytel 的 [Leather White](https://polyhaven.com/a/leather_white)。以原图明度变化为黑色掌皮着色，保留纹理和粗糙度。
- albedo 为 sRGB，arm 的 RGB 依次是环境遮蔽、粗糙度、金属度，normal 为 OpenGL 切线法线。皮革与布料在一张手套表面连续过渡。UV2.x 记录静态近场遮蔽，UV2.y 记录材质或缝边位置。glTF 会翻转 V，着色器读取时还原。只在高画质桌面 Forward+ 开内舱近距动态阴影，低配保留法线和基础照明、降低仪表刷新频率并省去舱盖与屏幕补光。

- 握把表面使用 [Plastic 012 B](https://ambientcg.com/view?id=Plastic012B)，机加工表面使用 [Metal 049 A](https://ambientcg.com/view?id=Metal049A)。各有专用 OpenGL 法线和粗糙度图。盖板使用 [Fingerprints 006](https://ambientcg.com/view?id=Fingerprints006) 的法线和遮罩，只在反光处微弱显现。这六张 1K 原图按 [ambientCG CC0](https://docs.ambientcg.com/license/) 使用，来源与文件校验见 [finishes.json](finishes.json)。

## 黑色飞行服的版型和材质

- 先调截面再调反射。forge.py 的前臂参考半径从腕口约 36 mm 过渡到最宽处约 51 mm。保持握把、腕点和骨长不动。压褶由内肘和腕口向外衰减。调整曲线后，tailor.py 将压线中心重贴到成衣曲面，避免沿旧轮廓悬空。针脚沿中心线计长，游戏中间距约 2.7 mm，缩小时按像素覆盖率合并。
- 袖管按椭圆截面的真实弧长展开，接缝藏到下方，每圈恰好一幅纹理。手套按眼点定向局部投影，转折处仍有分区边界。主布、包边、缝线、粘扣、受力带和搭带各有粗糙度响应。薄皮用两档法线和缝边距离场，针织物保留纤维掠射反光。装备不靠自身发光提亮。
- 保持两个角色绘制图元。双臂和操纵器共一套蒙皮，下身另一个静态网格。UV2 材质码 0.034 和 0.038 标记左右前臂，分别用油门握力与侧杆受力驱动细褶法线，低配略去这一层。大褶由网格和蒙皮控制，未启用实时布料解算。
- 在 work/suit/review 查看 down、stick、throttle 与 night_deck 的玩家视角。glove_left、glove_right、sleeve、suit、zip 和 night_hand 采用检查专用视角，临时改变视场和俯角以检查针脚、拉链与暗部，游戏默认视角不变。对比时重点看指尖与握把是否可分、腕口是否鼓起、亮点是否闪烁、膝部拼片在侧光下有没有断层。
- 新旧工程独立保留。当前总装用 BlackSuit，历史头显版用 HelmetDeck。总装附带 Side stick | detail 检查相机。设置 FALCON_PROOF=1 后重建总装，会输出 station.png 和 glove.png 两张 Cycles 棚拍检视图。压缩包收录模型、制作脚本、材质、参考说明和局部校验，运行游戏需要完整工程。

## 从源件到实机

工具为 [Bob CLI 1.4](https://github.com/Bndrwe/bob/releases/tag/v1.4)、Blender 5.4.0 Alpha 构建 a7d5c84e251a、Godot 4.7.2、带 NumPy 和 SciPy 的 Python。下载的 Windows 版 Bob 可执行文件经发行页清单校验。设置 BOB、ASTRA_BLENDER、ASTRA_GODOT 指向本地程序，或沿用项目的 tools/job.py 本机配置。生成区默认为 work/cabin_lab，Bob 也可放在这里。所有命令均从游戏仓库根目录运行。

~~~powershell
python tools/cockpit/shell/build.py --blender
python tools/cockpit/build.py
python tools/cockpit/build.py --glass
python tools/cockpit/lap/build.py
python tools/job.py godot cabin_import --headless --import
python tools/job.py godot crew_ver --headless --quit-after 70 --script ../tools/cockpit/verify.gd -- --career-sim
python tools/job.py godot crew_stills --fixed-fps 30 --resolution 1920x1080 --quit-after 180 --script ../tools/cockpit/inspect.gd -- --career-sim
python tools/job.py godot optics --fixed-fps 30 --resolution 1920x1080 --quit-after 345 --script ../tools/cockpit/checkout.gd -- --career-sim
python tools/job.py godot suit_flight --fixed-fps 30 --resolution 1920x1080 --quit-after 410 --script ../tools/cockpit/inspect.gd -- --career-sim --motion --fitting
python tools/cockpit/build.py --master
~~~

1. shell/build.py 以毫米绘制八份 Bob 工程。forge.py 生成第九份 station.pipe 和带骨点的 pattern.json。canopy.pipe 是第十份，lap/build.py 独立构造第十一份 lap.pipe。Bob 在严格模式实际求值，保留具名实体 OBJ。不要使用跳过 Bob 的占位几何。
2. shell/finish.py 与 tailor.py 在 Blender 导入原始实体。手套按 1.05 mm 体素合并后整理腕口、指节褶皱与拼缝。保留高模和原始截面，交付网格按用途减面。每顶点最多四个骨骼影响。对两个腕点、两套操纵器和三十节手指使用同一套 39 骨骨架。
3. Blender 原点为眼点，正 Y 朝机头、正 Z 向上。导出后 Godot 负 Z 向前、正 Y 向上。游戏读取四个 GLB，头显模式不装固定投影器。hotas.gd 按握把枢轴求腕点，固定上臂和前臂长度，分配前臂扭转。改比例时同步核查骨点、手套、拇指和底座净空。
4. 遮光罩和框架以屏面射线、俯视和偏航扫描检查。verify.gd 检查 125 个输入组合的骨长、腕点和旋转，在中位及八个极端姿势投影蒙皮顶点检查屏面遮挡。Blender 另检查右手与关键拨帽的静止接触。局部接触和离散抽检不等于连续碰撞证明，换握把后仍需近景审片。
5. inspect.gd 以隔离存档取实机画面。命令末尾追加 --motion 并将 --quit-after 改成 410，生成 240 帧连续的加力、转弯与回正画面。追加 --fitting 会沿玩家可用的视角范围查看左右手，输出到 work/suit/take。checkout.gd 在独立测试存档中调到游戏夜间以检查暗光，低配测试在末尾加 --low-fx。检查日志的 MOTION READY、角度变化和读数更新。
6. assemble.py 重新打开四份源文件，写入 source/masters/BlackSuit/Nightfalcon.blend 并回读检查。总装保存可编辑骨架、隐藏的原始件、高模、十一份 Bob 文本与打包贴图。主屏只在总装预览时使用实机静帧，优先使用 checkout.gd 生成的 atlas.png。备用表、镜片和传感器等实时显示以 Godot 为准。舱盖及可选平显默认隐藏，按需在 COL_Optics 打开。模型工程、截图、试玩包和临时缓存均留在游戏仓库的本地忽略目录。
