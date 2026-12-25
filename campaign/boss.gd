extends "res://campaign/enemy.gd"
# Campaign bosses (kind):
#   fenrir - giant wolf: telegraphed charges, bites, howls for the pack
#   grakk  - siege captain: huge shield, lobs bombs (open while throwing), slams
#   king   - the Hollow King: arrow fans, arrow rain, blinks, spiral volleys

# hp = base, scaled by party size - but never less than `secs` seconds of the
# party's actual firepower (campaign.gd sets min_hp).
const BOSS_STATS := {
	"fenrir": {"hp": 750, "speed": 150, "dmg": 26, "radius": 46, "size": 2.3, "secs": 50, "name": "Fenrir, the Alpha"},
	"grakk": {"hp": 1100, "speed": 82, "dmg": 32, "radius": 44, "size": 2.0, "secs": 100, "name": "Grakk, the Siege Captain"},
	"king": {"hp": 1500, "speed": 150, "dmg": 15, "radius": 34, "size": 1.8, "secs": 110, "name": "The Hollow King"},
}
const TEX_CROWN := preload("res://images/crown.png")

var boss_name := ""
var min_hp := 0.0
var phase := 1
var charges_left := 0
var hit_players := []
var lane = null
var attack_i := 0
var rings_left := 0
var ring_rot := 0.0
var tossed := false

func _stats():
	var s: Dictionary = BOSS_STATS[kind]
	is_boss = true
	knock_resist = 0.95
	max_hp = s.hp
	speed = s.speed
	dmg = s.dmg
	radius = s.radius / s.size # enemy.gd multiplies by size
	size = s.size
	boss_name = s.name
	spawn_t = 1.2
	if min_hp > 0:
		max_hp = maxf(max_hp, min_hp / maxf(hp_mult, 0.01)) # enemy.gd multiplies by hp_mult next

func _humanoid() -> bool:
	return kind != "fenrir"

func _build():
	match kind:
		"fenrir":
			_build_wolf(Color(0.72, 0.74, 0.9), 0.5)
		"grakk":
			_build_humanoid(Color(0.4, 0.12, 0.1), "Heavy_Armor_V", "")
			_build_shield()
		"king":
			_build_humanoid(Color(0.16, 0.12, 0.25), "Armor_IV", "Longbow_V", Color(0.72, 0.78, 0.86))
			var crown := Sprite2D.new()
			crown.texture = TEX_CROWN
			crown.position = Vector2(0, -58)
			crown.scale = Vector2(0.115, 0.07)
			vis.add_child(crown)

func _poof_color() -> Color:
	return Color(1.0, 0.85, 0.4)

func _frac() -> float:
	return hp / max_hp

func _on_damaged(_amount: float, explosion: bool):
	if kind == "grakk" and explosion and state != "stagger":
		_set_state("stagger")
		camp.float_text("staggered!", global_position + Vector2(0, -90), Color(1.0, 0.9, 0.4))

func _shield_break():
	shield_up = false
	vis.position = Vector2.ZERO
	_set_state("stagger")

func _on_death():
	if lane != null and is_instance_valid(lane):
		lane.queue_free()
	camp.shake(18.0)
	for i in 6:
		camp.poof(global_position + Vector2(randf_range(-70, 70), randf_range(-70, 70)), _poof_color())

func _think(delta: float) -> Vector2:
	var want_phase := 1 if _frac() > 0.66 else (2 if _frac() > 0.33 else 3)
	if want_phase > phase and state in ["move", "pant", "recover", "stagger"]:
		phase = want_phase
		_phase_change()
	match kind:
		"fenrir":
			return _think_fenrir(delta)
		"grakk":
			return _think_grakk(delta)
		"king":
			return _think_king(delta)
	return Vector2.ZERO

func _phase_change():
	_set_state("roar")
	invuln = true
	camp.shake(12.0)
	camp.sfx("growl" if kind == "fenrir" else "horn", global_position)
	var n: int = camp.n_players()
	match kind:
		"fenrir":
			camp.float_text("AWOOOO!", global_position + Vector2(0, -110), Color(0.8, 0.85, 1.0))
			camp.spawn_group({"wolf": 1 + n})
		"grakk":
			camp.float_text("To me, you maggots!", global_position + Vector2(0, -120), Color(1.0, 0.6, 0.4))
			camp.spawn_group({"bomber": 1 + n, "archer": 1} if phase == 2 else {"bomber": 2 + n, "archer": 2})
		"king":
			if phase == 2:
				camp.float_text("Kneel.", global_position + Vector2(0, -120), Color(0.8, 0.7, 1.0))
				camp.spawn_group({"archer": 2, "wolf": 1 + n})
			else:
				camp.float_text("Then burn with me!", global_position + Vector2(0, -120), Color(1.0, 0.5, 0.5))
				camp.spawn_group({"brute": 1, "bomber": 1 + n, "shaman": 1})

func _roaring() -> bool:
	if state != "roar":
		return false
	vis.position = Vector2(randf_range(-3, 3), randf_range(-3, 3))
	if state_t > 1.4:
		vis.position = Vector2.ZERO
		invuln = false
		_set_state("move")
		cd = 1.0
	return true

################################################################################
# Fenrir

func _think_fenrir(delta: float) -> Vector2:
	if _roaring():
		return Vector2.ZERO
	var to := _tpos() - global_position
	var d := to.length()
	var dir := to / maxf(d, 0.01)
	var aim_time := 0.9 if phase < 3 else 0.6
	match state:
		"aim":
			if state_t < aim_time * 0.55: # track for the first half, then commit
				aim_dir = dir
				facing = aim_dir.angle()
				if lane != null and is_instance_valid(lane):
					lane.rotation = facing
			vis.position = -aim_dir * 10.0 * minf(state_t / aim_time, 1.0)
			if state_t >= aim_time:
				vis.position = Vector2.ZERO
				hit_players = []
				_set_state("charge")
				camp.sfx("growl", global_position)
			return Vector2.ZERO
		"charge":
			for p in camp.living_players():
				if p not in hit_players and p.global_position.distance_to(global_position) < 78.0:
					hit_players.append(p)
					camp.hurt(p, dmg + 6.0, aim_dir.orthogonal() * 700.0 * (1.0 if randf() < 0.5 else -1.0))
			var wall := not ARENA.grow(-6.0).has_point(global_position)
			if state_t > 0.85 or (wall and state_t > 0.12):
				if wall:
					camp.shake(9.0)
					camp.sfx("thump", global_position)
				charges_left -= 1
				if charges_left > 0:
					_begin_aim()
				else:
					_set_state("pant")
			return aim_dir * 1150.0
		"pant":
			vis.position = Vector2(0, 2.0 * sin(state_t * 12.0))
			if state_t > (1.5 if phase < 3 else 1.1):
				vis.position = Vector2.ZERO
				_set_state("move")
				cd = 2.4 if phase == 1 else 1.7
			return Vector2.ZERO
		"bite":
			if state_t > 0.45:
				_slam(125.0)
				_set_state("move")
				cd = maxf(cd, 0.8)
			return Vector2.ZERO
	facing = lerp_angle(facing, dir.angle(), minf(1.0, 6.0 * delta))
	if cd <= 0 and d > 200.0:
		charges_left = 1 if phase < 3 else 2
		_begin_aim()
		return Vector2.ZERO
	if d < 105.0:
		_set_state("bite")
		camp.telegraph("circle", global_position, {"radius": 125.0, "duration": 0.45})
		return Vector2.ZERO
	return dir * speed

func _begin_aim():
	_set_state("aim")
	lane = camp.telegraph("line", global_position, {
		"length": 1000.0, "width": 120.0, "duration": 0.9 if phase < 3 else 0.6})

################################################################################
# Grakk

func _think_grakk(delta: float) -> Vector2:
	if _roaring():
		shield_up = false
		return Vector2.ZERO
	var to := _tpos() - global_position
	var d := to.length()
	var dir := to / maxf(d, 0.01)
	match state:
		"stagger":
			shield_up = false
			vis.rotation = 0.12 * sin(state_t * 20.0)
			if state_t > 1.8:
				vis.rotation = 0.0
				_set_state("move")
			return Vector2.ZERO
		"windup":
			shield_up = false
			vis.position = Vector2(0, -14.0 * minf(state_t / 0.75, 1.0))
			if state_t > 0.75:
				vis.position = Vector2.ZERO
				_slam(175.0)
				_set_state("recover")
			return Vector2.ZERO
		"recover":
			shield_up = false
			if state_t > 1.5:
				_set_state("move")
			return Vector2.ZERO
		"toss":
			shield_up = false
			if not tossed and state_t > 0.45:
				tossed = true
				camp.sfx("shoot", global_position)
				for p in camp.living_players():
					var lead: Vector2 = p.velocity * 0.7
					camp.bomb_at(p.global_position + lead, 1.25, 125.0, 30.0)
				for i in phase:
					camp.bomb_at(camp.random_point(), 1.25 + 0.2 * i, 125.0, 30.0)
			if state_t > 1.7:
				_set_state("move")
				cd = 5.0 if phase == 1 else 3.8
			return Vector2.ZERO
	shield_up = true
	facing = rotate_toward(facing, dir.angle(), 1.15 * delta)
	if d < 135.0:
		_set_state("windup")
		camp.telegraph("circle", global_position, {"radius": 175.0, "duration": 0.75})
		return Vector2.ZERO
	if cd <= 0:
		tossed = false
		_set_state("toss")
		return Vector2.ZERO
	return dir * speed

################################################################################
# The Hollow King

func _think_king(delta: float) -> Vector2:
	if _roaring():
		return Vector2.ZERO
	var to := _tpos() - global_position
	var d := to.length()
	var dir := to / maxf(d, 0.01)
	match state:
		"fan":
			facing = lerp_angle(facing, dir.angle(), minf(1.0, 6.0 * delta))
			if state_t >= 0.75:
				var n := 3 + 2 * phase
				for i in n:
					var off := (i - (n - 1) / 2.0) * 0.17
					camp.enemy_arrow(global_position + Vector2(0, -16), facing + off, 21.0, 20.0, dmg)
				bow.release(true)
				camp.sfx("shoot", global_position)
				_end_attack()
			return Vector2.ZERO
		"rain":
			vis.position = Vector2(0, -8.0 * sin(minf(state_t, 1.0) * PI))
			if state_t >= 1.0:
				vis.position = Vector2.ZERO
				for p in camp.living_players():
					camp.arrow_rain(p.global_position + p.velocity * 0.4, 95.0, 1.2, 24.0)
				for i in 2 + 2 * phase:
					camp.arrow_rain(camp.random_point(), 95.0, 1.2 + 0.15 * i, 24.0)
				bow.release(true)
				_end_attack()
			return Vector2.ZERO
		"spiral":
			if state_t >= 0.55:
				state_t = 0.0
				for i in 12:
					camp.enemy_arrow(global_position + Vector2(0, -16), ring_rot + TAU * i / 12.0, 15.0, 22.0, dmg)
				camp.sfx("shoot", global_position)
				ring_rot += 0.26
				rings_left -= 1
				if rings_left <= 0:
					bow.release(true)
					_end_attack()
			return Vector2.ZERO
	facing = lerp_angle(facing, dir.angle(), minf(1.0, 6.0 * delta))
	if cd <= 0:
		_next_attack()
		return Vector2.ZERO
	strafe_t -= delta
	if strafe_t <= 0:
		strafe_t = randf_range(1.5, 3.0)
		strafe = -strafe
	var mv := dir.orthogonal() * strafe * 0.7
	if d > 560.0:
		mv = dir
	elif d < 330.0:
		mv = -dir + dir.orthogonal() * strafe * 0.5
	return mv.normalized() * speed

func _end_attack():
	_set_state("move")
	cd = [1.9, 1.5, 1.1][phase - 1]

func _next_attack():
	var cycle: Array = [["fan", "fan", "rain"], ["fan", "rain", "blink", "fan"], ["spiral", "rain", "blink", "fan"]][phase - 1]
	var a: String = cycle[attack_i % cycle.size()]
	attack_i += 1
	if a == "blink":
		camp.poof(global_position, Color(0.5, 0.3, 0.8))
		global_position = camp.random_point(520.0)
		camp.poof(global_position, Color(0.5, 0.3, 0.8))
		camp.sfx("blink", global_position)
		_retarget()
		a = "fan"
	if a == "spiral":
		rings_left = 4
		ring_rot = randf() * TAU
	bow.pull_back(true)
	_set_state(a)
