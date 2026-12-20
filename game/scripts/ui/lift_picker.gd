extends CanvasLayer

var lift
var weapon
var buttons := []
var prior_mouse := Input.MOUSE_MODE_VISIBLE

func setup(source,gun):
	lift=source
	weapon=gun
	process_mode=Node.PROCESS_MODE_ALWAYS
	layer=50
	var backdrop := ColorRect.new()
	backdrop.color=Color("0e0d0bba")
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := CenterContainer.new()
	backdrop.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color=Color("201f1d")
	style.border_color=Color("f7a14e")
	style.border_width_top=3
	style.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel",style)
	frame.add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation",12)
	panel.add_child(layout)
	var title := Label.new()
	title.text="NORTH  /  %02d      选择楼层"%source.number
	title.add_theme_font_size_override("font_size",22)
	title.modulate=Color("ffad5e")
	layout.add_child(title)
	var grid := GridContainer.new()
	grid.columns=5
	grid.add_theme_constant_override("h_separation",7)
	grid.add_theme_constant_override("v_separation",7)
	layout.add_child(grid)
	var rows:=ceili(source.names.size()/5.0)
	for row in rows:
		for col in 5:
			var i := (rows-1-row)*5+col
			if i>=source.names.size():
				grid.add_child(Control.new())
				continue
			var btn := Button.new()
			btn.text="%02d   %s"%[i+1,source.names[i]]
			btn.custom_minimum_size=Vector2(140,39)
			btn.pressed.connect(_select.bind(i))
			btn.set_meta("floor",i)
			buttons.append(btn)
			grid.add_child(btn)
	var cancel := Button.new()
	cancel.text="Esc     取消"
	cancel.pressed.connect(_select.bind(-1))
	layout.add_child(cancel)
	hide()

func choose():
	if get_tree().paused: return
	prior_mouse=Input.mouse_mode
	weapon.held=false
	weapon.tap=false
	for btn in buttons:
		btn.disabled=btn.get_meta("floor")==lift.current
		btn.modulate=Color("ffb061") if btn.disabled else Color.WHITE
	get_tree().paused=true
	preload("res://autoload/input_setup.gd").mouse(Input.MOUSE_MODE_VISIBLE)
	show()

func _input(event):
	if visible and event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_select(-1)

func _select(i: int):
	hide()
	preload("res://autoload/input_setup.gd").mouse(prior_mouse)
	get_tree().paused=false
	if i>=0: lift.request(i)

