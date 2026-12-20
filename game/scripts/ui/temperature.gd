extends Control

var weather
var elapsed:=1.0
var celsius:=INF
var in_home := false
var in_building := false

# v0.0 约 60 天。五段严寒之间平滑衔接，下午两点最暖。
static func outdoor_c(total:float,precip:float)->float:
	var days:=total/24.0
	var cold:=0.0
	for day in [10,22,34,46]:
		cold+=10.0*smoothstep(day,day+6,days)
	return -25.0-cold+3.5*cos((fposmod(total,24.0)-14.0)*TAU/24.0)+1.5-3.0*precip

func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	offset_left=-238
	offset_right=-22
	offset_top=-42
	offset_bottom=42
	_process(0.0)

func _process(dt):
	elapsed+=dt
	if elapsed<0.5:return
	elapsed=0.0
	var outside := outdoor_c(Clock.total, weather.precip)
	var inside := 16.0 if in_home else outside + 4.0
	var value := snappedf(inside if in_home or in_building else outside, 0.1)
	if value!=celsius:
		celsius=value
		queue_redraw()

func set_home(value: bool) -> void:
	in_home = value
	elapsed = 1.0
	_process(0.0)
	queue_redraw()

func set_building(value: bool) -> void:
	in_building = value
	elapsed = 1.0
	_process(0.0)
	queue_redraw()

func _draw():
	var font := ThemeDB.fallback_font
	var location := "室内" if in_home or in_building else "室外"
	draw_string(font, Vector2(0, 19), location, HORIZONTAL_ALIGNMENT_RIGHT, size.x, 18, Color.WHITE)
	for row in [["%.1f°C" % celsius, 49.0], ["%.1f°F" % (celsius * 1.8 + 32.0), 77.0]]:
		draw_string(font, Vector2(0, row[1]), row[0], HORIZONTAL_ALIGNMENT_RIGHT, size.x, 23, Color.WHITE)
