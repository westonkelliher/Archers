extends CanvasLayer
# Upgrade cards for gamepad players: one card per pad that has upgrade points
# to spend, along the bottom of the screen. Reads Player state directly.

const KIND_NAMES := ["Arrow", "Bow", "Armor"]
const KIND_KEYS := ["arrow", "bow", "armor"]

var pad_input: Node
var _row: HBoxContainer
var _cards := {} # cid -> {panel, title, rows[]}

func _ready():
	layer = 51
	_row = HBoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 14)
	_row.position = Vector2(0, 760)
	_row.size = Vector2(1920, 240)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row)

func _process(_delta):
	if pad_input == null:
		return
	var live := {}
	for pad in pad_input.joined_pads():
		var p = pad_input.player_of(pad)
		if p == null or not pad.menu:
			continue
		live[pad.cid] = true
		if not _cards.has(pad.cid):
			_cards[pad.cid] = _make_card()
		_fill(_cards[pad.cid], pad, p)
	for cid in _cards.keys():
		if not live.has(cid):
			_cards[cid].panel.queue_free()
			_cards.erase(cid)

func _make_card() -> Dictionary:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = NetTheme.PANEL_BG
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(300, 0)
	panel.size_flags_vertical = Control.SIZE_SHRINK_END
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var title := Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", Autoloader.font)
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)
	var rows := []
	for i in 3:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 19)
		box.add_child(l)
		rows.append(l)
	var hint := Label.new()
	hint.text = "stick up/down: choose    A: pick"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", NetTheme.TEXT_DIM)
	box.add_child(hint)
	_row.add_child(panel)
	return {"panel": panel, "style": style, "title": title, "rows": rows}

func _fill(card: Dictionary, pad, p):
	card.style.border_color = p.playerColor
	card.title.text = "%s  -  %d pt%s" % [p.playerName, p.upgradePoints, "" if p.upgradePoints == 1 else "s"]
	card.title.add_theme_color_override("font_color", p.playerColor.lightened(0.25))
	for i in 3:
		var cur: String = str(p.equipment[KIND_KEYS[i]]).replace("_", " ")
		var upg: String = str(p.equipment_upgrades[KIND_KEYS[i]]).replace("_", " ")
		var l: Label = card.rows[i]
		var on: bool = pad.sel == i
		l.text = "%s %s:  %s  >  %s" % [">" if on else "  ", KIND_NAMES[i], cur, upg]
		l.add_theme_color_override("font_color", NetTheme.TEXT_ACCENT if on else NetTheme.TEXT_MAIN)
