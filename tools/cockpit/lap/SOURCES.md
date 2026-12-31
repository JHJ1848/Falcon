# 驾驶员坐姿下身

## 造型依据

* [洛马任务系统论文第 12 页，图 16](https://www.f35.com/content/dam/lockheed-martin/eo/documents/webt/F-35_Mission_Systems_Design_Development_and_Verification.pdf#page=12) 显示了两腿隔着中控台自然分开、膝盖低于主屏、弧形膝部拼片、腿部袋口和横向织带。模型以该视角确定两腿间距与膝部轮廓。
* [Valley Apparel CWU-27/P](https://valleyapparel.net/pdfs/27P.pdf) 的实物照和说明用于核对拉链式大腿袋、小腿袋和脚踝收口。游戏按用户指定改为贴身黑色，参考照片中的鼠尾草绿和宽松量不作为本版配色与松量依据。
* [Juggernaut.Case 飞行员坐姿实拍](https://juggernautcase.com/product_images/uploaded_images/ekb-features-3-fighter-pilot.jpg) 用于核对坐姿下大腿上表面的压平区域、织带位置和膝部斜向压褶。没有复制夹板、设备、商标或照片。
* [飞行员座舱内装备实拍](https://www.airandspaceforces.com/app/uploads/2026/02/180213-F-FD742-0118-scaled.jpeg) 用于核对服装上织带、接缝与金属搭扣的相对材质。仅参考可见造型，未按实机装具型号或非公开尺寸复原。

[Martin-Baker US16E](https://martin-baker.com/ejection-seats/us16e/) 确认采用一体式 MG5 约束系统。[美空军飞行装具适配现场](https://www.aftc.af.mil/News/Article/3788811/pilot-fit-facility-reaches-milestone-outfits-1000th-f-35-pilot/) 用于核对座姿和织带。腰带、胸前约束和扣件按可见外形拟合，仅供游戏内深度低头观察。

## 贴身版的剪裁与验收

* 调整大腿、小腿和腰腹截面，在髌骨前方保留活动余量。膝部加固片向膝侧收窄，拼缝沿外缘回折。腘窝和腰带附近保留局部压褶，腹部沿束带和门襟受力方向塑形。
* 将缝边压回实际布面，胸前采用双层遮边和错位啮合的短齿。腿袋口和织带分开裁片，腰带扣、收紧片、胸带与调整扣可在 Blender 中按结构选择。保留 PilotLap 单物件和一个游戏绘制图元。
* 近景对照 builds/HelmetReview 的 down、right_seat、belly 三个机位。低头时检查髌骨前方高光能否连续过渡到侧褶，右侧俯看时检查胸带边缘与门襟是否贴身，深俯时检查腿袋和腰带能否在暗部区分。冷暖光下都应看清织物和金属粗糙度差别。
* 主布与腿袋同用 0.03，sRGB 分别取 #292d32 和 #25292f。0.05 包边、0.07 缝线、0.09 调节片和 0.11 织带依次为 #181b1e、#484c50、#1e2226 和 #22262a。0.78 与 0.84 保留原扣件金属。最终光照与贴图采样由座舱着色器控制。

## 重建和验证

在游戏根目录执行 `python -X utf8 tools/cockpit/lap/build.py --stage` 仅在暂存目录构建和检查。去掉 `--stage` 后会将验算通过的模型复制到游戏目录。`--bob-only` 只生成 Bob 实体。脚本使用项目 tools/job.py 的低优先级和处理器约束。Bob 1.4 执行 `eval --strict --scene` 生成具名 OBJ，Blender 后台限两线程完成法线、缝线、UV、切线及近场遮蔽。导出前与游戏目录的 housing.glb 和 pilot.glb 绑定姿态求交，零相交才允许复制成品。

* 生成目录为 work/cabin_lab/lap。lap.blend 内用 15 个顶点组区分躯干、左右腿片、门襟、拉链袋和约束带等结构，并嵌入 lap.pipe、脚本和验算结果。clearance.json 的最近距离为顶点抽样值，单位为米。相交检查使用完整三角面与绑定姿态，没有模拟所有帧的手臂运动。
* 坐标系以眼点为原点，Blender 的正 Y 对应机头，导出后 Godot 的负 Z 对应机头。半径与布料褶皱按现有脚舱净空手工拟合。模型为静态服装，未绑定手臂、操纵器或动态布料。
* 飞行模型使用单个图元。裤片纵向按每 242 毫米重复一次，周向按腿部两次、躯干三次闭合，压线沿各自曲线长度取样。主裤片的 UV 接缝藏在膝后，躯干将 UV 接缝收在背后。顶点色为 sRGB 数值，UV2.x 记录近场遮蔽。Blender 导出时翻转 V，glTF 的 TEXCOORD_1.y 为 1 减材质码，与 fabric.gdshader 一致。
