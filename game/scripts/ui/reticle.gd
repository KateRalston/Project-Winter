extends Control
var radius:=0.0
func _ready():
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
func _draw():
	var center:=size*0.5
	var scale_ui:=maxf(1,size.y/1080)
	for d in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
		var a:Vector2=center+d*maxf(radius,4*scale_ui)
		var b:Vector2=a+d*7*scale_ui
		draw_line(a,b,Color(0,0,0,0.6),3.5*scale_ui,true)
		draw_line(a,b,Color(1,1,1,0.94),1.7*scale_ui,true)
