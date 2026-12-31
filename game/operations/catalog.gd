extends RefCounted

# Stable IDs are also the keys in the pilot's logbook.
enum { LOW, PASSAGE, AEROBATICS, EMERGENCY, FORMATION, GHOST, RECON, PURSUIT, SHADOW }
const TITLES := ["极限低空", "峡谷穿梭", "空中特技", "紧急迫降", "编队飞行", "幽灵竞速", "空中侦察", "空中追逐", "隐蔽侦察"]
const GLYPHS := ["sweep", "route", "orbit", "shield", "wings", "cycle", "target", "jet", "director"]
const LIMITS := [65., 75., 90., 180., 80., 0., 115., 100., 165.]
const GOALS := [
	"保持离地 30 米以内，累积 3 000 分",
	"依次穿过岩隙、石拱、桥底和双岩洞",
	"完成 3 种不同动作，累积 3 000 分",
	"单侧发动机失效后，返场着陆并停稳",
	"保持编队 12 秒，其中同步转弯 2 秒",
	"抢在自己的历史最佳航迹前抵达终点",
	"依次拍摄地标和大桥，带回两张照片",
	"从后方跟踪目标，累计截获 18 秒信号",
	"拍摄两处目标，避开侦测，从任一出口撤离",
]
const TIPS := [
	"速度至少 486 km/h。贴地越久，连击倍率越高。",
	"瞄准方框中心。漏过任一通道即告失败。",
	"1 滚筒    2 筋斗    3 倒飞满 2 秒后再按一次    4 眼镜蛇",
	"I 进近引导    L 起落架    N 襟翼    Ctrl 减速",
	"跟住领机左后方的指示框，模仿它的倾斜方向。",
	"橙色幽灵机沿个人最佳航迹飞行。可自由选择路线。",
	"距离 180–1 050 米，离地 55–400 米。对准后按 K 或 R3。",
	"保持 60–320 米间距。超出 1 000 米持续 12 秒，目标将逃逸。",
	"K 拍摄，G 切换目标或出口。低飞或绕到山后可降低暴露。",
]
const TRICKS := ["滚筒", "筋斗", "倒飞", "眼镜蛇"]
const LOW_GOAL := 3000
const TRICK_GOAL := 3000
const JOIN_TIME := 12.
const TURN_TIME := 2.
const SITES := 2

# The mission selector and the paused control reference share one set
# of device-specific instructions.
static func tip(id:int, pad:bool, touch:bool) -> String:
	if pad:
		match id:
			SHADOW:return "R3 拍摄，RB 切换目标或出口。低飞或绕到山后可降低暴露。"
			AEROBATICS:return "十字键    ← 滚筒    ↑ 筋斗    ↓ 倒飞与改平    → 眼镜蛇"
			EMERGENCY:return "十字键    ↑ 进近    ↓ 起落架    ← 襟翼     LT 制动"
			RECON:return "距离 180–1 050 米，离地 55–400 米。对准后按 R3。"
	elif touch:
		match id:
			SHADOW:return "轻触拍摄或切换目标。低飞或绕到山后可降低暴露。"
			AEROBATICS:return "点选特技，倒飞满 2 秒后轻触改平。"
			EMERGENCY:return "轻触进近打开引导，放下起落架和襟翼，落地后按住制动。"
			RECON:return "距离 180–1 050 米，离地 55–400 米。对准后轻触拍摄。"
	return TIPS[id]

static func build_slalom(terrain) -> void:
	preload("res://operations/slalom.gd").build(terrain)
