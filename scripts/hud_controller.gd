class_name HUDController
extends Control

signal start_game_requested
signal resume_requested
signal restart_requested
signal retry_checkpoint_requested
signal return_to_title_requested
signal quit_requested
signal inspect_closed
signal sensitivity_changed(value: float)
signal volume_changed(value: float)
signal retro_strength_changed(value: float)

var _gameplay_hud: Control
var _rec_label: Label
var _time_label: Label
var _floor_label: Label
var _markers_label: Label
var _lamp_label: Label
var _stamina_bar: ProgressBar
var _prompt_label: Label
var _radio_panel: PanelContainer
var _radio_label: RichTextLabel
var _hint_label: Label

var _title_screen: Control
var _briefing_panel: Control
var _inspect_panel: Control
var _inspect_title: Label
var _inspect_body: Label
var _pause_menu: Control
var _caught_screen: Control
var _ending_screen: Control
var _ending_stats_label: Label

var _radio_timer: float = 0.0
var _rec_blink: float = 0.0
var _hint_timer: float = 0.0
var _retro_mode_idx: int = 0
var _retro_btn: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_gameplay_hud()
	_build_title_screen()
	_build_briefing_panel()
	_build_inspect_panel()
	_build_pause_menu()
	_build_caught_screen()
	_build_ending_screen()
	show_title()


func _process(delta: float) -> void:
	_rec_blink += delta
	if _rec_label:
		_rec_label.text = "● REC" if fmod(_rec_blink, 1.0) < 0.55 else "  REC"

	if _radio_timer > 0.0:
		_radio_timer -= delta
		if _radio_timer <= 0.0 and _radio_panel:
			_radio_panel.visible = false

	if _hint_timer > 0.0:
		_hint_timer -= delta
		if _hint_timer <= 0.0 and _hint_label:
			_hint_label.visible = false


# ---------------------------------------------------------------------------
# Public Screen Switching & Updates
# ---------------------------------------------------------------------------
func _hide_all_overlays() -> void:
	_gameplay_hud.visible = false
	_title_screen.visible = false
	_briefing_panel.visible = false
	_inspect_panel.visible = false
	_pause_menu.visible = false
	_caught_screen.visible = false
	_ending_screen.visible = false


func show_title() -> void:
	_hide_all_overlays()
	_title_screen.visible = true


func show_briefing() -> void:
	_hide_all_overlays()
	_briefing_panel.visible = true


func show_gameplay() -> void:
	_hide_all_overlays()
	_gameplay_hud.visible = true
	_hint_label.visible = true
	_hint_timer = 11.0


func show_pause() -> void:
	_pause_menu.visible = true


func hide_pause() -> void:
	_pause_menu.visible = false


func show_inspect(title_text: String, body_text: String) -> void:
	_inspect_title.text = title_text
	_inspect_body.text = body_text
	_inspect_panel.visible = true


func hide_inspect() -> void:
	_inspect_panel.visible = false


func show_caught() -> void:
	_hide_all_overlays()
	_caught_screen.visible = true


func show_ending(elapsed_sec: float, deepest_floor: int, anomalies_logged: int, markers_placed: int) -> void:
	_hide_all_overlays()
	var mins := int(elapsed_sec) / 60
	var secs := int(elapsed_sec) % 60
	_ending_stats_label.text = (
		"EXPLORATION DURATION : %02d:%02d\n" % [mins, secs]
		+ "FLIGHTS DESCENDED    : %d / %d\n" % [deepest_floor, StairwellBuilder.TOTAL_FLIGHTS]
		+ "ANOMALIES LOGGED     : %d\n" % anomalies_logged
		+ "LED MARKERS DEPLOYED : %d" % markers_placed
	)
	_ending_screen.visible = true


func update_telemetry(elapsed_sec: float, floor_num: int, depth_m: float, markers_left: int, lamp_on: bool, stamina: float) -> void:
	var hrs := int(elapsed_sec) / 3600
	var mins := (int(elapsed_sec) % 3600) / 60
	var secs := int(elapsed_sec) % 60
	_time_label.text = "UNIT: D-9914 // CAM-04   %02d:%02d:%02d" % [hrs, mins, secs]

	# Anomalous HUD glitches on deep floors
	if floor_num == 15:
		_floor_label.text = "FLOOR: 14?   DEPTH: 43.0m [ERR]"
	elif floor_num >= 19 and floor_num < 26:
		_floor_label.text = "FLOOR: 087   DEPTH: ???.?m"
	elif floor_num >= 26:
		_floor_label.text = "FLOOR: ---   SIGNAL CRITICAL"
	else:
		_floor_label.text = "FLOOR: %02d    DEPTH: %.1fm" % [floor_num, maxf(depth_m, 0.0)]

	_markers_label.text = "LED MARKERS [Q]: %02d" % markers_left
	_lamp_label.text = "75W LAMP [F]: %s" % ("ON" if lamp_on else "OFF")

	_stamina_bar.value = stamina
	_stamina_bar.visible = stamina < 98.5


func set_prompt(text: String) -> void:
	_prompt_label.text = text
	_prompt_label.visible = not text.is_empty()


func show_radio_message(speaker: String, text: String, duration: float) -> void:
	_radio_label.text = "[color=#d84a42][b][%s][/b][/color]  %s" % [speaker, text]
	_radio_panel.visible = true
	_radio_timer = duration


# ---------------------------------------------------------------------------
# UI Builders
# ---------------------------------------------------------------------------
func _make_panel_style(bg: Color, border: Color = Color(0.28, 0.30, 0.28, 0.7)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_content_margin_all(18)
	return sb


func _make_button(label_text: String, cb: Callable, min_w: float = 280.0) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(min_w, 42)
	btn.add_theme_font_size_override("font_size", 16)
	btn.add_theme_color_override("font_color", Color(0.86, 0.88, 0.84))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.90))
	var normal := _make_panel_style(Color(0.08, 0.09, 0.08, 0.88), Color(0.35, 0.38, 0.35, 0.8))
	normal.set_content_margin_all(8)
	var hover := _make_panel_style(Color(0.18, 0.10, 0.10, 0.95), Color(0.82, 0.24, 0.20, 0.95))
	hover.set_content_margin_all(8)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.pressed.connect(cb)
	return btn


func _build_gameplay_hud() -> void:
	_gameplay_hud = Control.new()
	_gameplay_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gameplay_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gameplay_hud)

	# Camcorder corner brackets (subtle found-footage framing)
	var corners := [
		["┌", Vector2(18, 14), Control.PRESET_TOP_LEFT],
		["┐", Vector2(-42, 14), Control.PRESET_TOP_RIGHT],
		["└", Vector2(18, -46), Control.PRESET_BOTTOM_LEFT],
		["┘", Vector2(-42, -46), Control.PRESET_BOTTOM_RIGHT],
	]
	for c in corners:
		var lbl := Label.new()
		lbl.text = c[0]
		lbl.add_theme_font_size_override("font_size", 24)
		lbl.add_theme_color_override("font_color", Color(0.75, 0.82, 0.76, 0.35))
		lbl.set_anchors_preset(c[2])
		lbl.offset_left = c[1].x
		lbl.offset_top = c[1].y
		_gameplay_hud.add_child(lbl)

	# Top-left REC + timestamp
	var tl := VBoxContainer.new()
	tl.position = Vector2(40, 26)
	_gameplay_hud.add_child(tl)

	_rec_label = Label.new()
	_rec_label.text = "● REC"
	_rec_label.add_theme_font_size_override("font_size", 18)
	_rec_label.add_theme_color_override("font_color", Color(0.95, 0.22, 0.18, 0.92))
	tl.add_child(_rec_label)

	_time_label = Label.new()
	_time_label.text = "UNIT: D-9914 // CAM-04   00:00:00"
	_time_label.add_theme_font_size_override("font_size", 13)
	_time_label.add_theme_color_override("font_color", Color(0.82, 0.86, 0.80, 0.78))
	tl.add_child(_time_label)

	# Top-right Floor / Depth / Equipment telemetry
	var tr := VBoxContainer.new()
	tr.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr.offset_left = -330
	tr.offset_right = -40
	tr.offset_top = 26
	tr.alignment = BoxContainer.ALIGNMENT_END
	_gameplay_hud.add_child(tr)

	_floor_label = Label.new()
	_floor_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_floor_label.add_theme_font_size_override("font_size", 15)
	_floor_label.add_theme_color_override("font_color", Color(0.86, 0.89, 0.84, 0.85))
	tr.add_child(_floor_label)

	_markers_label = Label.new()
	_markers_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_markers_label.add_theme_font_size_override("font_size", 13)
	_markers_label.add_theme_color_override("font_color", Color(0.45, 0.88, 0.56, 0.82))
	tr.add_child(_markers_label)

	_lamp_label = Label.new()
	_lamp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lamp_label.add_theme_font_size_override("font_size", 13)
	_lamp_label.add_theme_color_override("font_color", Color(0.82, 0.84, 0.78, 0.72))
	tr.add_child(_lamp_label)

	# Minimal center reticle dot
	var dot := ColorRect.new()
	dot.color = Color(0.9, 0.92, 0.88, 0.55)
	dot.custom_minimum_size = Vector2(4, 4)
	dot.size = Vector2(4, 4)
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.offset_left = -2
	dot.offset_top = -2
	dot.offset_right = 2
	dot.offset_bottom = 2
	_gameplay_hud.add_child(dot)

	# Interaction prompt below reticle
	_prompt_label = Label.new()
	_prompt_label.set_anchors_preset(Control.PRESET_CENTER)
	_prompt_label.offset_left = -220
	_prompt_label.offset_right = 220
	_prompt_label.offset_top = 24
	_prompt_label.offset_bottom = 52
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_font_size_override("font_size", 15)
	_prompt_label.add_theme_color_override("font_color", Color(0.96, 0.95, 0.88, 0.95))
	_prompt_label.visible = false
	_gameplay_hud.add_child(_prompt_label)

	# Bottom-left subtle stamina bar
	_stamina_bar = ProgressBar.new()
	_stamina_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_stamina_bar.offset_left = 42
	_stamina_bar.offset_right = 220
	_stamina_bar.offset_top = -54
	_stamina_bar.offset_bottom = -42
	_stamina_bar.min_value = 0.0
	_stamina_bar.max_value = 100.0
	_stamina_bar.value = 100.0
	_stamina_bar.show_percentage = false
	_stamina_bar.visible = false
	_gameplay_hud.add_child(_stamina_bar)

	# Bottom-center Radio / Subtitle box
	_radio_panel = PanelContainer.new()
	_radio_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_radio_panel.offset_left = 220
	_radio_panel.offset_right = -220
	_radio_panel.offset_top = -126
	_radio_panel.offset_bottom = -52
	var rstyle := _make_panel_style(Color(0.03, 0.035, 0.035, 0.84), Color(0.55, 0.22, 0.20, 0.65))
	rstyle.set_content_margin_all(12)
	_radio_panel.add_theme_stylebox_override("panel", rstyle)
	_radio_panel.visible = false
	_gameplay_hud.add_child(_radio_panel)

	_radio_label = RichTextLabel.new()
	_radio_label.bbcode_enabled = true
	_radio_label.fit_content = true
	_radio_label.scroll_active = false
	_radio_label.add_theme_font_size_override("normal_font_size", 15)
	_radio_label.add_theme_color_override("default_color", Color(0.90, 0.92, 0.88))
	_radio_panel.add_child(_radio_label)

	# Brief control reminder at start of run
	_hint_label = Label.new()
	_hint_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint_label.offset_top = -36
	_hint_label.offset_bottom = -14
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.text = "[WASD] Move   [SHIFT] Sprint   [F] Floodlight   [Q] Place LED Marker   [E] Inspect   [RMB] Zoom   [ESC] Pause"
	_hint_label.add_theme_font_size_override("font_size", 12)
	_hint_label.add_theme_color_override("font_color", Color(0.75, 0.78, 0.74, 0.70))
	_gameplay_hud.add_child(_hint_label)

	# Ensure no gameplay HUD widget (especially the center reticle dot) ever swallows mouse input
	_set_mouse_filter_recursive(_gameplay_hud, Control.MOUSE_FILTER_IGNORE)


func _set_mouse_filter_recursive(node: Node, filter: Control.MouseFilter) -> void:
	if node is Control:
		(node as Control).mouse_filter = filter
	for child in node.get_children():
		_set_mouse_filter_recursive(child, filter)


func _build_title_screen() -> void:
	_title_screen = Control.new()
	_title_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_title_screen)

	# Subtle dark gradient backdrop so the flickering 3D stairwell remains visible behind the title
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.0, 0.0, 0.0, 0.56)
	_title_screen.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_screen.add_child(center)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)

	var header := Label.new()
	header.text = "SCP FOUNDATION  //  ARCHIVED EXPLORATION FEED"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_font_size_override("font_size", 13)
	header.add_theme_color_override("font_color", Color(0.82, 0.25, 0.22, 0.92))
	box.add_child(header)

	var title := Label.new()
	title.text = "SCP-087"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 68)
	title.add_theme_color_override("font_color", Color(0.93, 0.94, 0.90))
	box.add_child(title)

	var sub := Label.new()
	sub.text = "THE STAIRWELL  —  DOCUMENT 087-IV"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 18)
	sub.add_theme_color_override("font_color", Color(0.68, 0.72, 0.68))
	box.add_child(sub)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 18)
	box.add_child(spacer)

	var btn_box := VBoxContainer.new()
	btn_box.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_box.add_theme_constant_override("separation", 10)
	box.add_child(btn_box)

	btn_box.add_child(_make_button("[ BEGIN EXPLORATION IV ]", func(): show_briefing()))
	btn_box.add_child(_make_button("[ QUIT ]", func(): quit_requested.emit()))

	var footer := Label.new()
	footer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_top = -36
	footer.offset_bottom = -12
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.text = "Headphones strongly recommended. Contains loud jumpscares and flashing lights.  |  Based on SCP-087 by Zaeyde (CC BY-SA 3.0)"
	footer.add_theme_font_size_override("font_size", 11)
	footer.add_theme_color_override("font_color", Color(0.60, 0.64, 0.60, 0.72))
	_title_screen.add_child(footer)


func _build_briefing_panel() -> void:
	_briefing_panel = Control.new()
	_briefing_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_briefing_panel)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.0, 0.0, 0.0, 0.84)
	_briefing_panel.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_briefing_panel.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(640, 0)
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.04, 0.045, 0.045, 0.96), Color(0.75, 0.22, 0.20, 0.85)))
	center.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)

	var h := Label.new()
	h.text = "MISSION BRIEFING  //  EXPLORATION IV (SUBJECT D-9914)"
	h.add_theme_font_size_override("font_size", 18)
	h.add_theme_color_override("font_color", Color(0.92, 0.28, 0.24))
	v.add_child(h)

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 14)
	body.add_theme_color_override("font_color", Color(0.84, 0.87, 0.83))
	body.text = (
		"ITEM #: SCP-087  |  OBJECT CLASS: EUCLID\n\n"
		+ "SCP-087 is an unlit concrete platform staircase located on campus. Light sources above 75 watts are mysteriously absorbed beyond roughly 1.5 flights.\n\n"
		+ "Three previous Class-D subjects reported hearing a distressed child crying approximately 200 meters below, and encountered an anomalous floating face designated SCP-087-1. Subject D-9884 (Exploration III) was lost during descent.\n\n"
		+ "YOUR ORDERS:\n"
		+ "  • Descend SCP-087 and document any remnants of Explorations II & III.\n"
		+ "  • Maintain radio contact with Control. The entrance door will remain electro-locked.\n\n"
		+ "CONTROLS:\n"
		+ "  WASD — Walk   |   SHIFT — Sprint   |   MOUSE — Look   |   RMB — Camcorder Zoom\n"
		+ "  F — Toggle 75W Floodlight   |   Q — Stick LED Marker   |   E — Inspect   |   ESC — Pause"
	)
	v.add_child(body)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)

	row.add_child(_make_button("[ ENTER SCP-087 ]", func(): start_game_requested.emit(), 240.0))
	row.add_child(_make_button("[ BACK ]", func(): show_title(), 150.0))


func _build_inspect_panel() -> void:
	_inspect_panel = Control.new()
	_inspect_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_inspect_panel)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.0, 0.0, 0.0, 0.68)
	_inspect_panel.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_inspect_panel.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(540, 0)
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.04, 0.045, 0.045, 0.96), Color(0.65, 0.65, 0.56, 0.85)))
	center.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)

	_inspect_title = Label.new()
	_inspect_title.add_theme_font_size_override("font_size", 18)
	_inspect_title.add_theme_color_override("font_color", Color(0.94, 0.88, 0.68))
	v.add_child(_inspect_title)

	_inspect_body = Label.new()
	_inspect_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspect_body.add_theme_font_size_override("font_size", 15)
	_inspect_body.add_theme_color_override("font_color", Color(0.86, 0.88, 0.84))
	v.add_child(_inspect_body)

	var cbox := CenterContainer.new()
	v.add_child(cbox)
	cbox.add_child(_make_button("[ CLOSE (E / ESC) ]", func(): inspect_closed.emit(), 220.0))


func _build_pause_menu() -> void:
	_pause_menu = Control.new()
	_pause_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_pause_menu)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.0, 0.0, 0.0, 0.76)
	_pause_menu.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_menu.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(400, 0)
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.04, 0.045, 0.045, 0.96)))
	center.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)

	var h := Label.new()
	h.text = "FEED PAUSED"
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_theme_font_size_override("font_size", 24)
	v.add_child(h)

	# Mouse sensitivity slider
	var sens_lbl := Label.new()
	sens_lbl.text = "Mouse Sensitivity"
	sens_lbl.add_theme_font_size_override("font_size", 13)
	v.add_child(sens_lbl)
	var sens_slider := HSlider.new()
	sens_slider.min_value = 0.0008
	sens_slider.max_value = 0.0055
	sens_slider.step = 0.0002
	sens_slider.value = 0.0022
	sens_slider.value_changed.connect(func(val): sensitivity_changed.emit(val))
	v.add_child(sens_slider)

	# Master volume slider
	var vol_lbl := Label.new()
	vol_lbl.text = "Master Volume"
	vol_lbl.add_theme_font_size_override("font_size", 13)
	v.add_child(vol_lbl)
	var vol_slider := HSlider.new()
	vol_slider.min_value = 0.0
	vol_slider.max_value = 1.0
	vol_slider.step = 0.05
	vol_slider.value = 0.9
	vol_slider.value_changed.connect(func(val): volume_changed.emit(val))
	v.add_child(vol_slider)

	# Retro filter cycle button
	_retro_btn = _make_button("Retro PS1/VHS Filter: HIGH", _cycle_retro_filter, 320.0)
	v.add_child(_retro_btn)

	v.add_child(_make_button("[ RESUME ]", func(): resume_requested.emit(), 320.0))
	v.add_child(_make_button("[ RESTART EXPLORATION ]", func(): restart_requested.emit(), 320.0))
	v.add_child(_make_button("[ RETURN TO TITLE ]", func(): return_to_title_requested.emit(), 320.0))


func _cycle_retro_filter() -> void:
	_retro_mode_idx = (_retro_mode_idx + 1) % 3
	match _retro_mode_idx:
		0:
			_retro_btn.text = "Retro PS1/VHS Filter: HIGH"
			retro_strength_changed.emit(1.0)
		1:
			_retro_btn.text = "Retro PS1/VHS Filter: SUBTLE"
			retro_strength_changed.emit(0.45)
		2:
			_retro_btn.text = "Retro PS1/VHS Filter: OFF"
			retro_strength_changed.emit(0.0)


func _build_caught_screen() -> void:
	_caught_screen = Control.new()
	_caught_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_caught_screen)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.0, 0.0, 0.90)
	_caught_screen.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_caught_screen.add_child(center)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 16)
	center.add_child(v)

	var t := Label.new()
	t.text = "SIGNAL INTERRUPTED"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 42)
	t.add_theme_color_override("font_color", Color(0.95, 0.18, 0.16))
	v.add_child(t)

	var sub := Label.new()
	sub.text = "SCP-087-1 OVERTOOK SUBJECT D-9914 DURING PURSUIT.\nSPRINT [SHIFT] AND DO NOT STOP UNTIL FLOOR 26."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 15)
	sub.add_theme_color_override("font_color", Color(0.84, 0.84, 0.82))
	v.add_child(sub)

	v.add_child(_make_button("[ RETRY FROM FLOOR 22 CHECKPOINT ]", func(): retry_checkpoint_requested.emit(), 340.0))
	v.add_child(_make_button("[ RETURN TO TITLE ]", func(): return_to_title_requested.emit(), 340.0))


func _build_ending_screen() -> void:
	_ending_screen = Control.new()
	_ending_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_ending_screen)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.01, 0.01, 0.012, 0.97)
	_ending_screen.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ending_screen.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(680, 0)
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.03, 0.035, 0.035, 0.98), Color(0.75, 0.22, 0.20, 0.88)))
	center.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)

	var hdr := Label.new()
	hdr.text = "DOCUMENT 087-IV  //  [DATA EXPUNGED]"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 24)
	hdr.add_theme_color_override("font_color", Color(0.92, 0.24, 0.20))
	v.add_child(hdr)

	var lore := Label.new()
	lore.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lore.add_theme_font_size_override("font_size", 14)
	lore.add_theme_color_override("font_color", Color(0.84, 0.87, 0.83))
	lore.text = (
		"VIDEO & AUDIO FEED FROM SUBJECT D-9914 TERMINATED AT LANDING 26.\n"
		+ "NO RECOVERY ATTEMPT AUTHORIZED.\n\n"
		+ "ADDENDUM 087-01:\n"
		+ "Over a period of two weeks following Exploration IV, several members of campus staff and students reported hearing knocking at a variable rate of 1–2 seconds per knock coming from inside SCP-087. The doorway leading to SCP-087 has been fitted with 6 centimeters of industrial foam padding. All reports of knocking have ceased.\n\n"
		+ "FURTHER EXPLORATIONS ARE INDEFINITELY SUSPENDED."
	)
	v.add_child(lore)

	_ending_stats_label = Label.new()
	_ending_stats_label.add_theme_font_size_override("font_size", 14)
	_ending_stats_label.add_theme_color_override("font_color", Color(0.62, 0.84, 0.68))
	v.add_child(_ending_stats_label)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)

	row.add_child(_make_button("[ PLAY AGAIN ]", func(): restart_requested.emit(), 220.0))
	row.add_child(_make_button("[ MAIN MENU ]", func(): return_to_title_requested.emit(), 220.0))
