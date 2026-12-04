package graphics

draw::proc(renderer: ^Renderer, meshes: []Mesh, buttons: []Button){
	renderer.frame_index += 1

	queueOverlay(renderer)

	beginFrame(renderer)
	flushRectangleBatch(renderer)
	for mesh in meshes {
		drawMesh(renderer, mesh)
	}
	endFrame(renderer)
}
