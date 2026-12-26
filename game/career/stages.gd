extends RefCounted
# Distances are measured along the course datum (-Z). IDs never depend on
# display order in the UI and survive a change of aircraft.
const AREAS = ["潮汐海岸","赤岩盆地","白夜雪岭"]
const SORTIES = [
	# name, brief, length, portals, target time, beacon quota, stable seed
	["破晓航线","依次穿过航门，金色信标补能。低空双标另奖 180 CR",4300,5,27.5,8,711],
	["风车海峡","穿越海峡大桥，低空双标可额外补能 25%",5200,6,32.8,11,919],
	["日落潮汐","在高低交替的航门间保持连击",6150,7,38.5,14,1312],
	["赤岩回廊","贴地补能，穿过低空双标再拉起，每次另奖 180 CR",5650,6,35.1,12,7012],
	["断层切线","提前转向，瞄准航门中心",6850,8,42.0,17,7981],
	["余烬长峡","低空掠行，在连续转弯间补能",7500,9,45.6,20,8486],
	["雪线以北","控制滚转角，沿雪脊穿过低门",6800,8,41.5,18,12505],
	["极昼穿梭","在连续高差中保持精确航向",8000,9,48.2,21,14513],
	["白夜之巅","十座航门，冲击全程连击",9200,10,56.0,25,15819]
]

static func get_stage(id:int, leg:int=0) -> Dictionary:
	if id < 0: return {}
	var relay = id == 9
	var rank = mini(8,2+leg) if relay else id
	var info = SORTIES[rank]
	var region = leg % 3 if relay else id/3
	var weather = (leg/3+leg)%3 if relay else id%3
	return {
		"id":id, "region":region, "rank":rank, "leg":leg, "weather":weather,
		"name":"无限接力" if relay else info[0], "area":AREAS[region],
		"brief":"每段选择补给，挑战最远里程" if relay else info[1],
		"seed":107713+leg*15485863 if relay else info[6],
		"length":minf(8000.,5200.+420.*leg) if relay else float(info[2]),
		"gate_count":mini(10,6+(leg+1)/2) if relay else info[3],
		"par":0. if relay else info[4], "quota":0 if relay else info[5], "relay":relay
	}

static func duration(seconds:float) -> String:
	var cs = roundi(seconds*100.)
	return "%02d:%02d.%02d"%[cs/6000, (cs/100)%60, cs%100]
