extends SceneTree
# Lists connected joypads and whether SDL has a button map for them.
func _initialize():
	_run.call_deferred()
func _run():
	for i in 30: await process_frame
	for id in Input.get_connected_joypads():
		print("JOY %d name=%s guid=%s known=%s" % [id, Input.get_joy_name(id), Input.get_joy_guid(id), Input.is_joy_known(id)])
	quit()
