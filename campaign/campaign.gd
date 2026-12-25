extends Node
# Co-op campaign director (local play). Added under Main when
# Autoloader.game_mode == "campaign". Runs the stage list in stages.gd:
# spawns enemies, tracks objectives, handles downs/revives, hands out
# upgrade points between stages, and scales everything by party size.
# Enemies (enemy.gd / boss.gd) call back into the helpers at the bottom.

const ENEMY := preload("res://campaign/enemy.gd")
const BOSS := preload("res://campaign/boss.gd")
const TELEGRAPH := preload("res://campaign/telegraph.gd")
const HUD := preload("res://campaign/hud.gd")
const STAGE_DATA := preload("res://campaign/stages.gd")
const SAVE_PATH := "user://campaign.cfg"
const ARENA := Rect2(95, 95, 1730, 890)
const CENTER := Vector2(960, 540)

const ARROW_SCENE := preload("res://arrow.tscn")
const POTION_SCENE := preload("res://potion.tscn")
const POOF_SCENE := preload("res://death_explosion.tscn")
const BURST_SCENE := preload("res://barrel_explosion.tscn")
const TEX_BARREL := preload("res://images/barrelLight.png")
const TEX_BARREL_TOP := preload("res://images/barrelTop.png")
const TEX_ARROW := preload("res://images/equipment/Arrow_I.png")
const TEX_CROWN := preload("res://images/crown.png")

# name -> [streams, pitch, volume_db]
var SFX := {
	"growl": [[preload("res://audio/sfx/wolf/growl1.ogg"), preload("res://audio/sfx/wolf/growl3.ogg")], 1.0, -4.0],
	"wolf_hurt": [[preload("res://audio/sfx/wolf/hurt2.ogg"), preload("res://audio/sfx/wolf/hurt3.ogg")], 1.0, -4.0],
	"wolf_death": [[preload("res://audio/sfx/wolf/death.ogg")], 1.0, -2.0],
	"shoot": [[preload("res://audio/shootBow.wav")], 0.85, -6.0],
	"thump": [[preload("res://audio/thump.mp3")], 1.0, -2.0],
	"boom": [[preload("res://audio/barrelBreak.mp3")], 0.7, 2.0],
	"horn": [[preload("res://audio/battleHorn.mp3")], 1.0, -4.0],
	"hit": [[preload("res://classic_hurt.mp3")], 0.7, -8.0],
	"die": [[preload("res://classic_hurt.mp3")], 0.5, -4.0],
	"clank": [[preload("res://audio/thump.mp3")], 2.2, -6.0],
	"fuse": [[preload("res://audio/bowLoad.mp3")], 1.7, -2.0],
	"heal": [[preload("res://audio/gulp 1.wav")], 0.8, 0.0],
	"revive": [[preload("res://audio/gulp 1.wav")], 1.4, 2.0],
	"blink": [[preload("res://audio/bowLoad.mp3")], 0.5, 0.0],
	"rain": [[preload("res://audio/falling.mp3")], 1.3, -8.0],
}

class Tomb extends Node2D:
	var color := Color.WHITE
	var label := ""
	var progress := 0.0
	func _ready():
		z_index = -1
	func _process(_d):
		queue_redraw()
	func _draw():
		draw_circle(Vector2.ZERO, 85.0, Color(color, 0.07))
		draw_arc(Vector2.ZERO, 85.0, 0, TAU, 48, Color(color, 0.35), 2.0, true)
		var stone := PackedVector2Array([Vector2(-16, 14), Vector2(-16, -14), Vector2(-10, -24),
			Vector2(0, -28), Vector2(10, -24), Vector2(16, -14), Vector2(16, 14)])
		draw_colored_polygon(stone, Color(0.55, 0.56, 0.6))
		draw_polyline(stone + PackedVector2Array([stone[0]]), Color(0.1, 0.1, 0.12), 2.5)
		draw_rect(Rect2(-2.5, -18, 5, 22), color)
		draw_rect(Rect2(-8, -11, 16, 5), color)
		if progress > 0.0:
			draw_arc(Vector2.ZERO, 40.0, -PI / 2, -PI / 2 + TAU * progress, 40, Color(0.35, 1.0, 0.45), 7.0, true)
		var font: Font = Autoloader.font
		var text := "revive " + label
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		draw_string_outline(font, Vector2(-w / 2, 44), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 4, Color.BLACK)
		draw_string(font, Vector2(-w / 2, 44), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, color.lightened(0.3))

class Cart extends StaticBody2D:
	var camp
	var isDead := false
	var hp := 400.0
	var max_hp := 400.0
	var radius := 62.0
	var _flash := 0.0
	func _ready():
		collision_layer = 16
		collision_mask = 0
		z_index = -1
		var cs := CollisionShape2D.new()
		var c := CircleShape2D.new()
		c.radius = 50.0
		cs.shape = c
		add_child(cs)
		for off in [Vector2(-34, 12), Vector2(34, 12), Vector2(0, -20)]:
			for tex in [camp.TEX_BARREL, camp.TEX_BARREL_TOP]:
				var s := Sprite2D.new()
				s.texture = tex
				s.scale = Vector2(0.11, 0.11)
				s.position = off
				add_child(s)
		var hit := Area2D.new()
		hit.collision_layer = 8
		hit.collision_mask = 4
		var hs := CollisionShape2D.new()
		var hc := CircleShape2D.new()
		hc.radius = 58.0
		hs.shape = hc
		hit.add_child(hs)
		add_child(hit)
		hit.body_entered.connect(_on_arrow)
	func _on_arrow(body):
		if body is Arrow and str(body.originPlayer).begins_with("enemy"):
			body.hitEntity()
			take_hit(body.damage)
	func take_hit(d: float):
		if isDead:
			return
		hp -= d
		_flash = 0.15
		Autoloader.damageNumbers(int(d), global_position + Vector2(0, -70))
		if hp <= 0:
			isDead = true
			camp.explode(global_position, 150.0, 0.0, 0.0, "", false)
			visible = false
	func _process(delta):
		_flash = maxf(0.0, _flash - delta)
		modulate = Color(1, 0.4, 0.4) if _flash > 0 else Color.WHITE
		queue_redraw()
	func _draw():
		var f := clampf(hp / max_hp, 0.0, 1.0)
		draw_rect(Rect2(-62, -88, 124, 14), Color(0, 0, 0, 0.75))
		draw_rect(Rect2(-60, -86, 120 * f, 10), Color(0.25, 0.75, 1.0))
		var font: Font = Autoloader.font
		draw_string_outline(font, Vector2(-34, -94), "WAGON", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 4, Color.BLACK)
		draw_string(font, Vector2(-34, -94), "WAGON", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.7, 0.9, 1.0))
	func clean():
		queue_free()

var main
var hud
var STAGES: Array = STAGE_DATA.STAGES
var ACTS: Array = STAGE_DATA.ACTS

var active := false    # a run is in progress (vs. idling in the yard)
var fighting := false  # a stage's combat is live
var stage_i := 0
var start_act := 0
var debug_stage := -1 # dev: jump straight to this stage index
var best_stage := 0
var mercy := 0
var enemies: Array = []
var boss = null
var cart = null
var tombs := {}       # playerID -> Tomb
var stats := {}       # playerID -> {kills, revives, downs, dmg}
var owed := {}        # playerID -> upgrade points waiting to be spent
var ready_ids := []
var _extra_hits := 0
const FORCE_HITS := 3
var _shake := 0.0
var _barrel_t := 0.0
var _sfx_players: Array = []
var _sfx_last := {}
var _act_button = null
var _shown_act := -1

################################################################################
# setup / yard

func _ready():
	main = get_parent()
	hud = HUD.new()
	hud.name = "CampaignHud"
	add_child(hud)
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_players.append(p)
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best_stage = int(cfg.get_value("progress", "best_stage", 0))
	_yard.call_deferred()

func _yard():
	main.bttnLabel.text = "Shoot to Start Campaign"
	hud.clear()
	hud.set_stage("CO-OP CAMPAIGN")
	hud.set_objective("Everyone joins, then everyone shoots the stone to begin")
	if _unlocked_act() > 0 and _act_button == null:
		main.createButton(_act_text(), _on_act_button)
		_act_button = main.get_node("MenuElements/VBoxContainer").get_child(-1)

func _unlocked_act() -> int:
	var act := 0
	for i in STAGES.size():
		if i <= best_stage:
			act = maxi(act, STAGES[i].act)
	return act

func _act_text() -> String:
	return "Start from: %s" % ACTS[start_act].name

func _on_act_button():
	Autoloader.buttonRef = null
	if active:
		return
	start_act = (start_act + 1) % (_unlocked_act() + 1)
	_act_button.setText(_act_text())

func on_start_button(pid):
	if active:
		return
	if pid not in main.players:
		return
	if pid in ready_ids:
		_extra_hits += 1 # ready players can out-vote someone who is away
	else:
		ready_ids.append(pid)
	ready_ids = ready_ids.filter(func(id): return id in main.players)
	var n: int = main.players.size()
	if ready_ids.size() >= n or _extra_hits >= FORCE_HITS:
		for id in main.players.keys(): # bench anyone who never readied up
			if id not in ready_ids:
				var p = main.players[id]
				p.unspawned = true
				p.global_position = Vector2(-5000, -5000)
				main.players.erase(id)
		start()
	else:
		main.bttnLabel.text = "Archers Ready (%d/%d)\n%d more hits start without the rest" % [
			ready_ids.size(), n, FORCE_HITS - _extra_hits]

func on_player_joined(p):
	_init_stats(p.playerID)
	if active:
		owed[p.playerID] = _points_before(stage_i)
		p.global_position = CENTER + Vector2(randf_range(-60, 60), 160)
		float_text(p.playerName + " joins the fight!", p.global_position + Vector2(0, -90), p.playerColor.lightened(0.3))

func _init_stats(pid):
	if not stats.has(pid):
		stats[pid] = {"kills": 0, "revives": 0, "downs": 0, "dmg": 0.0}

func _points_before(idx: int) -> int:
	var pts := 0
	for i in idx:
		pts += STAGES[i].reward
	return pts

################################################################################
# run loop

func start():
	active = true
	ready_ids = []
	_extra_hits = 0
	mercy = 0
	stats = {}
	owed = {}
	main.multiplayerStarted = true
	main.pvpOn = false
	main.get_node("MenuElements").position = Vector2(-5000, -5000)
	main.get_node("Dummies").position = Vector2(-5000, -5000)
	stage_i = 0
	for i in STAGES.size():
		if STAGES[i].act == start_act:
			stage_i = i
			break
	if debug_stage >= 0:
		stage_i = debug_stage
	for id in main.players:
		main.players[id].resetUpgrades()
		_init_stats(id)
		owed[id] = _points_before(stage_i)
	_run()

func _run():
	if stage_i > 0:
		_reset_arena()
		await _upgrade_phase("Gear up", "Spend your upgrades before the fight")
	while active and stage_i < STAGES.size():
		var st: Dictionary = STAGES[stage_i]
		var won: bool = await _play_stage(st)
		if not active:
			return
		if won:
			mercy = 0
			stage_i += 1
			_save_progress()
			if stage_i < STAGES.size():
				await _stage_clear(st)
		else:
			await _stage_failed()
	if active:
		await _victory()
		_end_run()

func _save_progress():
	if stage_i > best_stage:
		best_stage = stage_i
		var cfg := ConfigFile.new()
		cfg.set_value("progress", "best_stage", best_stage)
		cfg.save(SAVE_PATH)

func _wait(sec: float):
	await get_tree().create_timer(sec, false).timeout

func _reset_arena():
	fighting = false
	for e in enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	enemies.clear()
	boss = null
	cart = null
	for id in tombs:
		if is_instance_valid(tombs[id]):
			tombs[id].queue_free()
	tombs.clear()
	main.clearJunk()
	main.numBarrels = 0
	main.existingBodies.clear()
	hud.hide_boss()
	var ids: Array = main.players.keys()
	for i in ids.size():
		var p = main.players[ids[i]]
		p.refresh()
		p.controllable = true
		p.modulate = Color.WHITE
		p.velocity = Vector2.ZERO
		p.global_position = Vector2(960 + (i - (ids.size() - 1) / 2.0) * 90.0, 760)

func _play_stage(st: Dictionary) -> bool:
	_reset_arena()
	var act: Dictionary = ACTS[st.act]
	if st.act != _shown_act:
		_shown_act = st.act
		create_tween().tween_property(main.get_node("Courtyard"), "modulate", act.tint, 1.5)
		hud.banner(act.name, act.title, 2.0)
		sfx("horn")
		main.get_node("MusicPlayer").stop()
		await _wait(2.8)
	hud.set_stage("%s  -  Stage %d/%d  -  %s" % [act.name, stage_i + 1, STAGES.size(), st.name])
	hud.set_objective("")
	hud.banner(st.name, st.intro, 2.8)
	main.sfxManager(main.wardrums)
	if st.type in ["defend"]:
		_spawn_cart(st)
	await _wait(3.3)
	if not active:
		return false
	var music = main.get_node("MusicPlayer")
	music.pitch_scale = act.pitch * (1.08 if st.type == "boss" else 1.0)
	if music.stream != main.battleTheme or not music.playing:
		main.musicManager(main.battleTheme)
	fighting = true
	_barrel_t = 5.0
	var won := false
	match st.type:
		"waves":
			won = await _waves(st)
		"defend", "survive":
			won = await _timed(st)
		"boss":
			won = await _boss_fight(st)
	fighting = false
	return won

func _failed() -> bool:
	if not active:
		return true
	if cart != null and cart.isDead:
		return true
	return living_players().is_empty()

func _alive_enemies() -> int:
	var n := 0
	for e in enemies:
		if is_instance_valid(e) and not e.dead:
			n += 1
	return n

func _waves(st: Dictionary) -> bool:
	var waves: Array = st.waves
	for wi in waves.size():
		hud.set_objective("Wave %d / %d" % [wi + 1, waves.size()])
		if wi > 0:
			hud.banner("Wave %d" % (wi + 1), "", 0.9)
			await _wait(1.2)
		await spawn_group(waves[wi])
		while _alive_enemies() > 0:
			if _failed():
				return false
			hud.set_objective("Wave %d / %d   -   %d left" % [wi + 1, waves.size(), _alive_enemies()])
			await _wait(0.1)
	return not _failed()

func _timed(st: Dictionary) -> bool:
	var t: float = st.time
	var next_spawn := 1.0
	var next_rain: float = st.get("rain", 0.0)
	var gi := 0
	var what := "Protect the wagon" if st.type == "defend" else "Survive"
	while t > 0:
		if _failed():
			return false
		hud.set_objective("%s   -   %d:%02d" % [what, int(t) / 60, int(t) % 60])
		await _wait(0.1)
		t -= 0.1
		next_spawn -= 0.1
		if next_spawn <= 0 and t > 6.0:
			next_spawn = st.every
			if _alive_enemies() < 10 + 5 * n_players():
				spawn_group(st.pool[gi % st.pool.size()], null, true, 0.6 if st.type == "defend" else 0.0)
				gi += 1
		if st.has("rain"):
			next_rain -= 0.1
			if next_rain <= 0:
				next_rain = st.rain
				sfx("rain")
				for p in living_players():
					arrow_rain(p.global_position + p.velocity * 0.5 + Vector2(randf_range(-50, 50), randf_range(-50, 50)), 95.0, 1.25, 22.0)
				for i in n_players():
					arrow_rain(random_point(), 95.0, 1.4, 22.0)
	_rout()
	return not _failed()

func _boss_fight(st: Dictionary) -> bool:
	var b = BOSS.new()
	b.kind = st.boss
	b.camp = self
	b.hp_mult = (0.55 + 0.45 * n_players()) * _mercy_mult()
	b.min_hp = party_power() * b.BOSS_STATS[st.boss].secs * 0.22 * _mercy_mult()
	b.global_position = Vector2(960, 250)
	b.facing = PI / 2
	main.add_child(b)
	enemies.append(b)
	boss = b
	while is_instance_valid(b) and not b.dead:
		if _failed():
			return false
		hud.boss(b.boss_name, b.hp / b.max_hp)
		await _wait(0.1)
	hud.boss(st.name, 0.0)
	_rout()
	await _wait(1.2)
	hud.hide_boss()
	return not _failed()

# Stage is won: whatever is left runs for it.
func _rout():
	for e in enemies.duplicate():
		if is_instance_valid(e) and not e.dead:
			e.dead = true
			poof(e.global_position, Color(0.7, 0.7, 0.7))
			e.queue_free()
	enemies.clear()

func _stage_clear(st: Dictionary):
	main.get_node("MusicPlayer").stop()
	main.sfxManager(main.fanfare)
	hud.set_objective("")
	hud.banner("Stage Clear!" if st.type != "boss" else "%s falls!" % st.name, "", 1.8)
	_revive_all()
	for id in main.players:
		owed[id] = owed.get(id, 0) + st.reward
	await _wait(2.4)
	await _upgrade_phase("Stage %d clear" % stage_i, "Spend your upgrade points")

func _stage_failed():
	main.get_node("MusicPlayer").stop()
	sfx("horn")
	var why := "The wagon is lost!" if (cart != null and cart.isDead) else "Overrun!"
	mercy += 1
	hud.set_objective("")
	hud.banner(why, "Regroup. The enemy tires too - try again.", 2.6)
	await _wait(3.4)

func _mercy_mult() -> float:
	return 1.0 - 0.08 * mini(mercy, 4)

func _upgrade_phase(title: String, footer: String):
	var max_pts := 0
	for id in main.players:
		var p = main.players[id]
		var pts: int = owed.get(id, 0)
		owed[id] = 0
		max_pts = maxi(max_pts, pts)
		if pts <= 0:
			continue
		p.randomizeUpgradeOptions()
		p.state = "upgrading"
		p.upgradePoints = pts
		main.send_state_message(p)
	if max_pts == 0:
		return
	var music = main.get_node("MusicPlayer")
	music.pitch_scale = 1.0
	main.musicManager(main.jaunt)
	hud.show_table(title, _stat_rows(), footer)
	var limit := 25.0 + 6.0 * max_pts
	while limit > 0 and active:
		var waiting := 0
		for id in main.players:
			if main.players[id].upgradePoints > 0:
				waiting += 1
		if waiting == 0:
			break
		hud.set_objective("Choosing upgrades...  %d" % int(limit))
		await _wait(0.2)
		limit -= 0.2
	for id in main.players:
		var p = main.players[id]
		if p.upgradePoints > 0:
			owed[id] = owed.get(id, 0) + p.upgradePoints
			p.upgradePoints = 0
		p.state = "playing"
	main.send_all_states()
	hud.hide_table()
	hud.set_objective("")
	music.stop()

func _stat_rows(mvp = null) -> Array:
	var rows := []
	for id in main.players:
		var p = main.players[id]
		var s: Dictionary = stats.get(id, {"kills": 0, "revives": 0, "downs": 0})
		rows.append([p.playerName, p.playerColor.lightened(0.2), s.kills, s.revives, s.downs, "  (MVP)" if id == mvp else ""])
	rows.sort_custom(func(a, b): return a[2] > b[2])
	return rows

func _victory():
	var music = main.get_node("MusicPlayer")
	music.stop()
	music.pitch_scale = 1.0
	create_tween().tween_property(main.get_node("Courtyard"), "modulate", Color.WHITE, 3.0)
	_revive_all()
	main.sfxManager(main.fanfare)
	hud.set_stage("")
	hud.set_objective("")
	hud.banner("VICTORY", "The Hollow King is no more. The keep stands.", 3.5)
	await _wait(4.3)
	var mvp = null
	var best := -1.0
	for id in main.players:
		var score: float = stats[id].kills + 2.0 * stats[id].revives + stats[id].dmg / 400.0
		if score > best:
			best = score
			mvp = id
	if mvp != null:
		var crown = main.players[mvp].get_node("RoyalCrown")
		crown.texture = TEX_CROWN
		crown.visible = true
	main.musicManager(main.jaunt)
	hud.show_table("The Archers of the Keep", _stat_rows(mvp), "Thanks for playing!")
	await _wait(14.0)
	hud.hide_table()

func _end_run():
	active = false
	fighting = false
	_shown_act = -1
	_reset_arena()
	main.get_node("Courtyard").modulate = Color.WHITE
	main.get_node("MusicPlayer").pitch_scale = 1.0
	main.gameOver()
	_yard()
	if _act_button != null:
		_act_button.setText(_act_text())

################################################################################
# per-frame: revives, potion barrels, screen shake

func _physics_process(delta):
	if not active:
		return
	for id in tombs.keys():
		var tomb: Tomb = tombs[id]
		var p = main.players.get(id)
		if p == null or not p.isDead:
			tomb.queue_free()
			tombs.erase(id)
			continue
		var helper = null
		for q in living_players():
			if q.global_position.distance_to(tomb.global_position) < 85.0:
				helper = q
				break
		tomb.progress = clampf(tomb.progress + (delta / 2.2 if helper != null else -delta / 3.0), 0.0, 1.0)
		if tomb.progress >= 1.0:
			stats[helper.playerID].revives += 1
			_revive(p, 0.5)
			sfx("revive", p.global_position)
			float_text("%s is back up!" % p.playerName, p.global_position + Vector2(0, -90), Color(0.5, 1.0, 0.6))
	if fighting:
		_barrel_t -= delta
		if _barrel_t <= 0:
			_barrel_t = 8.0
			if main.numBarrels < 3:
				main.barrelLogic()
				var b = main.existingBodies[-1]
				b.items = [
					{"name": "nothing", "weight": 30, "scene": null},
					{"name": "potion", "weight": 70, "scene": "res://potion.tscn"},
				]

func _process(delta):
	if _shake > 0.2:
		_shake = lerpf(_shake, 0.0, minf(1.0, 9.0 * delta))
		main.get_viewport().canvas_transform.origin = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
	elif _shake != 0.0:
		_shake = 0.0
		main.get_viewport().canvas_transform.origin = Vector2.ZERO

func on_player_down():
	for id in main.players:
		var p = main.players[id]
		if p.isDead and not tombs.has(id):
			_init_stats(id)
			stats[id].downs += 1
			var tomb := Tomb.new()
			tomb.color = p.playerColor
			tomb.label = p.playerName
			tomb.global_position = p.savedPosition.clamp(ARENA.position, ARENA.end)
			main.add_child(tomb)
			tombs[id] = tomb
			shake(8.0)

func _revive(p, frac: float):
	var pos: Vector2 = p.savedPosition if p.savedPosition != null else CENTER
	if tombs.has(p.playerID):
		pos = tombs[p.playerID].global_position
		tombs[p.playerID].queue_free()
		tombs.erase(p.playerID)
	p.isDead = false
	p.controllable = true
	p.velocity_knock = Vector2.ZERO
	p.global_position = pos
	var hb = p.get_node("Healthbar")
	hb.value = hb.max_value * frac
	p.get_node("Healthbar/Damagebar").value = hb.value
	p.invulnerable = true
	p.modulate = Color(1, 1, 1, 0.5)
	var pid: int = p.get_instance_id()
	get_tree().create_timer(2.0, false).timeout.connect(func():
		var who = instance_from_id(pid)
		if who != null:
			who.invulnerable = false
			who.modulate = Color.WHITE)

func _revive_all():
	for id in main.players:
		var p = main.players[id]
		if p.isDead:
			_revive(p, 1.0)

func _spawn_cart(st: Dictionary):
	cart = Cart.new()
	cart.camp = self
	cart.max_hp = st.cart_hp * (0.85 + 0.25 * n_players())
	cart.hp = cart.max_hp
	cart.global_position = CENTER
	main.add_child(cart)

################################################################################
# helpers for enemies

func n_players() -> int:
	return maxi(1, main.players.size())

# Rough arrows-on-target damage per second of the whole party, from real gear.
func party_power() -> float:
	var power := 0.0
	for id in main.players:
		var p = main.players[id]
		power += p.arrowDamage / (p.get_node("Bow").draw_time + 0.3)
	return power

func living_players() -> Array:
	var out := []
	for id in main.players:
		var p = main.players[id]
		if not p.isDead:
			out.append(p)
	return out

func target_radius(t) -> float:
	return t.radius if t == cart else 0.0

func random_point(min_player_dist := 0.0) -> Vector2:
	var pos := CENTER
	for i in 16:
		pos = Vector2(randf_range(ARENA.position.x + 60, ARENA.end.x - 60),
			randf_range(ARENA.position.y + 60, ARENA.end.y - 60))
		if _clear_of_players(pos, min_player_dist):
			break
	return pos

func _clear_of_players(pos: Vector2, dist: float) -> bool:
	for p in living_players():
		if p.global_position.distance_to(pos) < dist:
			return false
	return true

func _edge_point() -> Vector2:
	var pos := CENTER
	for i in 16:
		var along := randf()
		match randi() % 4:
			0: pos = Vector2(lerpf(ARENA.position.x, ARENA.end.x, along), ARENA.position.y + 25)
			1: pos = Vector2(lerpf(ARENA.position.x, ARENA.end.x, along), ARENA.end.y - 25)
			2: pos = Vector2(ARENA.position.x + 25, lerpf(ARENA.position.y, ARENA.end.y, along))
			3: pos = Vector2(ARENA.end.x - 25, lerpf(ARENA.position.y, ARENA.end.y, along))
		if _clear_of_players(pos, 330.0):
			break
	return pos

# group: {"wolf": 3, "elite_archer": 1}. Counts scale with party size unless
# `scale` is false. `near` spawns around a point instead of at the arena edge.
func spawn_group(group: Dictionary, near = null, scale := true, cart_share := 0.0):
	var n := n_players()
	var list := []
	for key in group:
		var count: int = group[key]
		if scale:
			count = int(ceil(count * (0.55 + 0.45 * n) - 0.001))
		for i in count:
			list.append(key)
	list.shuffle()
	var hp_mult: float = (1.0 + 0.1 * (n - 1)) * (1.0 + 0.06 * stage_i) * _mercy_mult()
	for key in list:
		if not active:
			return
		var e = ENEMY.new()
		e.kind = key.trim_prefix("elite_")
		e.elite = key.begins_with("elite_")
		e.camp = self
		e.hp_mult = hp_mult
		e.prefer_cart = cart != null and e.kind != "archer" and e.kind != "shaman" and randf() < cart_share
		var pos: Vector2 = _edge_point() if near == null else \
			(near + Vector2.from_angle(randf() * TAU) * randf_range(50, 90)).clamp(ARENA.position, ARENA.end)
		e.global_position = pos
		telegraph("spawn", pos, {"duration": 0.7, "color": Color(0.3, 0.1, 0.4)})
		main.add_child(e)
		enemies.append(e)
		await _wait(0.22)

func on_enemy_died(e):
	enemies.erase(e)
	if e == boss:
		boss = null
	if stats.has(e.last_hit_by):
		stats[e.last_hit_by].kills += 1
	if not e.is_boss and e.kind != "bomber" and randf() < 0.07:
		var potion = POTION_SCENE.instantiate()
		potion.global_position = e.global_position
		main.add_child.call_deferred(potion)

func note_damage(by: String, amount: float):
	if stats.has(by):
		stats[by].dmg += amount

func hurt(t, dmg: float, knock := Vector2.ZERO):
	if t == null or not is_instance_valid(t) or t.isDead:
		return
	if t == cart:
		cart.take_hit(dmg)
		return
	if t.invulnerable or not fighting:
		return
	t.playerDamaged(int(dmg))
	if not t.isDead:
		t.set_knockback(knock)

func enemy_arrow(pos: Vector2, angle: float, power: float, lift: float, dmg: float):
	var arrow = ARROW_SCENE.instantiate()
	arrow.set_graphic("Arrow_I")
	arrow.modulate = Color(1.0, 0.45, 0.4)
	arrow.global_position = pos + Vector2(29, 0).rotated(angle)
	arrow.rotation = angle
	arrow.linear_velocity = Vector2(30.0 * power, 0).rotated(angle)
	arrow.z_velo = lift
	arrow.originPlayer = "enemy"
	arrow.damage = int(dmg)
	main.add_child(arrow)

func telegraph(mode: String, pos: Vector2, opts := {}) -> Node2D:
	var t = TELEGRAPH.new()
	t.mode = mode
	t.global_position = pos
	for k in opts:
		t.set(k, opts[k])
	main.add_child(t)
	return t

func explode(pos: Vector2, radius: float, dmg_players: float, dmg_enemies: float, by := "", hurt_enemies := true):
	telegraph("blast", pos, {"radius": radius, "duration": 0.35})
	var burst = BURST_SCENE.instantiate()
	burst.global_position = pos
	burst.amount = 24
	burst.emitting = true
	main.add_child(burst)
	get_tree().create_timer(2.2, false).timeout.connect(burst.queue_free)
	shake(10.0)
	sfx("boom", pos)
	for p in living_players():
		var off: Vector2 = p.global_position - pos
		if off.length() < radius and dmg_players > 0:
			hurt(p, dmg_players, off.normalized() * 650.0)
	if cart != null and not cart.isDead and dmg_players > 0 and cart.global_position.distance_to(pos) < radius + cart.radius:
		cart.take_hit(dmg_players * 0.6)
	if not hurt_enemies:
		return
	for e in enemies.duplicate():
		if not is_instance_valid(e) or e.dead:
			continue
		var off: Vector2 = e.global_position - pos
		if off.length() < radius + e.radius:
			# short delay so chain reactions ripple instead of popping at once
			var eid: int = e.get_instance_id()
			get_tree().create_timer(0.14, false).timeout.connect(func():
				var victim = instance_from_id(eid)
				if victim != null:
					victim.take_damage(dmg_enemies * (0.6 if victim.is_boss else 1.0), by, off.normalized(), true))

func bomb_at(pos: Vector2, delay: float, radius: float, dmg: float):
	pos = pos.clamp(ARENA.position, ARENA.end)
	var b := Sprite2D.new()
	b.texture = TEX_BARREL
	b.global_position = pos + Vector2(0, -260)
	b.scale = Vector2(0.05, 0.05)
	b.modulate = Color(1.0, 0.6, 0.5)
	b.z_index = 4
	main.add_child(b)
	var tw := b.create_tween().set_parallel(true)
	tw.tween_property(b, "global_position", pos, delay).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(b, "scale", Vector2(0.1, 0.1), delay)
	tw.tween_property(b, "rotation", 5.0, delay)
	var bid := b.get_instance_id()
	telegraph("circle", pos, {"radius": radius, "duration": delay, "color": Color(1.0, 0.5, 0.1),
		"on_done": func():
			var barrel = instance_from_id(bid)
			if barrel != null:
				barrel.queue_free()
			if fighting:
				explode(pos, radius, dmg, 0.0, "", false)})

func arrow_rain(pos: Vector2, radius: float, delay: float, dmg: float):
	pos = pos.clamp(ARENA.position, ARENA.end)
	telegraph("circle", pos, {"radius": radius, "duration": delay, "on_done": func(): _rain_land(pos, radius, dmg)})

func _rain_land(pos: Vector2, radius: float, dmg: float):
	if not fighting:
		return
	sfx("thump", pos)
	for p in living_players():
		if p.global_position.distance_to(pos) < radius:
			hurt(p, dmg)
	var holder := Node2D.new()
	holder.global_position = pos
	holder.z_index = -1
	main.add_child(holder)
	for i in 7:
		var s := Sprite2D.new()
		s.texture = TEX_ARROW
		s.hframes = 2
		s.frame = 1
		s.scale = Vector2(0.17, 0.17)
		s.modulate = Color(1.0, 0.45, 0.4)
		s.rotation = PI / 2 + randf_range(-0.35, 0.35)
		s.position = Vector2.from_angle(randf() * TAU) * randf() * radius * 0.85
		holder.add_child(s)
	var tw := holder.create_tween()
	tw.tween_interval(0.8)
	tw.tween_property(holder, "modulate:a", 0.0, 0.6)
	tw.tween_callback(holder.queue_free)

func poof(pos: Vector2, color: Color):
	var fx = POOF_SCENE.instantiate()
	fx.global_position = pos
	fx.modulate = color
	fx.amount = 22
	fx.emitting = true
	main.add_child(fx)
	get_tree().create_timer(2.2, false).timeout.connect(fx.queue_free)

func float_text(text: String, pos: Vector2, color: Color):
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Autoloader.font)
	l.add_theme_font_size_override("font_size", 26)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	l.z_index = 6
	main.add_child(l)
	l.global_position = pos - Vector2(l.get_minimum_size().x / 2, 0)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - 46, 0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.3)
	tw.tween_callback(l.queue_free)

func shake(amount: float):
	_shake = maxf(_shake, amount)

func sfx(sound: String, _pos := Vector2.ZERO):
	var now := Time.get_ticks_msec()
	if now - _sfx_last.get(sound, -1000) < 70:
		return
	_sfx_last[sound] = now
	var spec: Array = SFX[sound]
	for p in _sfx_players:
		if not p.playing:
			p.stream = spec[0][randi() % spec[0].size()]
			p.pitch_scale = spec[1] * randf_range(0.94, 1.06)
			p.volume_db = spec[2]
			p.play()
			return
