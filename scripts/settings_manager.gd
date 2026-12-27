class_name SettingsManager
extends RefCounted

const CONFIG_PATH: String = "user://settings.cfg"

const BINDABLE_ACTIONS: Array[StringName] = [
	&"move_forward",
	&"move_backward",
	&"move_left",
	&"move_right",
	&"sprint",
	&"toggle_flashlight",
	&"interact",
	&"place_marker",
	&"zoom_camera",
	&"pause_game",
]

const ACTION_LABELS: Dictionary = {
	&"move_forward": "Move Forward",
	&"move_backward": "Move Backward",
	&"move_left": "Move Left",
	&"move_right": "Move Right",
	&"sprint": "Sprint",
	&"toggle_flashlight": "75W Floodlight",
	&"interact": "Inspect / Interact",
	&"place_marker": "Place LED Marker",
	&"zoom_camera": "Camcorder Zoom",
	&"pause_game": "Pause / Menu",
}

var master_volume: float = 0.9
var fullscreen: bool = false
var mouse_sensitivity: float = 0.0022
var retro_mode_idx: int = 0

var _default_keybinds: Dictionary = {}


func initialize() -> void:
	_capture_default_keybinds()
	load_settings()
	apply_audio()
	apply_display()


func _capture_default_keybinds() -> void:
	_default_keybinds.clear()
	for action: StringName in BINDABLE_ACTIONS:
		var evts: Array[InputEvent] = []
		if InputMap.has_action(action):
			for ev: InputEvent in InputMap.action_get_events(action):
				evts.append(ev.duplicate())
		_default_keybinds[action] = evts


func load_settings() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(CONFIG_PATH)
	if err != OK:
		# First run: save current defaults immediately so default keybinds are persisted too
		save_settings()
		return

	master_volume = clampf(float(cfg.get_value("audio", "master_volume", 0.9)), 0.0, 1.0)
	fullscreen = bool(cfg.get_value("display", "fullscreen", false))
	mouse_sensitivity = clampf(float(cfg.get_value("controls", "mouse_sensitivity", 0.0022)), 0.0008, 0.0055)
	retro_mode_idx = clampi(int(cfg.get_value("display", "retro_mode_idx", 0)), 0, 2)

	# Restore saved default snapshot if present, otherwise keep captured project.godot defaults
	if cfg.has_section("default_keybinds"):
		for action: StringName in BINDABLE_ACTIONS:
			var key_name := String(action)
			if cfg.has_section_key("default_keybinds", key_name):
				var serialized: Variant = cfg.get_value("default_keybinds", key_name)
				var parsed: Array[InputEvent] = _deserialize_events(serialized)
				if not parsed.is_empty():
					_default_keybinds[action] = parsed

	# Apply custom user keybinds
	if cfg.has_section("keybinds"):
		for action: StringName in BINDABLE_ACTIONS:
			var key_name := String(action)
			if cfg.has_section_key("keybinds", key_name):
				var serialized: Variant = cfg.get_value("keybinds", key_name)
				var parsed: Array[InputEvent] = _deserialize_events(serialized)
				if not parsed.is_empty() and InputMap.has_action(action):
					InputMap.action_erase_events(action)
					for ev: InputEvent in parsed:
						InputMap.action_add_event(action, ev)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "retro_mode_idx", retro_mode_idx)
	cfg.set_value("controls", "mouse_sensitivity", mouse_sensitivity)

	for action: StringName in BINDABLE_ACTIONS:
		var key_name := String(action)
		if _default_keybinds.has(action):
			var def_evts: Array[InputEvent] = _default_keybinds[action]
			cfg.set_value("default_keybinds", key_name, _serialize_events(def_evts))
		if InputMap.has_action(action):
			var cur_evts: Array[InputEvent] = InputMap.action_get_events(action)
			cfg.set_value("keybinds", key_name, _serialize_events(cur_evts))

	cfg.save(CONFIG_PATH)


func apply_audio() -> void:
	var db: float = linear_to_db(maxf(master_volume, 0.001)) if master_volume > 0.001 else -80.0
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(&"Master"), db)


func apply_display() -> void:
	var target_mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != target_mode:
		DisplayServer.window_set_mode(target_mode)


func set_master_volume(val: float) -> void:
	master_volume = clampf(val, 0.0, 1.0)
	apply_audio()
	save_settings()


func set_fullscreen(enabled: bool) -> void:
	fullscreen = enabled
	apply_display()
	save_settings()


func set_mouse_sensitivity(val: float) -> void:
	mouse_sensitivity = clampf(val, 0.0008, 0.0055)
	save_settings()


func set_retro_mode(idx: int) -> void:
	retro_mode_idx = clampi(idx, 0, 2)
	save_settings()


func get_retro_strength() -> float:
	match retro_mode_idx:
		0:
			return 1.0
		1:
			return 0.45
		_:
			return 0.0


func rebind_action(action: StringName, new_event: InputEvent) -> void:
	if not InputMap.has_action(action):
		return
	var clean_event := _normalize_event(new_event)
	if clean_event == null:
		return
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, clean_event)
	save_settings()


func restore_default_keybinds() -> void:
	for action: StringName in BINDABLE_ACTIONS:
		if not InputMap.has_action(action) or not _default_keybinds.has(action):
			continue
		InputMap.action_erase_events(action)
		var def_evts: Array[InputEvent] = _default_keybinds[action]
		for ev: InputEvent in def_evts:
			InputMap.action_add_event(action, ev.duplicate())
	save_settings()


func get_action_label(action: StringName) -> String:
	return String(ACTION_LABELS.get(action, String(action)))


func get_action_binding_text(action: StringName) -> String:
	if not InputMap.has_action(action):
		return "UNBOUND"
	var evts: Array[InputEvent] = InputMap.action_get_events(action)
	if evts.is_empty():
		return "UNBOUND"
	return format_input_event(evts[0])


static func format_input_event(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var kev := ev as InputEventKey
		var code: Key = kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode
		var label := OS.get_keycode_string(code)
		if label.is_empty():
			return "KEY %d" % int(code)
		return label.to_upper()
	if ev is InputEventMouseButton:
		var mev := ev as InputEventMouseButton
		match mev.button_index:
			MOUSE_BUTTON_LEFT:
				return "LMB"
			MOUSE_BUTTON_RIGHT:
				return "RMB"
			MOUSE_BUTTON_MIDDLE:
				return "MMB"
			MOUSE_BUTTON_WHEEL_UP:
				return "WHEEL UP"
			MOUSE_BUTTON_WHEEL_DOWN:
				return "WHEEL DOWN"
			MOUSE_BUTTON_XBUTTON1:
				return "MOUSE 4"
			MOUSE_BUTTON_XBUTTON2:
				return "MOUSE 5"
			_:
				return "MOUSE %d" % int(mev.button_index)
	return ev.as_text().to_upper()


static func _normalize_event(ev: InputEvent) -> InputEvent:
	if ev is InputEventKey:
		var src := ev as InputEventKey
		var copy := InputEventKey.new()
		copy.physical_keycode = src.physical_keycode if src.physical_keycode != KEY_NONE else src.keycode
		return copy
	if ev is InputEventMouseButton:
		var src_m := ev as InputEventMouseButton
		var copy_m := InputEventMouseButton.new()
		copy_m.button_index = src_m.button_index
		return copy_m
	return null


static func _serialize_events(evts: Array[InputEvent]) -> Array[String]:
	var out: Array[String] = []
	for ev: InputEvent in evts:
		if ev is InputEventKey:
			var kev := ev as InputEventKey
			var code: int = int(kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode)
			if code != 0:
				out.append("key:%d" % code)
		elif ev is InputEventMouseButton:
			var mev := ev as InputEventMouseButton
			out.append("mouse:%d" % int(mev.button_index))
	return out


static func _deserialize_events(data: Variant) -> Array[InputEvent]:
	var out: Array[InputEvent] = []
	if not (data is Array):
		return out
	var arr: Array = data
	for item: Variant in arr:
		var s := String(item)
		if s.begins_with("key:"):
			var code := int(s.substr(4))
			if code > 0:
				var kev := InputEventKey.new()
				kev.physical_keycode = code as Key
				out.append(kev)
		elif s.begins_with("mouse:"):
			var btn := int(s.substr(6))
			if btn > 0:
				var mev := InputEventMouseButton.new()
				mev.button_index = btn as MouseButton
				out.append(mev)
	return out
