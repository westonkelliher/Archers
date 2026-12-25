extends CanvasLayer
# Campaign HUD: stage line + objective (top), boss bar, big banner, results table.

var _stage: Label
var _objective: Label
var _banner: VBoxContainer
var _banner_title: Label
var _banner_sub: Label
var _banner_tween: Tween
var _boss: Control
var _boss_name: Label
var _boss_bar: ProgressBar
var _table: PanelContainer
var _table_text: RichTextLabel

func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", Autoloader.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", maxi(4, size / 5))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _ready():
	layer = 40
	_stage = _label(30, NetTheme.TEXT_ACCENT)
	_stage.position = Vector2(0, 2) # on the top fence, clear of the arena
	_stage.size = Vector2(1920, 36)
	add_child(_stage)
	_objective = _label(26, NetTheme.TEXT_MAIN)
	_objective.position = Vector2(0, 36)
	_objective.size = Vector2(1920, 32)
	add_child(_objective)

	_boss = Control.new()
	_boss.position = Vector2(460, 1008) # on the bottom fence
	_boss.visible = false
	add_child(_boss)
	_boss_name = _label(30, Color(1.0, 0.45, 0.4))
	_boss_name.size = Vector2(1000, 36)
	_boss.add_child(_boss_name)
	_boss_bar = ProgressBar.new()
	_boss_bar.position = Vector2(0, 42)
	_boss_bar.size = Vector2(1000, 20)
	_boss_bar.show_percentage = false
	_boss_bar.max_value = 1.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.7)
	bg.set_border_width_all(2)
	bg.border_color = Color.BLACK
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.85, 0.15, 0.12)
	_boss_bar.add_theme_stylebox_override("background", bg)
	_boss_bar.add_theme_stylebox_override("fill", fill)
	_boss.add_child(_boss_bar)

	_banner = VBoxContainer.new()
	_banner.position = Vector2(160, 300)
	_banner.size = Vector2(1600, 200)
	_banner.modulate.a = 0.0
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_banner)
	_banner_title = _label(92, NetTheme.TEXT_ACCENT)
	_banner.add_child(_banner_title)
	_banner_sub = _label(34, NetTheme.TEXT_MAIN)
	_banner_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner.add_child(_banner_sub)

	_table = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = NetTheme.PANEL_BG
	style.border_color = NetTheme.PANEL_BORDER
	style.set_border_width_all(3)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(22)
	_table.add_theme_stylebox_override("panel", style)
	_table.position = Vector2(560, 250)
	_table.custom_minimum_size = Vector2(800, 0)
	_table.visible = false
	add_child(_table)
	_table_text = RichTextLabel.new()
	_table_text.bbcode_enabled = true
	_table_text.fit_content = true
	_table_text.scroll_active = false
	_table_text.add_theme_font_override("normal_font", Autoloader.font)
	_table_text.add_theme_font_size_override("normal_font_size", 34)
	_table_text.add_theme_color_override("default_color", NetTheme.TEXT_MAIN)
	_table.add_child(_table_text)

func set_stage(text: String):
	_stage.text = text

func set_objective(text: String):
	_objective.text = text

func banner(title: String, sub := "", hold := 2.2):
	_banner_title.text = title
	_banner_sub.text = sub
	if _banner_tween != null:
		_banner_tween.kill()
	_banner.modulate.a = 0.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner, "modulate:a", 1.0, 0.25)
	_banner_tween.tween_interval(hold)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.5)

func boss(boss_name: String, frac: float):
	_boss.visible = true
	_boss_name.text = boss_name
	_boss_bar.value = frac

func hide_boss():
	_boss.visible = false

# rows: [[name, Color, kills, revives, downs, tag], ...]
func show_table(title: String, rows: Array, footer := ""):
	var accent := NetTheme.TEXT_ACCENT.to_html(false)
	var dim := NetTheme.TEXT_DIM.to_html(false)
	var t := "[center][color=#%s]%s[/color][/center]\n" % [accent, title]
	t += "[table=4][cell][color=#%s]Archer      [/color][/cell][cell][color=#%s]  Kills  [/color][/cell][cell][color=#%s]  Revives  [/color][/cell][cell][color=#%s]  Downs[/color][/cell]" % [dim, dim, dim, dim]
	for r in rows:
		t += "[cell][color=#%s]%s[/color]%s   [/cell][cell]  %d[/cell][cell]  %d[/cell][cell]  %d[/cell]" % [
			r[1].to_html(false), r[0], r[5], r[2], r[3], r[4]]
	t += "[/table]"
	if footer != "":
		t += "\n[center][color=#%s]%s[/color][/center]" % [dim, footer]
	_table_text.text = t
	_table.visible = true

func hide_table():
	_table.visible = false

func clear():
	set_stage("")
	set_objective("")
	hide_boss()
	hide_table()
