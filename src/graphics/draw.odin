package graphics

draw::proc(renderer: ^Renderer, meshes: []Mesh, buttons: []Button){
	renderer.frame_index += 1
	if full_screen_image_texture.width > 0{
		drawFullScreenImage(renderer, full_screen_image_texture)
	}
	queueSimpleText(renderer, "Hi", 32, 100, 260)
	queueButtons(renderer, buttons)
	queueOverlay(renderer)

	beginFrame(renderer)
	flushRectangleBatch(renderer)
	for mesh in meshes {
		drawMesh(renderer, mesh)
	}
	endFrame(renderer)
}
