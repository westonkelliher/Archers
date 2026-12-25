extends SceneTree
# Headless playthrough with bot players, for script errors and balance:
#   godot --headless -s campaign/dev/bot_run.gd -- [players=2] [speed=6] [act=0] [skill=0.7]
# Screenshots (needs a display, e.g. xvfb-run -a godot --rendering-driver opengl3 -s ...):
#   ... -- stage=4 only=1 shots=/tmp/out every=4     (stage is 0-based; only=1 stops after it)
# Bots kite, aim with lead, revive each other and pick random upgrades.

var n_bots := 2
var speed := 6.0
var act := 0
var skill := 0.7
var main
var camp
var bots := {}
var t_stage := 0.0
var last_stage := -1
var fails := {}
var shots := ""
var every := 4.0
var only := false
var shot_t := 0.0
var shot_n := 0

func _arg(name: String, def: float) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(name + "="):
			return float(a.split("=")[1])
	return def

func _initialize():
	n_bots = int(_arg("players", 2))
	speed = _arg("speed", 6.0)
	act = int(_arg("act", 0))
	skill = _arg("skill", 0.7)
	every = _arg("every", 4.0)
	only = _arg("only", 0) > 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.split("=")[1]
	Engine.time_scale = speed
	Engine.physics_ticks_per_second = int(60 * speed)
	Engine.max_physics_steps_per_frame = 64
	var auto = root.get_node("Autoloader")
	auto.game_mode = "campaign"
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run.call_deferred()

func _send(id: String, msg: String):
	main.get_node("Controlpads").message_received.emit(id, msg)

func _run():
	for i in 5: await physics_frame
	camp = main.campaign
	for i in n_bots:
		var id := "bot-%d" % i
		_send(id, "move:0,0")
		bots[id] = {"pull": 0.0, "hold": 0.6, "strafe": 1.0, "st": 0.0, "aim": Vector2.RIGHT}
	camp.start_act = act
	camp.best_stage = 99
	camp.debug_stage = int(_arg("stage", -1))
	camp.start()
	var wall := Time.get_ticks_msec()
	while camp.active:
		await physics_frame
		var dt := 1.0 / 60.0
		if camp.stage_i != last_stage:
			if last_stage >= 0:
				print("STAGE %d '%s' cleared in %.0fs  fails=%d  downs=%s" % [last_stage + 1, camp.STAGES[last_stage].name, t_stage, fails.get(last_stage, 0), _downs()])
			last_stage = camp.stage_i
			t_stage = 0.0
		if camp.fighting:
			t_stage += dt
		if only and last_stage >= 0 and (camp.stage_i != int(_arg("stage", 0)) or camp.mercy > 0):
			break
		if shots != "":
			shot_t += dt
			if shot_t >= every and shot_n < 12:
				shot_t = 0.0
				shot_n += 1
				root.get_texture().get_image().save_png("%s/shot_%02d.png" % [shots, shot_n])
		if camp.mercy > fails.get(camp.stage_i, 0):
			fails[camp.stage_i] = camp.mercy
			print("  fail #%d on stage %d at %.0fs" % [camp.mercy, camp.stage_i + 1, t_stage])
			if camp.mercy >= 8:
				print("RESULT: STUCK on stage %d" % (camp.stage_i + 1))
				quit(1)
				return
		for id in bots:
			_bot(id, bots[id], dt)
		if (Time.get_ticks_msec() - wall) > 1000 * 60 * 25:
			print("RESULT: TIMEOUT at stage %d" % (camp.stage_i + 1))
			quit(1)
			return
		if camp.stage_i >= camp.STAGES.size():
			break
	print("STAGE %d cleared in %.0fs fails=%d" % [last_stage + 1, t_stage, fails.get(last_stage, 0)])
	print("STATS ", camp.stats)
	print("RESULT: OK campaign finished")
	quit(0)

func _downs() -> String:
	var out := []
	for id in camp.stats:
		out.append(str(camp.stats[id].downs))
	return "/".join(out)

func _bot(id: String, b: Dictionary, dt: float):
	var p = main.players.get(id)
	if p == null:
		return
	if p.state == "upgrading" and p.upgradePoints > 0:
		_send(id, "upgrade:" + ["arrow", "bow", "armor", "arrow"][randi() % 4])
		return
	if p.isDead or not camp.fighting:
		if b.pull > 0:
			b.pull = 0.0
			_send(id, "bow:0.1,0")
		_send(id, "move:0,0")
		return
	var pos: Vector2 = p.global_position
	# nearest threat
	var near = null
	var nd := INF
	for e in camp.enemies:
		if is_instance_valid(e) and not e.dead and e.spawn_t <= 0:
			var d: float = e.global_position.distance_to(pos)
			if e.kind == "shaman":
				d *= 0.6 # priority
			if d < nd:
				nd = d
				near = e
	var mv := Vector2.ZERO
	# dodge danger zones
	for c in main.get_children():
		if c.get_script() == camp.TELEGRAPH and c.mode == "circle" and c.color.g < 0.9:
			var off: Vector2 = pos - c.global_position
			if off.length() < c.radius + 40:
				mv += off.normalized() * 3.0 if off.length() > 1 else Vector2.RIGHT
		elif c.get_script() == camp.TELEGRAPH and c.mode == "line":
			var local: Vector2 = (pos - c.global_position).rotated(-c.rotation)
			if local.x > -50 and local.x < c.length and absf(local.y) < c.width / 2 + 60:
				mv += Vector2(0, signf(local.y) if local.y != 0 else 1.0).rotated(c.rotation) * 3.0
	# revive friends
	var tomb = null
	for tid in camp.tombs:
		tomb = camp.tombs[tid]
	b.st -= dt
	if b.st <= 0:
		b.st = randf_range(1.0, 2.5)
		b.strafe = -b.strafe
	if near != null:
		var to: Vector2 = near.global_position - pos
		var d := to.length()
		var dir := to / maxf(d, 1.0)
		var keep := 300.0 if near.kind in ["wolf", "bomber", "brute", "fenrir", "grakk"] else 380.0
		if tomb != null and nd > 200:
			mv += (tomb.global_position - pos).normalized() * 1.5
		elif d < keep:
			mv += -dir + dir.orthogonal() * b.strafe * 0.7
		elif d > keep + 150:
			mv += dir
		else:
			mv += dir.orthogonal() * b.strafe
		# stay off the walls
		mv += (Vector2(960, 540) - pos) / 900.0
		var lead: Vector2 = near.velocity * (d / 800.0) * skill
		var jitter := (1.0 - skill) * 0.25
		b.aim = (to + lead).normalized().rotated(randf_range(-jitter, jitter))
		b.pull += dt
		_send(id, "bow:%f,%f" % [-b.aim.x * 16, -b.aim.y * 16])
		var need: float = p.get_node("Bow").draw_time + (0.12 if d < 420 else 0.6)
		if near.shield_up: # hold a long draw to break the shield
			need = p.get_node("Bow").draw_time + p.get_node("Bow").charge_time * 0.5
		if b.pull >= need:
			b.pull = 0.0
			_send(id, "bow:0.1,0")
	elif tomb != null:
		mv += (tomb.global_position - pos).normalized()
	mv = mv.normalized() if mv.length() > 0.1 else Vector2.ZERO
	_send(id, "move:%f,%f" % [mv.x * 16, mv.y * 16])
