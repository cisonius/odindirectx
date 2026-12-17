package graphics

import linalg "core:math/linalg"

// draw renders one frame of scene objects and the registered overlay.
draw::proc(renderer: ^Renderer, objects: []MeshObject){
	renderer.animation.frame_index += 1
	
	updateSceneAnimation(&renderer.animation, objects)
	queueOverlay(renderer)
	
	updateCameraControls(&renderer.camera, renderer.camera.controls)

	beginFrame(renderer)
	renderPixelArtScene(renderer, objects)
	drawPixelArtComposite(renderer)
	storePixelArtHistory(renderer)
	drawOverlay(renderer)
	endFrame(renderer)
}

updateSceneAnimation::proc(animation: ^AnimationState, objects: []MeshObject){
	if wasKeyPressed(u32(' ')) {
		animation.spin_paused = !animation.spin_paused
	}
	if !animation.spin_paused{
		for &object in objects {
			for &instance in object.meshes {
				rotateMesh(&instance, 0.5)
			}
		}
	}
}

drawMeshInstances::proc(renderer: ^Renderer, meshes: []MeshInstance, view_projection: linalg.Matrix4f32){
	renderer.frame.command_list->SetGraphicsRootSignature(renderer.pipeline.root_signature)
	renderer.frame.command_list->SetPipelineState(renderer.pipeline.state_3d)
	for &instance in meshes{
		model_view_projection := view_projection * instance.transform
		renderer.frame.command_list->SetGraphicsRoot32BitConstants(0, 16, &model_view_projection[0, 0], 0)
		renderer.frame.command_list->SetGraphicsRoot32BitConstants(0, 16, &instance.transform[0, 0], 16)
		renderer.frame.command_list->SetGraphicsRoot32BitConstants(0, 1, &instance.shade_class, 32)
		texture_handle := renderer.srv_allocator.null_gpu_handle
		if instance.texture.resource != nil{
			texture_handle = instance.texture.srv_gpu_handle
		}

		renderer.frame.command_list->SetGraphicsRootDescriptorTable(1, texture_handle)
		drawMesh(&renderer.frame, instance.mesh)
	}
}

drawImage::proc(renderer: ^Renderer, image: ^MeshInstance){
	view_projection := makeViewProjection(renderer)
	renderer.frame.command_list->SetGraphicsRootSignature(renderer.pipeline.root_signature)
	renderer.frame.command_list->SetPipelineState(renderer.pipeline.state_3d)
	model_view_projection := view_projection * image.transform
	renderer.frame.command_list->SetGraphicsRoot32BitConstants(0, 16, &model_view_projection[0, 0], 0)
	renderer.frame.command_list->SetGraphicsRoot32BitConstants(0, 16, &image.transform[0, 0], 16)
	renderer.frame.command_list->SetGraphicsRoot32BitConstants(0, 1, &image.shade_class, 32)
	texture_handle := renderer.srv_allocator.null_gpu_handle
	if image.texture.resource != nil {
		texture_handle = image.texture.srv_gpu_handle
	}
	renderer.frame.command_list->SetGraphicsRootDescriptorTable(1, texture_handle)
	drawMesh(&renderer.frame, image.mesh)
}

makeViewProjection::proc(renderer: ^Renderer) -> linalg.Matrix4f32{
    aspect := f32(renderer.swapchain.viewport_width) / f32(renderer.swapchain.viewport_height)
    projection := linalg.matrix4_perspective(f32(1.0472), aspect, f32(0.1), f32(100.0), false)

    // Odin's perspective helper uses -1..1 clip depth.
    // Remap that to Direct3D's 0..1 clip depth.
    depth_remap := linalg.MATRIX4F32_IDENTITY
    depth_remap[2, 2] = 0.5
    depth_remap[2, 3] = 0.5

	view := linalg.matrix4_translate(linalg.Vector3f32{renderer.camera.offset[0], renderer.camera.offset[1], renderer.camera.distance})
	return depth_remap * projection * view
}
