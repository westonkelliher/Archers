extends SceneTree
# Prints how the real window is placed: godot [--display-driver wayland] -s campaign/dev/window_info.gd
func _initialize():
	root.add_child(load("res://netplay/lobby.tscn").instantiate())
	_run.call_deferred()

func _run():
	for i in 90: await process_frame
	var s := DisplayServer.window_get_current_screen()
	print("DRIVER ", DisplayServer.get_name(), " mode=", DisplayServer.window_get_mode())
	print("SCREEN size=", DisplayServer.screen_get_size(s), " pos=", DisplayServer.screen_get_position(s),
		" scale=", DisplayServer.screen_get_scale(s), " usable=", DisplayServer.screen_get_usable_rect(s))
	print("WINDOW size=", DisplayServer.window_get_size(), " pos=", DisplayServer.window_get_position())
	print("VIEWPORT visible=", root.get_visible_rect(), " root.size=", root.size, " content_scale_size=", root.content_scale_size)
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()
