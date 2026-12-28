extends Control

const SYMBOL=preload("res://brand/falcon.svg")
const WORD=preload("res://brand/wordmark.svg")
const CREATOR=preload("res://brand/jhj1848.jpg")
var hub
var initial:="copy_mail"
var info:Dictionary
var feedback:Label

func _picture(parent,texture:Texture2D,x:int,y:int,w:int,h:int):
	var item:=TextureRect.new()
	item.texture=texture
	item.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	item.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hub.box(parent,item,x,y,w,h)

func setup(menu):
	hub=menu
	info=JSON.parse_string(FileAccess.get_file_as_string("res://brand/release.json"))
	hub.title_bar("关于夜隼","F A L C O N")
	var panel=hub.glass(self,96,125,1088,478,28,Color(.012,.039,.068,.94))
	hub.line(panel,510,44,1,389,Color(.62,.82,1.,.18))
	_picture(panel,SYMBOL,102,68,305,188)
	_picture(panel,WORD,94,287,322,40)
	var version:String="v"+str(ProjectSettings.get_setting("application/config/version"))
	hub.label(panel,35,362,440,37,version+"    /    "+info.channel,18,hub.SKY,hub.mono,HORIZONTAL_ALIGNMENT_CENTER)
	_picture(panel,CREATOR,565,58,83,83)
	hub.label(panel,672,58,307,31,"独立开发",17,hub.MUTED)
	hub.label(panel,670,87,328,52,info.artist,32,hub.INK,hub.bold)
	hub.line(panel,565,163,465,1,Color(.62,.82,1.,.16))
	for i in 2:
		var key:String=["email","phone"][i]
		var desc:String=["邮箱","手机"][i]
		var y:=183+72*i
		hub.label(panel,565,y,63,51,desc,16,hub.MUTED)
		hub.label(panel,636,y,272,51,info[key],21,hub.INK,hub.mono)
		hub.key_button(panel,["copy_mail","copy_phone"][i],925,y,105,51,"复制","",false,17,"复制"+desc,14)
	hub.key_button(panel,"project_link",565,351,212,58,"项目主页","arrow",true,18,"在浏览器中打开 GitHub 仓库",16)
	feedback=hub.label(panel,800,351,230,58,"GitHub   /   Falcon",16,hub.SKY,hub.mono)
	hub.label(self,97,621,1088,40,"离线单机    ·    飞行档案与相册保存在本机    ·    Godot "+Engine.get_version_info().string.split(".stable")[0],16,hub.MUTED,hub.regular,HORIZONTAL_ALIGNMENT_CENTER)

func act(id:String)->bool:
	match id:
		"copy_mail","copy_phone":
			DisplayServer.clipboard_set(info.email if id=="copy_mail" else info.phone)
			L10n.assign(feedback,"邮箱已复制" if id=="copy_mail" else "手机号已复制")
			hub.menu_audio.about(id)
		"project_link":
			var opened:=OS.shell_open(info.homepage)==OK
			if not opened:L10n.assign(feedback,"无法打开浏览器")
			hub.menu_audio.about(id,opened)
		_:return false
	return true
