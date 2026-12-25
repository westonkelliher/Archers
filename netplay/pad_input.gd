extends Node
# Gamepads -> GameNite controlpad protocol strings, one player per pad.
# Built for GameCube controllers on a USB adapter (each port shows up as its
# own joypad), but works with any pad Godot/SDL can see.
#   Start / A ........ join
#   Control stick .... move (D-pad too)
#   C-stick .......... pull back to draw (shot goes the opposite way); let go to fire
#   R / Z / A ........ draw in the direction you face; let go to fire (a tap = quick shot)
#   upgrade phase .... stick up/down to choose, A to pick
# Event-driven (no polling of connected devices) so tests can inject
# InputEventJoypad* and so hot-plugging needs no bookkeeping.

signal message(cid, msg)

const DEAD := 0.25      # GC sticks rest a little off-centre
const FULL := 0.72      # ...and top out well short of 1.0
const AIM_ON := 0.55
const AIM_OFF := 0.35
const MOVE_MAG := 16.0  # protocol max joystick magnitude
const AIM_MAG := 16.0   # anything > 8 counts as pulling
const RESEND := 0.1     # s; re-send move so input dropped during hitstun recovers
const KINDS := ["arrow", "bow", "armor"]

class Pad:
	var dev := 0
	var cid := ""
	var axes := {}
	var buttons := {}
	var joined := false
	var last_move := Vector2.ZERO
	var resend_t := 0.0
	var pulling := false
	var stick_pull := false
	var aim := Vector2.RIGHT
	var sent_aim := Vector2.ZERO
	var menu := false
	var menu_latch := false
	var draw_block := false # draw buttons must be re-pressed after a menu pick
	var sel := 0

	func axis(a: int) -> float:
		return axes.get(a, 0.0)

	func down(b: int) -> bool:
		return buttons.get(b, false)

var pads := {} # device -> Pad

func _ready():
	Input.joy_connection_changed.connect(_on_joy_connection_changed)

func _pad(dev: int) -> Pad:
	if not pads.has(dev):
		var p := Pad.new()
		p.dev = dev
		p.cid = "pad-%d" % dev
		pads[dev] = p
	return pads[dev]

func joined_pads() -> Array:
	var out := []
	for dev in pads:
		if pads[dev].joined:
			out.append(pads[dev])
	return out

func player_of(pad: Pad):
	var main = Autoloader.mainScene
	if main == null or not is_instance_valid(main):
		return null
	return main.playersAll.get(pad.cid)

func _input(event):
	if event is InputEventJoypadMotion:
		_pad(event.device).axes[event.axis] = event.axis_value
	elif event is InputEventJoypadButton:
		var pad := _pad(event.device)
		pad.buttons[event.button_index] = event.pressed
		if event.pressed:
			_on_press(pad, event.button_index)

func _on_press(pad: Pad, button: int):
	if not pad.joined:
		if button == JOY_BUTTON_START or button == JOY_BUTTON_A:
			pad.joined = true
			pad.draw_block = true
			message.emit(pad.cid, "move:0,0")
			if Autoloader.net_mode != "client" and player_of(pad) == null:
				pad.joined = false # game in progress; try again later
		return
	if pad.menu:
		if button == JOY_BUTTON_DPAD_UP or button == JOY_BUTTON_DPAD_LEFT:
			pad.sel = posmod(pad.sel - 1, 3)
		elif button == JOY_BUTTON_DPAD_DOWN or button == JOY_BUTTON_DPAD_RIGHT:
			pad.sel = posmod(pad.sel + 1, 3)
		elif button == JOY_BUTTON_A:
			pad.draw_block = true
			message.emit(pad.cid, "upgrade:" + KINDS[pad.sel])

func _on_joy_connection_changed(dev: int, connected: bool):
	if connected or not pads.has(dev):
		return
	var pad: Pad = pads[dev]
	pad.axes.clear()
	pad.buttons.clear()

static func shape(v: Vector2) -> Vector2:
	var m := v.length()
	if m < DEAD:
		return Vector2.ZERO
	return v / m * clampf((m - DEAD) / (FULL - DEAD), 0.0, 1.0)

func _physics_process(delta):
	for dev in pads:
		var pad: Pad = pads[dev]
		if pad.joined:
			_tick(pad, delta)

func _tick(pad: Pad, delta: float):
	var player = player_of(pad)
	var left := Vector2(pad.axis(JOY_AXIS_LEFT_X), pad.axis(JOY_AXIS_LEFT_Y))
	var dpad := Vector2(
		float(pad.down(JOY_BUTTON_DPAD_RIGHT)) - float(pad.down(JOY_BUTTON_DPAD_LEFT)),
		float(pad.down(JOY_BUTTON_DPAD_DOWN)) - float(pad.down(JOY_BUTTON_DPAD_UP)))
	var mv := shape(left)
	if dpad != Vector2.ZERO:
		mv = dpad.normalized()

	var want_menu: bool = player != null and player.state == "upgrading" and player.upgradePoints > 0
	if want_menu != pad.menu:
		pad.menu = want_menu
		pad.sel = 0
		pad.menu_latch = true
	if pad.menu:
		_release(pad)
		_send_move(pad, Vector2.ZERO, delta)
		var nav := left.y if absf(left.y) > absf(left.x) else left.x # list is vertical; sideways works too
		if absf(nav) < 0.3:
			pad.menu_latch = false
		elif not pad.menu_latch and absf(nav) > 0.55:
			pad.menu_latch = true
			pad.sel = posmod(pad.sel + (1 if nav > 0 else -1), 3)
		return

	_send_move(pad, mv, delta)

	var draw_held: bool = pad.axis(JOY_AXIS_TRIGGER_RIGHT) > 0.5 \
		or pad.down(JOY_BUTTON_RIGHT_SHOULDER) or pad.down(JOY_BUTTON_A)
	if not draw_held:
		pad.draw_block = false
	elif pad.draw_block:
		draw_held = false

	var right := Vector2(pad.axis(JOY_AXIS_RIGHT_X), pad.axis(JOY_AXIS_RIGHT_Y))
	var r := right.length()
	if r > AIM_ON:
		pad.stick_pull = true
		pad.aim = -right / r # pull the stick back like a bowstring; the shot goes the other way
	elif r < AIM_OFF:
		pad.stick_pull = false
	if not pad.stick_pull and draw_held and mv != Vector2.ZERO:
		pad.aim = mv.normalized()

	if pad.stick_pull or draw_held:
		if not pad.pulling or pad.aim.distance_to(pad.sent_aim) > 0.01:
			pad.pulling = true
			pad.sent_aim = pad.aim
			var v := -pad.aim * AIM_MAG # protocol vector is the pull-back; shot goes opposite
			message.emit(pad.cid, "bow:%f,%f" % [v.x, v.y])
	elif pad.pulling:
		# A quick tap still shoots: hold the draw until the bow can fire, then let go.
		var bow = player.get_node("Bow") if player != null else null
		if bow == null or not bow.is_pulling or bow.charge_amount > 0:
			_release(pad)

func _send_move(pad: Pad, mv: Vector2, delta: float):
	pad.resend_t += delta
	if mv.distance_to(pad.last_move) > 0.02 or (mv == Vector2.ZERO) != (pad.last_move == Vector2.ZERO) \
			or pad.resend_t >= RESEND:
		pad.last_move = mv
		pad.resend_t = 0.0
		message.emit(pad.cid, "move:%f,%f" % [mv.x * MOVE_MAG, mv.y * MOVE_MAG])

func _release(pad: Pad):
	if pad.pulling:
		pad.pulling = false
		message.emit(pad.cid, "bow:0.1,0") # < 1 length -> release + fire
