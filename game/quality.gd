extends Node
# Preserve the 1280 x 720 canvas and input coordinates. With canvas_items stretch
# the 3D back buffer follows the native window size independently of the HUD.
const BASE_SIZE=Vector2i(1280,720)
const FULL_HD=Vector2i(1920,1080)

func _ready():
	if DisplayServer.get_name()=="headless":return
	var window=get_tree().root
	var low=Profile.low_fx()
	apply_preset()
	var review=Profile.isolated
	if not review and not Profile.touch_ui and not Engine.is_embedded_in_editor():
		fit_window(window,BASE_SIZE if low else FULL_HD)
		if Profile.fullscreen:window.mode=Window.MODE_FULLSCREEN
	if review:
		await RenderingServer.frame_post_draw
		print("RENDER pixels=",window.size," canvas=",window.content_scale_size,
			" scale_3d=",window.scaling_3d_scale," msaa=",window.msaa_3d," low_fx=",Profile.low_fx())

func frame_limit()->int:
	return [30,60,120][clampi(Profile.fps_cap,0,2)]

func apply_preset():
	if DisplayServer.get_name()=="headless":return
	var window=get_tree().root
	var scale_3d:float=[.70,.85,1.][Profile.resolution]
	# Scale only the scene, leaving the canvas, instruments and input in
	# native window coordinates. FSR1 avoids temporal ghosting on the flight HUD.
	window.scaling_3d_mode=Viewport.SCALING_3D_MODE_FSR if scale_3d<1. and not Profile.touch_ui else Viewport.SCALING_3D_MODE_BILINEAR
	window.scaling_3d_scale=scale_3d
	if not Profile.isolated and not Engine.is_embedded_in_editor():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if Profile.vsync else DisplayServer.VSYNC_DISABLED)
	# Tile memory and shadow atlas bandwidth dominate large mobile screens.
	# Preserve native canvas resolution for the HUD, even in the 30 Hz tier.
	var mobile:bool=Profile.touch_ui
	var gl:=RenderingServer.get_current_rendering_method()=="gl_compatibility"
	if Profile.low_fx():
		window.msaa_3d=Viewport.MSAA_DISABLED
		if not gl:window.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
		window.anisotropic_filtering_level=Viewport.ANISOTROPY_4X
		window.use_debanding=false
		window.mesh_lod_threshold=1.
		RenderingServer.directional_shadow_atlas_set_size(1024 if mobile else 2048,true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	else:
		var fine:=Profile.graphics==2
		window.msaa_3d=Viewport.MSAA_4X if fine else Viewport.MSAA_2X
		if mobile:window.msaa_3d=Viewport.MSAA_2X if fine else Viewport.MSAA_DISABLED
		if not gl:window.screen_space_aa=Viewport.SCREEN_SPACE_AA_DISABLED if fine else Viewport.SCREEN_SPACE_AA_FXAA
		window.anisotropic_filtering_level=Viewport.ANISOTROPY_16X if fine and not mobile else Viewport.ANISOTROPY_8X
		window.use_debanding=not (mobile or gl)
		window.mesh_lod_threshold=(.8 if fine else .95) if mobile else (.48 if fine else .7)
		RenderingServer.directional_shadow_atlas_set_size(2048 if mobile else 4096,true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH if fine and not mobile else RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)

func fit_window(window:Window,target:Vector2i):
	# Never replace a requested capture size, maximized window or fullscreen mode.
	if window.mode!=Window.MODE_WINDOWED or window.size!=BASE_SIZE:return
	var desktop=DisplayServer.screen_get_usable_rect(window.current_screen)
	if not desktop.has_area():return
	var border=window.get_size_with_decorations()-window.size
	var inset=window.position-window.get_position_with_decorations()
	var room=target.min(desktop.size-border-Vector2i(32,32))
	var units=mini(room.x/16,room.y/9)
	if units<=0:return
	window.size=Vector2i(16,9)*units
	window.position=desktop.position+(desktop.size-window.size-border)/2+inset
