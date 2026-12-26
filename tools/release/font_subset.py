"""Build the local OFL fallback from Google's Noto Sans SC variable font."""
import sys
from pathlib import Path
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

game = Path(__file__).resolve().parents[2] / 'game'
# Keep all Chinese/Japanese text, punctuation and symbols used by the game,
# including strings in the aircraft and route JSON files.
chars = set(range(0x20, 0x7f))
for source in game.rglob('*'):
    if source.suffix in ('.gd', '.tscn', '.godot', '.json') and '.godot' not in source.parts:
        chars.update(map(ord, source.read_text(encoding='utf-8-sig')))
chars.update(map(ord, "夜隼热启动制作组联系邮箱关于版本回报建议飞行测试您的航迹触摸屏双指推进摇杆刹车拍摄滑行返场出发暂停起飞收翼改平菜单操纵键盘鼠标拖动视角手势油门减速放轮操作方式侧滑松开自动复制已复制返回发射确定设置暂停推荐开发者常用信息进阶动作简体中文"))
font = TTFont(sys.argv[1])
missing = {chr(ch) for ch in chars if 0x4e00 <= ch <= 0x9fff and ch not in font.getBestCmap()}
if missing:
    raise ValueError('Missing ideographs '+str(missing))
options = subset.Options()
options.layout_features = ['kern', 'liga', 'locl', 'ccmp']
options.name_IDs = [0,1,2,3,4,5,6,13,14]
worker = subset.Subsetter(options=options)
worker.populate(unicodes=chars)
worker.subset(font)
font = instantiateVariableFont(font, {'wght': 520}, inplace=True)
dest = game / 'brand' / 'NotoSansSC-Falcon.ttf'
font.save(dest)
print(dest.name, len(font.getBestCmap()), dest.stat().st_size)
