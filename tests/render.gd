extends SceneTree

func _initialize():
	var app = load("res://main.tscn").instantiate()
	root.add_child(app)
	capture.call_deferred()

func capture():
	await RenderingServer.frame_post_draw
	var image = root.get_texture().get_image()
	image.save_png("/tmp/and-render.png")
	quit()
