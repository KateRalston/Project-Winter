extends Control
var speed:=0.0
var hint:=""
func _ready():
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	hide()
func _draw():
	var p:=size-Vector2(128,146)
	var amber:=Color("ff983b")
	var font:=get_theme_default_font()
	var kmh:=absf(speed)*3.6
	draw_circle(p,86,Color(0.03,0.04,0.05,0.82),true,-1,true)
	draw_arc(p,75,2.36,7.07,80,Color(1,1,1,0.25),5,true)
	draw_arc(p,75,2.36,2.36+4.71*kmh/100,80,amber,5,true)
	for i in 21:
		var d:=Vector2.from_angle(2.36+i*4.71/20)
		draw_line(p+d*65,p+d*(55 if i%5==0 else 61),Color.WHITE,1.5,true)
	draw_string(font,p+Vector2(-60,9),"%02d"%roundi(kmh),HORIZONTAL_ALIGNMENT_CENTER,120,39)
	draw_string(font,p+Vector2(-60,32),"KM/H",HORIZONTAL_ALIGNMENT_CENTER,120,13)
	draw_string(font,p+Vector2(-60,62),"R" if speed< -0.05 else ("P" if speed<0.05 else "D"),HORIZONTAL_ALIGNMENT_CENTER,120,20,amber)
	draw_rect(Rect2(size-Vector2(450,48),Vector2(430,31)),Color(0.03,0.04,0.05,0.78))
	draw_string(font,size-Vector2(440,26),hint,HORIZONTAL_ALIGNMENT_CENTER,410,16)
