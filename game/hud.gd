extends "res://career/instrument_style.gd"
var telemetry=StyleBoxFlat.new()
func _ready():
    telemetry.bg_color=Color(.012,.031,.049,.64)
    telemetry.border_color=Color(.82,.92,1.,.21)
    telemetry.set_border_width_all(1)
    telemetry.set_corner_radius_all(12)
    telemetry.anti_aliasing=true
func line(a,b,color=Color(.97,.978,.93,.72),weight=1.25):
    draw_line(a,b,Color(.025,.031,.032,.45),weight+1.61,true)
    draw_line(a,b,color,weight,true)
func label(pos,txt,pt=16):
    var font=bold
    draw_string_outline(font,pos,txt,HORIZONTAL_ALIGNMENT_CENTER,350,pt,4,Color(0,0,0,.59))
    draw_string(font,pos,txt,HORIZONTAL_ALIGNMENT_CENTER,350,pt,Color.WHITE)
func _draw():
    if not game:return
    var p=game.pilot
    var center=size*Vector2(.5,.418)
    var ink=Color(.97,.994,.937,.821)
    var cue=Color(1,.742,.353,.927)
    var h=Vector2.RIGHT.rotated(-p.bank*.361)
    var n=Vector2.UP.rotated(-p.bank*.361)
    for s in [-1,1]:
        line(center+h*18*s,center+h*52*s,ink)
        line(center+h*52*s,center+h*52*s+n*6,ink)
        line(center,center+Vector2(7*s,-5),ink)
        for j in range(-3,4):
            var start=center+Vector2(132*s,j*16)
            line(start,start+Vector2(s*(11 if j==0 else 4),0),ink,.94)
        var cursor=center+Vector2(129*s,36-72*(p.speed/285 if s==-1 else p.fold))
        line(cursor,cursor-Vector2(s*6,4),ink)
        line(cursor,cursor-Vector2(s*6,-4),ink)
    for j in range(5):
        var q=Vector2(size.x*.5+(j-2)*22,size.y*.168)
        var length=7
        line(q+Vector2(-length,0),q+Vector2(length,0),ink if j<p.passed else Color(1,1,1,.42),3.612 if j<p.passed else 1.3)
    if p.frame_id==0 and p.d>2490-p.warning_range and p.d<3215:
        for s in [-1,1]:
            var a=center+Vector2(s*(96-p.fold*31),68)
            line(a,a+Vector2(s*11,-7),cue,2)
            line(a,a+Vector2(s*11,7),cue,2)
    if game.shooting:return
    draw_style_box(telemetry,Rect2(24,21,272,89))
    draw_string(bold,Vector2(40,51),"经典裂谷",HORIZONTAL_ALIGNMENT_LEFT,154,19,INK)
    draw_string(gauge,Vector2(173,51),"%02d  /  05"%p.passed,HORIZONTAL_ALIGNMENT_RIGHT,105,19,SKY)
    draw_string(gauge,Vector2(40,88),"%.1f kN    %.2f kg/s    %.0f kg"%[2*p.engine.thrust,2*p.engine.flow,2*p.engine.fuel_kg],HORIZONTAL_ALIGNMENT_LEFT,243,16,MUTED)
    var right=size.x-259.
    draw_style_box(telemetry,Rect2(right,21,235,89))
    draw_string(gauge,Vector2(right+15,54),"%.0f km/h"%(p.speed*3.6),HORIZONTAL_ALIGNMENT_LEFT,160,26,INK)
    draw_string(gauge,Vector2(right+147,53),"N1 %d%%"%roundi(p.engine.n1*100.),HORIZONTAL_ALIGNMENT_RIGHT,73,15,SKY)
    draw_string(gauge,Vector2(right+16,88),"%s   × 2"%Profile.catalog[p.frame_id].power,HORIZONTAL_ALIGNMENT_LEFT,130,17,MUTED)
    draw_string(bold,Vector2(right+136,88),"加力" if p.engine.burner>.05 else "巡航",HORIZONTAL_ALIGNMENT_RIGHT,84,16,AMBER if p.engine.burner>.05 else SKY)
    var height=size.y-81.
    var copy="Z / X   油门      Q   自动      Shift   加力      B   试车台      Esc   主菜单"
    if p.clock<5.6:
        copy="W A S D   调整方向       Shift   加力"+("      空格   收翼" if p.frame_id==0 else "")+"      Esc   主菜单"
    if game.demo:copy="航线演示     ·     R   接管重飞     ·     Esc   主菜单"
    var tone=INK
    if p.failed:
        copy="错过航门     ·     R   重新起飞     ·     Esc   主菜单"
        tone=WARN
    elif p.victory:
        copy="航线完成"+("     + %d CR"%game.payment if game.payment>0 else "")+"     ·     R   重飞     ·     Esc   主菜单"
        tone=SKY
    elif p.frame_id==0 and p.d>2350-p.warning_range and p.d<3189 and p.fold<.999:
        copy="接近窄门    ·    按住空格收拢主翼"
        tone=AMBER
    var band=bold.get_string_size(copy,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+46.
    draw_style_box(telemetry,Rect2((size.x-band)*.5,height,band,49))
    draw_string(bold,Vector2((size.x-band)*.5,height+31),copy,HORIZONTAL_ALIGNMENT_CENTER,band,17,tone)
