package graphics

import linalg "core:math/linalg"

draw::proc(renderer: ^Renderer, meshes: []MeshInstance){
	renderer.frame_index += 1
	updateSceneAnimation(renderer, meshes)
	queueOverlay(renderer)
	updateCameraControls(renderer, renderer.camera_controls)

	beginFrame(renderer)
	renderPixelArtScene(renderer, meshes)
	drawPixelArtComposite(renderer)
	storePixelArtHistory(renderer)
	drawOverlay(renderer)
	endFrame(renderer)
}

updateSceneAnimation::proc(renderer: ^Renderer, meshes: []MeshInstance){
	if wasKeyPressed(u32(' ')) {
		renderer.spin_paused = !renderer.spin_paused
	}
	if !renderer.spin_paused {
		for &instance in meshes{
			rotateMesh(&instance, 0.5)
		}
	}
}

drawMeshInstances::proc(renderer: ^Renderer, meshes: []MeshInstance, view_projection: linalg.Matrix4f32){
	renderer.command_list->SetGraphicsRootSignature(renderer.root_signature)
	renderer.command_list->SetPipelineState(renderer.pipeline_3d_state)
	for &instance in meshes{
		model_view_projection := view_projection * instance.transform
		renderer.command_list->SetGraphicsRoot32BitConstants(0, 16, &model_view_projection[0, 0], 0)
		renderer.command_list->SetGraphicsRoot32BitConstants(0, 16, &instance.transform[0, 0], 16)
		renderer.command_list->SetGraphicsRoot32BitConstants(0, 1, &instance.shade_class, 32)
		texture_handle := renderer.null_srv_gpu_handle
		if instance.texture.resource != nil{
			texture_handle = instance.texture.srv_gpu_handle
		}

		renderer.command_list->SetGraphicsRootDescriptorTable(1, texture_handle)
		drawMesh(renderer, instance.mesh)
	}
}

makeViewProjection::proc(renderer: ^Renderer) -> linalg.Matrix4f32{
    aspect := f32(renderer.viewport_width) / f32(renderer.viewport_height)
    projection := linalg.matrix4_perspective(f32(1.0472), aspect, f32(0.1), f32(100.0), false)

    // Odin's perspective helper uses -1..1 clip depth.
    // Remap that to Direct3D's 0..1 clip depth.
    depth_remap := linalg.MATRIX4F32_IDENTITY
    depth_remap[2, 2] = 0.5
    depth_remap[2, 3] = 0.5

	view := linalg.matrix4_translate(linalg.Vector3f32{renderer.camera_offset[0], renderer.camera_offset[1], renderer.camera_distance})
	return depth_remap * projection * view
}
