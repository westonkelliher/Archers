extends Control
# Landing screen: Versus / Co-op Campaign (local) or Host / Join Online.
# Navigable with a gamepad (stick or D-pad + A); lists detected controllers.
# On web, ?room=CODE prefills the room so an invite link is one click to join.

const SETTINGS_PATH := "user://settings.cfg"

var room_edit: LineEdit
var pads_label: Label

func _ready():
	var bg := ColorRect.new()
	bg.color = NetTheme.PANEL_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# Centered by a container, not by coordinates, so it is right at any window size.
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(420, 0)
	box.add_theme_constant_override("separation", 16)
	center.add_child(box)

	var title := Label.new()
	title.text = "ARCHERS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", NetTheme.TEXT_ACCENT)
	box.add_child(title)

	var local_btn := _button(box, "Versus  (local)")
	local_btn.pressed.connect(func(): _start("local"))
	var camp_btn := _button(box, "Co-op Campaign  (local)")
	camp_btn.pressed.connect(func(): _start("local", "campaign"))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var room_label := Label.new()
	room_label.text = "Room:"
	room_label.add_theme_color_override("font_color", NetTheme.TEXT_MAIN)
	row.add_child(room_label)
	room_edit = LineEdit.new()
	room_edit.text = _random_room()
	room_edit.custom_minimum_size = Vector2(200, 0)
	room_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(room_edit)

	var host_btn := _button(box, "Host Online")
	host_btn.pressed.connect(func(): _start("host"))
	var join_btn := _button(box, "Join Online")
	join_btn.pressed.connect(func(): _start("client"))

	var modes: Array = Autoloader.music_modes()
	if modes.size() > 1:
		var cfg := ConfigFile.new()
		if cfg.load(SETTINGS_PATH) == OK:
			var saved: String = cfg.get_value("audio", "music_mode", "original")
			Autoloader.music_mode = saved if saved in modes else "original"
		var music_btn := _button(box, _music_text())
		music_btn.pressed.connect(func():
			Autoloader.music_mode = modes[(modes.find(Autoloader.music_mode) + 1) % modes.size()]
			music_btn.text = _music_text()
			var save := ConfigFile.new()
			save.set_value("audio", "music_mode", Autoloader.music_mode)
			save.save(SETTINGS_PATH))

	pads_label = Label.new()
	pads_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pads_label.add_theme_color_override("font_color", NetTheme.TEXT_DIM)
	box.add_child(pads_label)
	Input.joy_connection_changed.connect(func(_d, _c): _refresh_pads())
	_refresh_pads()

	local_btn.grab_focus()
	var params := _url_params()
	if params.has("room"):
		room_edit.text = params["room"]
		join_btn.grab_focus()

# Godot's default ui_accept has no gamepad button, so A / Start press the focused button here.
func _input(event):
	if event is InputEventJoypadButton and event.pressed \
			and (event.button_index == JOY_BUTTON_A or event.button_index == JOY_BUTTON_START):
		var focused := get_viewport().gui_get_focus_owner()
		if focused is Button:
			get_viewport().set_input_as_handled()
			focused.pressed.emit()

func _music_text() -> String:
	return "Music:  " + Autoloader.music_mode.capitalize()

func _refresh_pads():
	var ids := Input.get_connected_joypads()
	if ids.is_empty():
		pads_label.text = "No controllers detected - keyboard + mouse only"
		return
	var lines := ["Controllers (%d) - stick + A to pick a mode" % ids.size()]
	for id in ids:
		lines.append("%d: %s" % [id + 1, Input.get_joy_name(id)])
	pads_label.text = "\n".join(lines)

func _button(parent: Node, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 56)
	b.add_theme_font_size_override("font_size", 28)
	parent.add_child(b)
	return b

func _start(mode: String, game_mode := "versus"):
	Autoloader.net_mode = mode
	Autoloader.game_mode = game_mode
	var room := room_edit.text.strip_edges().to_lower()
	Autoloader.net_room = room if room != "" else "arena"
	get_tree().change_scene_to_file("res://main.tscn")

func _random_room() -> String:
	var letters := "abcdefghjkmnpqrstuvwxyz"
	var out := ""
	for i in 4:
		out += letters[randi() % letters.length()]
	return out

func _url_params() -> Dictionary:
	var out := {}
	if not OS.has_feature("web"):
		return out
	var search := str(JavaScriptBridge.eval("location.search"))
	for pair in search.trim_prefix("?").split("&"):
		var kv := pair.split("=")
		if kv.size() == 2 and kv[1] != "":
			out[kv[0]] = kv[1].uri_decode()
	return out
