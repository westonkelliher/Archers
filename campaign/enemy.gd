extends CharacterBody2D
# Campaign enemy. One script; behaviour is picked by `kind`:
#   wolf   - fast melee, lunges
#   archer - keeps its distance, telegraphs a shot
#   bomber - runs at you and blows up (also when shot: chain reactions)
#   brute  - slow, shield blocks arrows from the front; open while attacking
#   shaman - hides at the back, heals and summons
# Bosses extend this (boss.gd). Everything talks to the director via `camp`.

const ARENA := Rect2(95, 95, 1730, 890)
const STATS := {
	"wolf": {"hp": 45, "speed": 250, "dmg": 16, "radius": 24},
	"archer": {"hp": 40, "speed": 165, "dmg": 14, "radius": 22},
	"bomber": {"hp": 30, "speed": 205, "dmg": 34, "radius": 24},
	"brute": {"hp": 160, "speed": 100, "dmg": 28, "radius": 30},
	"shaman": {"hp": 65, "speed": 150, "dmg": 0, "radius": 22},
}
const SKIN := Color(0.47, 0.68, 0.33)
const BREAK_SPEED := 1050.0 # px/s; about a 40% charge on the starting bow

const TEX_WOLF := preload("res://images/wolf.png")
const TEX_BODY := preload("res://images/body_no_shadow.png")
const TEX_HEAD := preload("res://images/Head.png")
const TEX_SHADOW := preload("res://images/barrel shadow.png")
const TEX_BARREL := preload("res://images/barrelLight.png")
const TEX_BARREL_TOP := preload("res://images/barrelTop.png")
const EYES := preload("res://eyes.tscn")
const BOW := preload("res://bow.tscn")

class HpBar extends Node2D:
	var frac := 1.0
	var w := 44.0
	func _draw():
		draw_rect(Rect2(-w / 2 - 1, -1, w + 2, 7), Color(0, 0, 0, 0.75))
		draw_rect(Rect2(-w / 2, 0, w * frac, 5), Color(0.9, 0.2, 0.15))

var kind := "wolf"
var camp
var elite := false
var is_boss := false
var prefer_cart := false
var hp_mult := 1.0

var hp := 1.0
var max_hp := 1.0
var speed := 100.0
var dmg := 10.0
var radius := 24.0
var size := 1.0
var knock_resist := 0.0
var facing := 0.0
var dead := false
var invuln := false
var shield_up := false
var spawn_t := 0.7
var stun_t := 0.0
var knock := Vector2.ZERO
var target = null
var retarget_t := 0.0
var state := "move"
var state_t := 0.0
var cd := 0.0
var strafe := 1.0
var strafe_t := 0.0
var aim_dir := Vector2.RIGHT
var hit_done := false
var casts := 0
var last_hit_by := ""

var vis: Node2D
var sprite: CanvasItem
var bow = null
var eyes = null
var shield: Node2D = null
var hpbar: HpBar
var _flash_tween: Tween
var _block_msg_at := -1000

################################################################################
# setup

func _ready():
	add_to_group("camp_enemy")
	collision_layer = 32
	collision_mask = 1 | 16
	_stats()
	if elite:
		size *= 1.3
		max_hp *= 2.4
		dmg *= 1.3
	max_hp *= hp_mult
	hp = max_hp
	radius *= size
	strafe = 1.0 if randf() < 0.5 else -1.0
	cd = randf_range(0.6, 1.6)

	var col := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = radius
	col.shape = circle
	add_child(col)

	vis = Node2D.new()
	add_child(vis)
	_build()
	vis.scale = Vector2.ONE * size * 0.05
	if elite:
		vis.modulate = Color(1.0, 0.86, 0.5)

	var hit := Area2D.new()
	hit.collision_layer = 8
	hit.collision_mask = 4
	var hs := CollisionShape2D.new()
	hs.shape = _hit_shape()
	hs.position = _hit_offset()
	hit.add_child(hs)
	add_child(hit)
	hit.body_entered.connect(_on_hit)

	hpbar = HpBar.new()
	hpbar.w = 44.0 * size
	hpbar.position = Vector2(0, 30 * size)
	hpbar.visible = false
	hpbar.z_index = 3
	add_child(hpbar)

func _stats():
	var s: Dictionary = STATS[kind]
	max_hp = s.hp
	speed = s.speed * randf_range(0.93, 1.07)
	dmg = s.dmg
	radius = s.radius
	if kind == "brute":
		size = 1.35

func _humanoid() -> bool:
	return kind in ["archer", "brute", "shaman"]

func _hit_shape() -> Shape2D:
	if _humanoid():
		var cap := CapsuleShape2D.new()
		cap.radius = 20.0 * size
		cap.height = 74.0 * size
		return cap
	var c := CircleShape2D.new()
	c.radius = radius * 1.15
	return c

func _hit_offset() -> Vector2:
	return Vector2(0, -17 * size) if _humanoid() else Vector2.ZERO

func _build():
	match kind:
		"wolf":
			_build_wolf(Color.WHITE, 0.5)
		"archer":
			_build_humanoid(Color(0.55, 0.2, 0.2), "None", "Bow_I")
		"brute":
			_build_humanoid(Color(0.35, 0.22, 0.2), "Heavy_Armor_II", "")
			_build_shield()
		"shaman":
			_build_humanoid(Color(0.45, 0.2, 0.6), "Light_Armor_I", "")
			_build_staff()
		"bomber":
			_build_bomber()

func _add_shadow(scale_mul := 1.0):
	var sh := Sprite2D.new()
	sh.texture = TEX_SHADOW
	sh.position = Vector2(0, 7)
	sh.scale = Vector2(0.069, 0.052) * scale_mul
	sh.z_index = -5
	vis.add_child(sh)

func _build_wolf(tint: Color, base_scale: float):
	var holder := Node2D.new()
	holder.name = "Turn"
	vis.add_child(holder)
	var spr := Sprite2D.new()
	spr.texture = TEX_WOLF
	spr.rotation = -PI / 2
	spr.scale = Vector2(0.3, 0.3) * (base_scale / 0.5)
	spr.modulate = tint
	holder.add_child(spr)
	sprite = spr

func _build_humanoid(body_col: Color, armor: String, bow_name: String, skin := SKIN):
	_add_shadow()
	var body := Sprite2D.new()
	body.texture = TEX_BODY
	body.position = Vector2(0, -1)
	body.scale = Vector2(0.07, 0.0675)
	body.modulate = body_col
	vis.add_child(body)
	if bow_name != "":
		bow = BOW.instantiate()
		bow.position = Vector2(0, -9)
		vis.add_child(bow)
		bow.set_graphic(bow_name)
		bow.set_arrow_graphic("Arrow_I")
		bow.draw_time = 0.35
	if armor != "None":
		var arm := Sprite2D.new()
		arm.texture = load("res://images/equipment/" + armor + ".png")
		arm.position = Vector2(0, -15)
		arm.scale = Vector2(0.133, 0.133)
		vis.add_child(arm)
	var head := Sprite2D.new()
	head.texture = TEX_HEAD
	head.position = Vector2(0, -34)
	head.scale = Vector2(0.07, 0.07)
	head.modulate = skin
	vis.add_child(head)
	eyes = EYES.instantiate()
	eyes.position = Vector2(0, -36)
	eyes.eyes_radius = 15.0
	vis.add_child(eyes)
	sprite = body

func _build_shield():
	shield = Node2D.new()
	shield.position = Vector2(0, -12)
	vis.add_child(shield)
	var pts := PackedVector2Array()
	for i in 9:
		var a := -1.0 + 2.0 * i / 8.0
		pts.append(Vector2(cos(a), sin(a)) * 40.0)
	for i in 9:
		var a := 1.0 - 2.0 * i / 8.0
		pts.append(Vector2(cos(a), sin(a)) * 31.0)
	var poly := Polygon2D.new()
	poly.polygon = pts
	poly.color = Color(0.62, 0.66, 0.74)
	shield.add_child(poly)
	var line := Line2D.new()
	line.points = pts
	line.closed = true
	line.width = 2.5
	line.default_color = Color(0.1, 0.1, 0.12)
	shield.add_child(line)
	shield.z_index = 2

func _build_staff():
	var staff := Line2D.new()
	staff.points = PackedVector2Array([Vector2(20, 8), Vector2(24, -52)])
	staff.width = 4.0
	staff.default_color = Color(0.35, 0.22, 0.1)
	vis.add_child(staff)
	var orb := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 12:
		pts.append(Vector2(24, -56) + Vector2.from_angle(TAU * i / 12.0) * 8.0)
	orb.polygon = pts
	orb.color = Color(0.4, 1.0, 0.5)
	orb.name = "Orb"
	vis.add_child(orb)

func _disc(center: Vector2, r: Vector2, color: Color) -> Polygon2D:
	var poly := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 14:
		pts.append(center + Vector2.from_angle(TAU * i / 14.0) * r)
	poly.polygon = pts
	poly.color = color
	return poly

func _build_bomber():
	_add_shadow(1.1)
	for x in [-11.0, 11.0]: # little feet
		vis.add_child(_disc(Vector2(x, 20), Vector2(8, 5), Color(0.2, 0.12, 0.08)))
	var tint := Color(1.0, 0.42, 0.36)
	var b := Sprite2D.new()
	b.texture = TEX_BARREL
	b.scale = Vector2(0.075, 0.075)
	b.position = Vector2(0, -10)
	b.modulate = tint
	vis.add_child(b)
	var top := Sprite2D.new()
	top.texture = TEX_BARREL_TOP
	top.scale = Vector2(0.075, 0.075)
	top.position = Vector2(0, -10)
	top.modulate = tint
	vis.add_child(top)
	for x in [-9.0, 9.0]: # angry eyes
		vis.add_child(_disc(Vector2(x, -8), Vector2(6.5, 7.5), Color.WHITE))
		vis.add_child(_disc(Vector2(x * 0.8, -6), Vector2(3, 3.5), Color.BLACK))
		var brow := Line2D.new()
		brow.points = PackedVector2Array([Vector2(x * 1.9, -19), Vector2(x * 0.2, -13)])
		brow.width = 3.0
		brow.default_color = Color.BLACK
		vis.add_child(brow)
	var fuse := _disc(Vector2.ZERO, Vector2(6, 6), Color(1.0, 0.8, 0.2))
	fuse.position = Vector2(0, -46)
	fuse.name = "Fuse"
	vis.add_child(fuse)
	sprite = b

################################################################################
# damage

func _on_hit(body):
	if dead or spawn_t > 0 or not (body is Arrow):
		return
	var origin := str(body.originPlayer)
	if origin.begins_with("enemy"):
		return
	var dir: Vector2 = body.linear_velocity.normalized()
	var arrow_speed: float = body.linear_velocity.length()
	body.hitEntity()
	if not invuln and _blocks(dir) and arrow_speed >= BREAK_SPEED:
		# a well-drawn shot smashes the shield aside (so a lone archer has an answer)
		camp.float_text("shield broken!", global_position + Vector2(0, -60 * size), Color(1.0, 0.9, 0.4))
		camp.sfx("thump", global_position)
		camp.shake(5.0)
		_shield_break()
		return
	if invuln or _blocks(dir):
		var now := Time.get_ticks_msec()
		if now - _block_msg_at > 500:
			_block_msg_at = now
			camp.float_text("blocked", global_position + Vector2(0, -60 * size), Color(0.8, 0.85, 1.0))
		camp.sfx("clank", global_position)
		return
	take_damage(body.damage, origin, dir)

func _blocks(dir: Vector2) -> bool:
	return shield_up and Vector2.from_angle(facing).dot(-dir) > 0.45

func take_damage(amount: float, by := "", dir := Vector2.ZERO, explosion := false):
	if dead or spawn_t > 0 or invuln:
		return
	hp -= amount
	if by != "":
		last_hit_by = by
	camp.note_damage(by, minf(amount, hp + amount))
	Autoloader.damageNumbers(int(amount), global_position + Vector2(0, -50 * size))
	knock += dir * 260.0 * (1.0 - knock_resist)
	hpbar.visible = not is_boss
	hpbar.frac = clampf(hp / max_hp, 0.0, 1.0)
	hpbar.queue_redraw()
	_flash()
	_on_damaged(amount, explosion)
	if hp <= 0:
		die()
	else:
		camp.sfx("wolf_hurt" if kind == "wolf" else "hit", global_position)

func _on_damaged(_amount: float, _explosion: bool):
	pass

func _shield_break():
	shield_up = false
	vis.position = Vector2.ZERO
	_set_state("broken")

func heal(amount: float):
	if dead:
		return
	var before := hp
	hp = minf(max_hp, hp + amount)
	if hp - before >= 1.0:
		Autoloader.damageNumbers(int(hp - before), global_position + Vector2(0, -50 * size), "health")
	hpbar.frac = clampf(hp / max_hp, 0.0, 1.0)
	hpbar.queue_redraw()

func _flash():
	if _flash_tween != null:
		_flash_tween.kill()
	var base := Color(1.0, 0.86, 0.5) if elite else Color.WHITE
	vis.modulate = Color(1.0, 0.25, 0.25)
	_flash_tween = create_tween()
	_flash_tween.tween_property(vis, "modulate", base, 0.18)

func die():
	if dead:
		return
	dead = true
	camp.on_enemy_died(self)
	camp.poof(global_position, _poof_color())
	if kind == "bomber":
		camp.explode(global_position, 135.0, dmg, 70.0, last_hit_by)
	else:
		camp.sfx("wolf_death" if kind == "wolf" else "die", global_position)
	_on_death()
	queue_free()

func _on_death():
	pass

func _poof_color() -> Color:
	match kind:
		"wolf":
			return Color(0.6, 0.6, 0.65)
		"bomber":
			return Color(1.0, 0.6, 0.2)
		"shaman":
			return Color(0.6, 0.3, 0.8)
	return Color(0.5, 0.7, 0.35)

func clean():
	queue_free()

################################################################################
# brain

func _tpos() -> Vector2:
	return target.global_position

func _valid(t) -> bool:
	return t != null and is_instance_valid(t) and not t.isDead

func _retarget():
	target = null
	if prefer_cart and _valid(camp.cart):
		target = camp.cart
		return
	var best := INF
	for p in camp.living_players():
		var d := global_position.distance_squared_to(p.global_position)
		if d < best:
			best = d
			target = p
	if target == null and _valid(camp.cart):
		target = camp.cart

func _reach() -> float:
	return camp.target_radius(target)

func _physics_process(delta):
	if dead:
		return
	if spawn_t > 0:
		spawn_t -= delta
		var k := clampf(1.0 - spawn_t / 0.7, 0.05, 1.0)
		vis.scale = Vector2.ONE * size * k
		return
	vis.scale = Vector2.ONE * size
	cd -= delta
	state_t += delta
	retarget_t -= delta
	if retarget_t <= 0 or not _valid(target):
		retarget_t = 0.5
		_retarget()
	var want := Vector2.ZERO
	if stun_t > 0:
		stun_t -= delta
	elif target != null:
		want = _think(delta)
	velocity = want + knock + _separation()
	knock = knock.move_toward(Vector2.ZERO, 900.0 * delta)
	move_and_slide()
	global_position = global_position.clamp(ARENA.position, ARENA.end)
	_pose()

func _separation() -> Vector2:
	var push := Vector2.ZERO
	for e in camp.enemies:
		if e == self or not is_instance_valid(e):
			continue
		var off: Vector2 = global_position - e.global_position
		var d := off.length()
		var min_d: float = radius + e.radius + 8.0
		if d < min_d and d > 0.01:
			push += off / d * (min_d - d) * 6.0
	return push.limit_length(220.0)

func _pose():
	if eyes != null:
		eyes.set_direction(facing)
	if bow != null:
		bow.rotation = facing
	if shield != null:
		shield.rotation = facing
		shield.modulate.a = 1.0 if shield_up else 0.35
	var turn = vis.get_node_or_null("Turn")
	if turn != null:
		turn.rotation = facing

func _think(delta: float) -> Vector2:
	match kind:
		"wolf":
			return _think_wolf(delta)
		"archer":
			return _think_archer(delta)
		"bomber":
			return _think_bomber(delta)
		"brute":
			return _think_brute(delta)
		"shaman":
			return _think_shaman(delta)
	return Vector2.ZERO

func _set_state(s: String):
	state = s
	state_t = 0.0

func _think_wolf(delta: float) -> Vector2:
	var to := _tpos() - global_position
	var d := to.length()
	var dir := to / maxf(d, 0.01)
	match state:
		"windup":
			vis.position = -aim_dir * 8.0 * minf(state_t / 0.28, 1.0)
			if state_t > 0.28:
				_set_state("lunge")
				hit_done = false
				camp.sfx("growl", global_position)
			return Vector2.ZERO
		"lunge":
			vis.position = Vector2.ZERO
			if not hit_done and d < 46.0 + _reach():
				hit_done = true
				camp.hurt(target, dmg, aim_dir * 420.0)
			if state_t > 0.22:
				_set_state("move")
				cd = 1.0
			return aim_dir * 640.0
	facing = lerp_angle(facing, dir.angle(), minf(1.0, 10.0 * delta))
	if d < 78.0 + _reach() and cd <= 0:
		aim_dir = dir
		_set_state("windup")
		return Vector2.ZERO
	if d < 60.0 + _reach():
		return dir.orthogonal() * strafe * speed * 0.5 # circle while the bite recharges
	return dir * speed

func _think_archer(delta: float) -> Vector2:
	var to := _tpos() - global_position
	var d := to.length()
	var dir := to / maxf(d, 0.01)
	strafe_t -= delta
	if strafe_t <= 0:
		strafe_t = randf_range(1.2, 2.8)
		strafe = -strafe if randf() < 0.6 else strafe
	var mv := dir.orthogonal() * strafe * 0.6
	if d > 450.0:
		mv = dir
	elif d < 290.0:
		mv = -dir + dir.orthogonal() * strafe * 0.4
	if state == "draw":
		var lead := Vector2.ZERO
		if target is CharacterBody2D:
			lead = target.velocity * (d / 660.0) * 0.5
		facing = lerp_angle(facing, (to + lead).angle(), minf(1.0, 8.0 * delta))
		if state_t >= 0.8:
			var n := 3 if elite else 1
			for i in n:
				var off := (i - (n - 1) / 2.0) * 0.2 + randf_range(-0.06, 0.06)
				camp.enemy_arrow(global_position + Vector2(0, -9 * size), facing + off, 22.0, 12.0, dmg)
			bow.release(true)
			camp.sfx("shoot", global_position)
			cd = randf_range(2.1, 3.1)
			_set_state("move")
		return mv.normalized() * speed * 0.25
	facing = lerp_angle(facing, dir.angle(), minf(1.0, 8.0 * delta))
	if cd <= 0 and d < 520.0:
		_set_state("draw")
		bow.pull_back(true)
	return mv.normalized() * speed

func _think_bomber(delta: float) -> Vector2:
	var to := _tpos() - global_position
	var d := to.length()
	var dir := to / maxf(d, 0.01)
	facing = dir.angle()
	var fuse = vis.get_node("Fuse")
	if state == "fuse":
		var on := int(state_t * 20.0) % 2 == 0
		sprite.modulate = Color(1.0, 0.1, 0.1) if on else Color(1.0, 0.95, 0.85)
		fuse.scale = Vector2.ONE * 2.0
		if state_t > 0.5:
			die()
		return Vector2.ZERO
	fuse.scale = Vector2.ONE * (0.8 + 0.4 * absf(sin(state_t * 14.0)))
	if d < 66.0 + _reach():
		_set_state("fuse")
		camp.sfx("fuse", global_position)
		return Vector2.ZERO
	return dir * speed

func _think_brute(delta: float) -> Vector2:
	var to := _tpos() - global_position
	var d := to.length()
	var dir := to / maxf(d, 0.01)
	match state:
		"windup":
			shield_up = false
			vis.position = Vector2(0, -10.0 * minf(state_t / 0.65, 1.0))
			if state_t > 0.65:
				vis.position = Vector2.ZERO
				_slam(112.0 * size / 1.35)
				_set_state("recover")
			return Vector2.ZERO
		"recover":
			shield_up = false
			if state_t > 1.3:
				_set_state("move")
			return Vector2.ZERO
		"broken":
			shield_up = false
			if state_t > 2.2:
				_set_state("move")
			return Vector2.ZERO
	shield_up = true
	facing = rotate_toward(facing, dir.angle(), 1.5 * delta)
	if d < 84.0 * size / 1.35 + _reach():
		_set_state("windup")
		camp.telegraph("circle", global_position, {"radius": 112.0 * size / 1.35, "duration": 0.65})
		return Vector2.ZERO
	return dir * speed

func _slam(r: float):
	camp.shake(7.0)
	camp.sfx("thump", global_position)
	camp.telegraph("blast", global_position, {"radius": r, "duration": 0.3})
	for p in camp.living_players():
		var off: Vector2 = p.global_position - global_position
		if off.length() < r:
			camp.hurt(p, dmg, off.normalized() * 600.0)
	if _valid(camp.cart) and camp.cart.global_position.distance_to(global_position) < r + camp.cart.radius:
		camp.hurt(camp.cart, dmg, Vector2.ZERO)

func _think_shaman(delta: float) -> Vector2:
	var to := _tpos() - global_position
	var d := to.length()
	var dir := to / maxf(d, 0.01)
	facing = dir.angle()
	var orb = vis.get_node("Orb")
	if state == "cast":
		orb.scale = Vector2.ONE * (1.0 + 0.6 * sin(state_t * 18.0))
		if state_t > 1.1:
			orb.scale = Vector2.ONE
			casts += 1
			for e in camp.enemies:
				if e != self and is_instance_valid(e) and not e.dead \
						and e.global_position.distance_to(global_position) < 300.0:
					e.heal(e.max_hp * (0.03 if e.is_boss else 0.25))
			camp.sfx("heal", global_position)
			if casts % 2 == 0:
				camp.spawn_group({"wolf": 1 if not elite else 2}, global_position, false)
			cd = 6.5
			_set_state("move")
		return Vector2.ZERO
	if cd <= 0:
		_set_state("cast")
		camp.telegraph("circle", global_position, {"radius": 300.0, "duration": 1.1, "color": Color(0.3, 1.0, 0.45)})
		return Vector2.ZERO
	if d < 380.0:
		return (-dir + dir.orthogonal() * strafe * 0.5).normalized() * speed
	return dir.orthogonal() * strafe * speed * 0.3
