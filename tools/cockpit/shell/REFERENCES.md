# 夜隼座舱硬表面参考与复建

这套为游戏视角制作的座舱以公开展示器和训练设备照片为造型依据。四份资料均已目视核对。不同展品的侧板配置有差异，以下注明了采用的部分。照片仅供比对轮廓和部件位置，没有作为贴图嵌入模型。

## 参考与取舍

* [Lockheed Martin，F-35 Lightning II Training，封面](https://sustainability.lockheedmartin.com/content/dam/lockheed-martin/rms/documents/f35-training/F-35-Lightning-II-PC-bifold-Blue_2015.pdf#page=1) 展示座舱拱架厚度、左侧短把手、宽屏上盖中间的凸起、右侧带警戒纹护盖和屏下独立设备。对应 Canopy、Coaming、Starboard、Footwell。
* [Ahunt，加拿大航空航天博物馆展出的 F-35 模拟座舱，原始照片 2048×1536](https://commons.wikimedia.org/wiki/File:Lockheed_Martin_F-35_Lightning_II_mock-up_instrument_panel.JPG) 可看清罩壳上下翻边、圆角与侧肩连续过渡、宽屏留边、屏下中央设备和两侧独立腿部空间。取其遮光罩与腿部结构，取消此前整圈等距功能键和两块对称格栅。
* [Gian Piero Siroli，CERN Academic Training 讲义第 4 页](https://indico.cern.ch/event/438526/attachments/1211417/1767337/cyber_warfare_GPSiroli_2.pdf#page=4) 正面照片展示左侧条纹拉钮、开关、右侧带黄色外框的红护盖、中央备份仪表及旋钮。采用相对位置与色彩，保留屏下深色镜片，无静态飞行数值。
* [FAMU–FSU College of Engineering，Team 514 设计评审第 4 页](https://web1.eng.famu.fsu.edu/me/senior_design/2023/team514/assets/Deliverables/DesignReviews/SD%20T514%20VDR5%20230221.pdf#page=4) 俯视图用于核对舱沿锁口、螺钉座、脚蹬轮廓、右侧次级黄色护盖和两边设备高度差。

比例按既有相机、手部运动空间和 5:2 屏幕开口适配。细小的线束走向、卡箍间距、铸件厚度、紧固件规格和刻度位置是依据可见构造做的近似。未依据生产图纸定尺。Optical 是游戏沿用的可选固定投影器，仅在固定抬显模式装配。常规头显模式移除此件。侧面和下方硬件属于舱内造型，没有新设交互或模拟控制功能。

[Martin-Baker US16E](https://martin-baker.com/ejection-seats/us16e/) 的公开照片用于约束后背、坐垫与侧支撑的轮廓。靠背之后的遮挡壳按深度低头时的视锥封闭。该部分仅为可见游戏几何。

## 复建

在项目根目录运行下列命令，使用经校验的 Bob 1.4 和 tools/job.py 配置的 Blender。后台 Blender 限两个线程，无渲染。

    python -X utf8 tools/cockpit/shell/build.py --blender
    python -X utf8 tools/cockpit/shell/verify.py

build.py 可修改尺寸、工位和配色，按毫米生成八份原生 Bob 程序，依次调用 bob eval --strict --scene 导出 OBJ，日志与源文件同名。finish.py 在 Blender 中导入 Bob 的 Z 朝上实体，将每个零件保留为具名顶点组，归档原始组和飞行组，整理法线、三角面、等密度 UV、切线并计算近场环境遮蔽。housing.blend 内置八份 .pipe 和复建脚本，可单独打开。生成文件保留在 work/cabin_lab/shell。构建通过 Blender 净空检查和 GLB 校验后自动复制到游戏资源目录。

## 数据约定

* 视点在原点，Blender 的正 Y 指向机头，GLB 的负 Z 指向机头。
* 屏幕在眼前 466.71 毫米，参考 720 像素高视窗的投影范围为横向 ±260、向下 193 到 401。实际画面由 Godot 使用完整 0 到 1 UV 的单张面片绘制。
* ShellBody 和 OpticalMount 各一张网格，各一个图元。GLB 内不含相机、灯光和脚本。
* COLOR_0.rgb 直接保存 palette.json 的归一化数值，alpha 是饰面分区。UV0 使用 100 毫米一周期的盒状投影。UV2.x 存储 38 毫米范围的近场环境遮蔽，1 表示无遮挡。UV2.y 固定为 0.5。
* Blender 使用 27,405 条射线检查屏面几何净空，另对 10 个俯视角检查，浅俯视每档 211 个偏航位置，45° 及以上每档 361 个位置检查舱壁。结果见 blender.log。此检查只覆盖静态座舱及固定投影组件，驾驶员与实际飞行画面由游戏实机另验。
