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
signal fullscreen_changed(enabled: bool)
signal retro_mode_changed(mode_idx: int)
signal keybind_rebound(action: StringName, event: InputEvent)
signal keybinds_restore_requested

var _settings: SettingsManager = null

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
var _briefing_body: Label
var _inspect_panel: Control
var _inspect_title: Label
var _inspect_body: Label
var _pause_menu: Control
var _settings_panel: Control
var _caught_screen: Control
var _ending_screen: Control
var _ending_stats_label: Label

# Settings UI widgets
var _tab_general_btn: Button
var _tab_controls_btn: Button
var _general_tab_content: Control
var _controls_tab_content: Control
var _vol_slider: HSlider
var _vol_value_lbl: Label
var _windowed_btn: Button
var _fullscreen_btn: Button
var _sens_slider: HSlider
var _sens_value_lbl: Label
var _retro_btn: Button
var _keybind_buttons: Dictionary = {}
var _keybind_status_lbl: Label

var _settings_return_target: String = "title"
var _listening_action: StringName = &""

var _radio_timer: float = 0.0
var _radio_paused: bool = false
var _rec_blink: float = 0.0
var _hint_timer: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_gameplay_hud()
	_build_title_screen()
	_build_briefing_panel()
	_build_inspect_panel()
	_build_pause_menu()
	_build_settings_panel()
	_build_caught_screen()
	_build_ending_screen()
	show_title()


func bind_settings(settings_mgr: SettingsManager) -> void:
	_settings = settings_mgr
	sync_settings_ui()
	refresh_keybind_labels()


func is_settings_open() -> bool:
	return _settings_panel != null and _settings_panel.visible


func is_listening_for_keybind() -> bool:
	return _listening_action != &""


func _input(event: InputEvent) -> void:
	if _listening_action == &"":
		return

	if event is InputEventKey:
		var kev := event as InputEventKey
		if not kev.pressed or kev.echo:
			return
		get_viewport().set_input_as_handled()
		var code: Key = kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode
		# ESC cancels rebinding unless the user is explicitly rebinding pause_game
		if code == KEY_ESCAPE and _listening_action != &"pause_game":
			_cancel_listening("Rebind cancelled.")
			return
		var action_to_bind := _listening_action
		_listening_action = &""
		keybind_rebound.emit(action_to_bind, kev)
		refresh_keybind_labels()
		_keybind_status_lbl.text = "Bound '%s' to [%s]." % [_get_action_title(action_to_bind), SettingsManager.format_input_event(kev)]
		return

	if event is InputEventMouseButton:
		var mev := event as InputEventMouseButton
		if not mev.pressed:
			return
		get_viewport().set_input_as_handled()
		var action_to_bind := _listening_action
		_listening_action = &""
		keybind_rebound.emit(action_to_bind, mev)
		refresh_keybind_labels()
		_keybind_status_lbl.text = "Bound '%s' to [%s]." % [_get_action_title(action_to_bind), SettingsManager.format_input_event(mev)]


func _process(delta: float) -> void:
	_rec_blink += delta
	if _rec_label:
		_rec_label.text = "● REC" if fmod(_rec_blink, 1.0) < 0.55 else "  REC"

	if _radio_timer > 0.0 and not _radio_paused:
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
	_listening_action = &""
	_gameplay_hud.visible = false
	_title_screen.visible = false
	_briefing_panel.visible = false
	_inspect_panel.visible = false
	_pause_menu.visible = false
	_settings_panel.visible = false
	_caught_screen.visible = false
	_ending_screen.visible = false


func show_title() -> void:
	_hide_all_overlays()
	_title_screen.visible = true


func show_briefing() -> void:
	_hide_all_overlays()
	refresh_keybind_labels()
	_briefing_panel.visible = true


func show_gameplay() -> void:
	_hide_all_overlays()
	refresh_keybind_labels()
	_gameplay_hud.visible = true
	_hint_label.visible = true
	_hint_timer = 11.0


func show_pause() -> void:
	_settings_panel.visible = false
	_listening_action = &""
	_pause_menu.visible = true


func hide_pause() -> void:
	_pause_menu.visible = false
	_settings_panel.visible = false
	_listening_action = &""


func open_settings(return_target: String, start_tab: int = 0) -> void:
	_settings_return_target = return_target
	_listening_action = &""
	_title_screen.visible = false
	_pause_menu.visible = false
	sync_settings_ui()
	_switch_settings_tab(start_tab)
	_settings_panel.visible = true


func close_settings() -> void:
	_listening_action = &""
	_settings_panel.visible = false
	if _settings_return_target == "pause":
		_pause_menu.visible = true
	else:
		_title_screen.visible = true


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
	if floor_num == StairwellBuilder.FLOOR_REPEAT_ANOMALY:
		var fake_fl := StairwellBuilder.FLOOR_REPEAT_ANOMALY - 1
		var fake_depth := float(fake_fl) * StairwellBuilder.FLIGHT_DROP
		_floor_label.text = "FLOOR: %02d?   DEPTH: %.1fm [ERR]" % [fake_fl, fake_depth]
	elif floor_num >= StairwellBuilder.FLOOR_VOICE_ABOVE and floor_num < StairwellBuilder.TOTAL_FLIGHTS:
		_floor_label.text = "FLOOR: 087   DEPTH: ???.?m"
	elif floor_num >= StairwellBuilder.TOTAL_FLIGHTS:
		_floor_label.text = "FLOOR: ---   SIGNAL CRITICAL"
	else:
		_floor_label.text = "FLOOR: %02d    DEPTH: %.1fm" % [floor_num, maxf(depth_m, 0.0)]

	var marker_key := _get_key(&"place_marker", "Q")
	var lamp_key := _get_key(&"toggle_flashlight", "F")
	_markers_label.text = "LED MARKERS [%s]: %02d" % [marker_key, markers_left]
	_lamp_label.text = "75W LAMP [%s]: %s" % [lamp_key, "ON" if lamp_on else "OFF"]

	_stamina_bar.value = stamina
	_stamina_bar.visible = stamina < 98.5


func set_prompt(text: String) -> void:
	var interact_key := _get_key(&"interact", "E")
	var formatted := text.replace("[E]", "[%s]" % interact_key)
	_prompt_label.text = formatted
	_prompt_label.visible = not formatted.is_empty()


func show_radio_message(speaker: String, text: String, duration: float) -> void:
	_radio_label.text = "[color=#d84a42][b][%s][/b][/color]  %s" % [speaker, text]
	_radio_panel.visible = true
	_radio_timer = duration


func clear_radio_message() -> void:
	_radio_timer = 0.0
	if _radio_panel:
		_radio_panel.visible = false


func set_radio_paused(paused: bool) -> void:
	_radio_paused = paused


func sync_settings_ui() -> void:
	if _settings == null:
		return
	_vol_slider.set_value_no_signal(_settings.master_volume)
	_vol_value_lbl.text = "%d%%" % int(roundf(_settings.master_volume * 100.0))

	_sens_slider.set_value_no_signal(_settings.mouse_sensitivity)
	var sens_pct := int(roundf((_settings.mouse_sensitivity - 0.0008) / (0.0055 - 0.0008) * 100.0))
	_sens_value_lbl.text = "%d%%" % clampi(sens_pct, 0, 100)

	_update_display_mode_buttons(_settings.fullscreen)
	_update_retro_button_label(_settings.retro_mode_idx)
	refresh_keybind_labels()


func refresh_keybind_labels() -> void:
	for action: StringName in SettingsManager.BINDABLE_ACTIONS:
		if _keybind_buttons.has(action):
			var btn: Button = _keybind_buttons[action]
			if _listening_action == action:
				btn.text = "[ PRESS KEY / MOUSE... ]"
			else:
				btn.text = "[ %s ]" % _get_key(action, "?")

	var k_fwd := _get_key(&"move_forward", "W")
	var k_left := _get_key(&"move_left", "A")
	var k_back := _get_key(&"move_backward", "S")
	var k_right := _get_key(&"move_right", "D")
	var k_sprint := _get_key(&"sprint", "SHIFT")
	var k_lamp := _get_key(&"toggle_flashlight", "F")
	var k_marker := _get_key(&"place_marker", "Q")
	var k_interact := _get_key(&"interact", "E")
	var k_zoom := _get_key(&"zoom_camera", "RMB")
	var k_pause := _get_key(&"pause_game", "ESC")

	if _hint_label:
		_hint_label.text = "[%s/%s/%s/%s] Move   [%s] Sprint   [%s] Floodlight   [%s] Marker   [%s] Inspect   [%s] Zoom   [%s] Pause" % [
			k_fwd, k_left, k_back, k_right, k_sprint, k_lamp, k_marker, k_interact, k_zoom, k_pause
		]

	if _briefing_body:
		_briefing_body.text = (
			"ITEM #: SCP-087  |  OBJECT CLASS: EUCLID\n\n"
			+ "SCP-087 is an unlit concrete platform staircase located on campus. Light sources above 75 watts are mysteriously absorbed beyond roughly 1.5 flights.\n\n"
			+ "Three previous Class-D subjects reported hearing a distressed child crying approximately 200 meters below, and encountered an anomalous floating face designated SCP-087-1. Subject D-9884 (Exploration III) was lost during descent.\n\n"
			+ "YOUR ORDERS:\n"
			+ "  • Descend SCP-087 and document any remnants of Explorations II & III.\n"
			+ "  • Maintain radio contact with Control. The entrance door will remain electro-locked.\n\n"
			+ "CONTROLS:\n"
			+ "  %s/%s/%s/%s — Walk   |   %s — Sprint   |   MOUSE — Look   |   %s — Camcorder Zoom\n" % [k_fwd, k_left, k_back, k_right, k_sprint, k_zoom]
			+ "  %s — 75W Floodlight   |   %s — Stick LED Marker   |   %s — Inspect   |   %s — Pause" % [k_lamp, k_marker, k_interact, k_pause]
		)


func _get_key(action: StringName, fallback: String) -> String:
	if _settings != null:
		return _settings.get_action_binding_text(action)
	return fallback


func _get_action_title(action: StringName) -> String:
	if _settings != null:
		return _settings.get_action_label(action)
	return String(action)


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


func _make_button(label_text: String, cb: Callable, min_w: float = 280.0, min_h: float = 42.0) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(min_w, min_h)
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", Color(0.86, 0.88, 0.84))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.90))
	_apply_button_highlight(btn, false)
	btn.pressed.connect(cb)
	return btn


func _apply_button_highlight(btn: Button, active: bool) -> void:
	var normal: StyleBoxFlat
	if active:
		normal = _make_panel_style(Color(0.22, 0.10, 0.10, 0.95), Color(0.88, 0.28, 0.22, 0.95))
	else:
		normal = _make_panel_style(Color(0.08, 0.09, 0.08, 0.88), Color(0.35, 0.38, 0.35, 0.8))
	normal.set_content_margin_all(8)
	var hover := _make_panel_style(Color(0.20, 0.10, 0.10, 0.95), Color(0.88, 0.28, 0.22, 0.95))
	hover.set_content_margin_all(8)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", hover)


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
	for c: Array in corners:
		var lbl := Label.new()
		lbl.text = String(c[0])
		lbl.add_theme_font_size_override("font_size", 24)
		lbl.add_theme_color_override("font_color", Color(0.75, 0.82, 0.76, 0.35))
		var preset: Control.LayoutPreset = c[2]
		lbl.set_anchors_preset(preset)
		var pos: Vector2 = c[1]
		lbl.offset_left = pos.x
		lbl.offset_top = pos.y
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
	btn_box.add_child(_make_button("[ SETTINGS ]", func(): open_settings("title", 0)))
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

	_briefing_body = Label.new()
	_briefing_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_briefing_body.add_theme_font_size_override("font_size", 14)
	_briefing_body.add_theme_color_override("font_color", Color(0.84, 0.87, 0.83))
	v.add_child(_briefing_body)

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
	cbox.add_child(_make_button("[ CLOSE ]", func(): inspect_closed.emit(), 220.0))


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
	panel.custom_minimum_size = Vector2(380, 0)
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

	v.add_child(_make_button("[ RESUME ]", func(): resume_requested.emit(), 320.0))
	v.add_child(_make_button("[ SETTINGS ]", func(): open_settings("pause", 0), 320.0))
	v.add_child(_make_button("[ RESTART EXPLORATION ]", func(): restart_requested.emit(), 320.0))
	v.add_child(_make_button("[ RETURN TO TITLE ]", func(): return_to_title_requested.emit(), 320.0))


# ---------------------------------------------------------------------------
# Tabbed Settings Menu (Audio & Display  |  Controls / Keybinds)
# ---------------------------------------------------------------------------
func _build_settings_panel() -> void:
	_settings_panel = Control.new()
	_settings_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_settings_panel)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.0, 0.0, 0.0, 0.82)
	_settings_panel.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_panel.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 520)
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.04, 0.045, 0.045, 0.97), Color(0.75, 0.22, 0.20, 0.82)))
	center.add_child(panel)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 14)
	panel.add_child(root_v)

	var title := Label.new()
	title.text = "SYSTEM SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.92, 0.94, 0.90))
	root_v.add_child(title)

	# Tab Selector Row
	var tab_row := HBoxContainer.new()
	tab_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tab_row.add_theme_constant_override("separation", 10)
	root_v.add_child(tab_row)

	_tab_general_btn = _make_button("AUDIO & DISPLAY", func(): _switch_settings_tab(0), 260.0, 38.0)
	_tab_controls_btn = _make_button("CONTROLS / KEYBINDS", func(): _switch_settings_tab(1), 260.0, 38.0)
	tab_row.add_child(_tab_general_btn)
	tab_row.add_child(_tab_controls_btn)

	# --- TAB 0: AUDIO & DISPLAY ---
	_general_tab_content = VBoxContainer.new()
	_general_tab_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_general_tab_content.add_theme_constant_override("separation", 16)
	root_v.add_child(_general_tab_content)

	# Master Audio Slider
	var vol_row := HBoxContainer.new()
	_general_tab_content.add_child(vol_row)
	var vol_lbl := Label.new()
	vol_lbl.text = "Master Audio Volume"
	vol_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vol_lbl.add_theme_font_size_override("font_size", 15)
	vol_row.add_child(vol_lbl)
	_vol_value_lbl = Label.new()
	_vol_value_lbl.text = "90%"
	_vol_value_lbl.add_theme_font_size_override("font_size", 15)
	_vol_value_lbl.add_theme_color_override("font_color", Color(0.88, 0.82, 0.65))
	vol_row.add_child(_vol_value_lbl)

	_vol_slider = HSlider.new()
	_vol_slider.min_value = 0.0
	_vol_slider.max_value = 1.0
	_vol_slider.step = 0.01
	_vol_slider.value = 0.9
	_vol_slider.value_changed.connect(func(val: float):
		_vol_value_lbl.text = "%d%%" % int(roundf(val * 100.0))
		volume_changed.emit(val)
	)
	_general_tab_content.add_child(_vol_slider)

	# Display Mode (Windowed / Fullscreen)
	var disp_lbl := Label.new()
	disp_lbl.text = "Display Mode"
	disp_lbl.add_theme_font_size_override("font_size", 15)
	_general_tab_content.add_child(disp_lbl)

	var disp_row := HBoxContainer.new()
	disp_row.add_theme_constant_override("separation", 12)
	_general_tab_content.add_child(disp_row)

	_windowed_btn = _make_button("[ WINDOWED ]", func():
		_update_display_mode_buttons(false)
		fullscreen_changed.emit(false)
	, 265.0, 38.0)
	_fullscreen_btn = _make_button("[ FULLSCREEN ]", func():
		_update_display_mode_buttons(true)
		fullscreen_changed.emit(true)
	, 265.0, 38.0)
	disp_row.add_child(_windowed_btn)
	disp_row.add_child(_fullscreen_btn)

	# Mouse Sensitivity Slider
	var sens_row := HBoxContainer.new()
	_general_tab_content.add_child(sens_row)
	var sens_lbl := Label.new()
	sens_lbl.text = "Mouse Sensitivity"
	sens_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sens_lbl.add_theme_font_size_override("font_size", 15)
	sens_row.add_child(sens_lbl)
	_sens_value_lbl = Label.new()
	_sens_value_lbl.text = "30%"
	_sens_value_lbl.add_theme_font_size_override("font_size", 15)
	_sens_value_lbl.add_theme_color_override("font_color", Color(0.88, 0.82, 0.65))
	sens_row.add_child(_sens_value_lbl)

	_sens_slider = HSlider.new()
	_sens_slider.min_value = 0.0008
	_sens_slider.max_value = 0.0055
	_sens_slider.step = 0.0001
	_sens_slider.value = 0.0022
	_sens_slider.value_changed.connect(func(val: float):
		var pct := int(roundf((val - 0.0008) / (0.0055 - 0.0008) * 100.0))
		_sens_value_lbl.text = "%d%%" % clampi(pct, 0, 100)
		sensitivity_changed.emit(val)
	)
	_general_tab_content.add_child(_sens_slider)

	# Retro PS1/VHS Filter Mode
	var retro_lbl := Label.new()
	retro_lbl.text = "Retro Visual Filter"
	retro_lbl.add_theme_font_size_override("font_size", 15)
	_general_tab_content.add_child(retro_lbl)

	_retro_btn = _make_button("Retro PS1/VHS Filter: HIGH", _cycle_retro_filter, 540.0, 40.0)
	_general_tab_content.add_child(_retro_btn)

	# --- TAB 1: CONTROLS / KEYBINDS ---
	_controls_tab_content = VBoxContainer.new()
	_controls_tab_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_controls_tab_content.add_theme_constant_override("separation", 10)
	root_v.add_child(_controls_tab_content)

	_keybind_status_lbl = Label.new()
	_keybind_status_lbl.text = "Click a binding to assign a new key or mouse button."
	_keybind_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_keybind_status_lbl.add_theme_font_size_override("font_size", 13)
	_keybind_status_lbl.add_theme_color_override("font_color", Color(0.86, 0.78, 0.56))
	_controls_tab_content.add_child(_keybind_status_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(560, 290)
	_controls_tab_content.add_child(scroll)

	var binds_v := VBoxContainer.new()
	binds_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	binds_v.add_theme_constant_override("separation", 6)
	scroll.add_child(binds_v)

	for action: StringName in SettingsManager.BINDABLE_ACTIONS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		binds_v.add_child(row)

		var lbl := Label.new()
		lbl.text = String(SettingsManager.ACTION_LABELS.get(action, String(action)))
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", Color(0.86, 0.89, 0.85))
		row.add_child(lbl)

		var bound_action: StringName = action
		var key_btn := _make_button("[ ... ]", func(): _begin_listening_for_bind(bound_action), 220.0, 34.0)
		row.add_child(key_btn)
		_keybind_buttons[action] = key_btn

	var restore_row := CenterContainer.new()
	_controls_tab_content.add_child(restore_row)
	restore_row.add_child(_make_button("[ RESTORE DEFAULT KEYBINDS ]", _on_restore_defaults_pressed, 300.0, 38.0))

	# Footer Back Button
	var footer_row := CenterContainer.new()
	root_v.add_child(footer_row)
	footer_row.add_child(_make_button("[ BACK ]", func(): close_settings(), 220.0, 40.0))

	_switch_settings_tab(0)


func _switch_settings_tab(tab_idx: int) -> void:
	_listening_action = &""
	_general_tab_content.visible = (tab_idx == 0)
	_controls_tab_content.visible = (tab_idx == 1)
	_apply_button_highlight(_tab_general_btn, tab_idx == 0)
	_apply_button_highlight(_tab_controls_btn, tab_idx == 1)
	if tab_idx == 1:
		refresh_keybind_labels()
		_keybind_status_lbl.text = "Click a binding to assign a new key or mouse button."


func _update_display_mode_buttons(is_fullscreen: bool) -> void:
	_apply_button_highlight(_windowed_btn, not is_fullscreen)
	_apply_button_highlight(_fullscreen_btn, is_fullscreen)


func _update_retro_button_label(mode_idx: int) -> void:
	match mode_idx:
		0:
			_retro_btn.text = "Retro PS1/VHS Filter: HIGH"
		1:
			_retro_btn.text = "Retro PS1/VHS Filter: SUBTLE"
		_:
			_retro_btn.text = "Retro PS1/VHS Filter: OFF"


func _cycle_retro_filter() -> void:
	var next_idx: int = ((_settings.retro_mode_idx if _settings else 0) + 1) % 3
	_update_retro_button_label(next_idx)
	retro_mode_changed.emit(next_idx)


func _begin_listening_for_bind(action: StringName) -> void:
	_listening_action = action
	refresh_keybind_labels()
	_keybind_status_lbl.text = "Listening for '%s'... Press any key or mouse button (ESC to cancel)." % _get_action_title(action)


func _cancel_listening(msg: String) -> void:
	_listening_action = &""
	refresh_keybind_labels()
	_keybind_status_lbl.text = msg


func _on_restore_defaults_pressed() -> void:
	_listening_action = &""
	keybinds_restore_requested.emit()
	refresh_keybind_labels()
	_keybind_status_lbl.text = "Default keybinds restored."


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
	sub.text = "SCP-087-1 OVERTOOK SUBJECT D-9914 DURING PURSUIT.\nSPRINT AND DO NOT STOP UNTIL FLOOR %d." % StairwellBuilder.TOTAL_FLIGHTS
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 15)
	sub.add_theme_color_override("font_color", Color(0.84, 0.84, 0.82))
	v.add_child(sub)

	v.add_child(_make_button("[ RETRY FROM FLOOR %d CHECKPOINT ]" % StairwellBuilder.FLOOR_CHASE_START, func(): retry_checkpoint_requested.emit(), 340.0))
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
		"VIDEO & AUDIO FEED FROM SUBJECT D-9914 TERMINATED AT LANDING %d.\n" % StairwellBuilder.TOTAL_FLIGHTS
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
