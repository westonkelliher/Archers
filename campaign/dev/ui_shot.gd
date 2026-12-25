extends SceneTree
# UI screenshots (needs a display): lobby, campaign yard with act picker, pad upgrade cards.
#   xvfb-run -a godot --rendering-driver opengl3 -s campaign/dev/ui_shot.gd -- /tmp/out
func _initialize():
	_run.call_deferred()

func _shot(name: String):
	for i in 4: await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [OS.get_cmdline_user_args()[0], name])

func _btn(dev: int, b: int, down: bool):
	var e := InputEventJoypadButton.new()
	e.device = dev
	e.button_index = b
	e.pressed = down
	Input.parse_input_event(e)

func _run():
	var lobby = load("res://netplay/lobby.tscn").instantiate()
	root.add_child(lobby)
	await _shot("lobby")
	lobby.queue_free()
	root.get_node("Autoloader").game_mode = "campaign"
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5: await physics_frame
	main.campaign.best_stage = 7
	main.campaign._yard()
	for d in 3:
		_btn(d, JOY_BUTTON_START, true)
		_btn(d, JOY_BUTTON_START, false)
	for i in 5: await physics_frame
	var i := 0
	for id in main.players:
		main.players[id].global_position = Vector2(700 + 250 * i, 860)
		i += 1
	main.campaign.on_start_button("pad-0")
	await _shot("yard")
	for id in main.players:
		var p = main.players[id]
		p.randomizeUpgradeOptions()
		p.state = "upgrading"
		p.upgradePoints = 2
	main.campaign.stats = {"pad-0": {"kills": 12, "revives": 1, "downs": 0, "dmg": 0.0}, "pad-1": {"kills": 7, "revives": 0, "downs": 2, "dmg": 0.0}, "pad-2": {"kills": 9, "revives": 2, "downs": 1, "dmg": 0.0}}
	main.campaign.hud.show_table("Stage 3 clear", main.campaign._stat_rows(), "Spend your upgrade points")
	main.campaign.hud.boss("Fenrir, the Alpha", 0.6)
	await _shot("upgrade")
	quit()
