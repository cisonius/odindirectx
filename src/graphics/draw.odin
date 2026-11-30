package graphics

draw::proc(renderer: ^Renderer, meshes: []Mesh, buttons: []Button){
	renderer.frame_index += 1
	if renderer.image_texture.width > 0{
		drawFullScreenImage(renderer, renderer.image_texture)
		display_width: f32 = 300
		display_height := display_width * f32(renderer.image_texture.height) / f32(renderer.image_texture.width)
		queueTexturedRect(renderer, renderer.image_texture, Rect2D{x = 850, y = 100, width = display_width, height = display_height, color = {1, 1, 1, 1}})
	}
	drawSimpleText(renderer, "Hi", 32, 100, 260)
	queueButtons(renderer, buttons)
	drawOverlay(renderer)

	beginFrame(renderer)
	flushRectangleBatch(renderer)
	for mesh in meshes {
		drawMesh(renderer, mesh)
	}
	endFrame(renderer)
}
