extends SceneTree
# End-to-end pad test against a real (virtual uinput) device; needs a display:
#   xvfb-run -a godot -s campaign/dev/vpad_test.gd  &  python3 campaign/dev/vpad.py ...
func _initialize():
	root.add_child(load("res://main.tscn").instantiate())
	_run.call_deferred()

func _run():
	var main = root.get_node("Main")
	var t := 0.0
	var said := {}
	while t < 14.0:
		await process_frame
		t += root.get_process_delta_time()
		for id in Input.get_connected_joypads():
			if not said.has(id):
				said[id] = true
				print("JOYPAD %d: %s guid=%s" % [id, Input.get_joy_name(id), Input.get_joy_guid(id)])
		for cid in main.players:
			if not said.has(cid):
				said[cid] = true
				print("JOINED ", cid)
	for cid in main.players:
		var p = main.players[cid]
		print("PLAYER %s x=%.0f bowrot=%.2f" % [cid, p.global_position.x, p.get_node("Bow").rotation])
	var n := 0
	for c in main.get_children():
		if c is Arrow:
			n += 1
	print("ARROWS ", n)
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
