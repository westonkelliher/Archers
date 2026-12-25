extends SceneTree
# Headless: godot --headless -s campaign/dev/pad_test.gd
# Injects joypad events and asserts two pads join, move, aim and fire.

var fails := 0

func _initialize():
	root.add_child(load("res://main.tscn").instantiate())
	_run.call_deferred()

func _check(cond: bool, what: String):
	print(("PASS: " if cond else "FAIL: ") + what)
	if not cond:
		fails += 1

func _btn(dev: int, b: int, down: bool):
	var e := InputEventJoypadButton.new()
	e.device = dev
	e.button_index = b
	e.pressed = down
	Input.parse_input_event(e)

func _axis(dev: int, a: int, v: float):
	var e := InputEventJoypadMotion.new()
	e.device = dev
	e.axis = a
	e.axis_value = v
	Input.parse_input_event(e)

func _arrows(main) -> int:
	var n := 0
	for c in main.get_children():
		if c is Arrow:
			n += 1
	return n

func _run():
	for i in 5: await physics_frame
	var main = root.get_node("Main")
	_axis(0, JOY_AXIS_LEFT_X, 0.8)
	for i in 5: await physics_frame
	_check(main.players.is_empty(), "stick alone does not join")
	_btn(0, JOY_BUTTON_START, true); _btn(0, JOY_BUTTON_START, false)
	_btn(3, JOY_BUTTON_A, true); _btn(3, JOY_BUTTON_A, false)
	for i in 3: await physics_frame
	_check(main.players.has("pad-0") and main.players.has("pad-3"), "two pads join as separate players")
	var p = main.players["pad-0"]
	var q = main.players["pad-3"]
	var x0 = p.global_position.x
	var qx0 = q.global_position.x
	for i in 30: await physics_frame
	_check(p.global_position.x > x0 + 50, "pad 0 moves right (dx=%.0f)" % (p.global_position.x - x0))
	_check(absf(q.global_position.x - qx0) < 1, "pad 3 stays put")
	_axis(0, JOY_AXIS_LEFT_X, 0.05)
	for i in 3: await physics_frame
	_check(p.velocity_move.length() < 1, "resting stick inside deadzone stops the player")

	_axis(0, JOY_AXIS_RIGHT_Y, 0.75) # C-stick pulled down -> shoot up
	for i in 60: await physics_frame
	_check(p.get_node("Bow").is_pulling, "C-stick draws the bow")
	_check(absf(angle_difference(p.get_node("Bow").rotation, -PI / 2)) < 0.05, "bow points opposite the C-stick")
	_axis(0, JOY_AXIS_RIGHT_Y, 0.0)
	for i in 3: await physics_frame
	_check(_arrows(main) == 1, "releasing the C-stick fires (n=%d)" % _arrows(main))

	_axis(3, JOY_AXIS_LEFT_Y, 0.8)
	_axis(3, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	for i in 60: await physics_frame
	_check(q.get_node("Bow").is_pulling, "R trigger draws")
	_axis(3, JOY_AXIS_TRIGGER_RIGHT, 0.0)
	for i in 3: await physics_frame
	_check(_arrows(main) == 2, "releasing R fires (n=%d)" % _arrows(main))

	var before := _arrows(main)
	_btn(0, JOY_BUTTON_A, true)
	for i in 2: await physics_frame
	_btn(0, JOY_BUTTON_A, false)
	for i in 40: await physics_frame
	_check(_arrows(main) == before + 1, "a quick tap of A fires one shot (n=%d)" % (_arrows(main) - before))
	_check(not p.get_node("Bow").is_pulling, "bow is released after the tap shot")

	# upgrade menu
	_axis(3, JOY_AXIS_LEFT_Y, 0.0)
	q.randomizeUpgradeOptions()
	q.state = "upgrading"
	q.upgradePoints = 1
	for i in 3: await physics_frame
	_axis(3, JOY_AXIS_LEFT_Y, 0.9)
	for i in 3: await physics_frame
	_axis(3, JOY_AXIS_LEFT_Y, 0.0)
	for i in 3: await physics_frame
	var want = q.equipment_upgrades["bow"]
	_btn(3, JOY_BUTTON_A, true)
	for i in 3: await physics_frame
	_check(q.equipment["bow"] == want and q.state == "playing", "stick down + A buys the bow upgrade (%s)" % q.equipment["bow"])
	for i in 30: await physics_frame
	_check(not q.get_node("Bow").is_pulling, "held A after a pick does not draw")
	_btn(3, JOY_BUTTON_A, false)

	print("RESULT: " + ("OK" if fails == 0 else "%d FAILURES" % fails))
	quit(fails)
