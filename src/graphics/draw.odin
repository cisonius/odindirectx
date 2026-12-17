package graphics

import linalg "core:math/linalg"

// draw renders one frame of scene objects and the registered overlay.
draw::proc(renderer: ^Renderer, objects: []MeshObject){
	renderer.animation.frame_index += 1
	
	updateSceneAnimation(&renderer.animation, objects)
	updateCameraControls(&renderer.camera, renderer.camera.controls)
	queueOverlay(renderer)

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
// Root-constant layout of b0 for the 3D pipeline, in 32-bit values.
ROOT_CONSTANT_MVP         :: 0   // float4x4 view_projection * model
ROOT_CONSTANT_MODEL       :: 16  // float4x4 model
ROOT_CONSTANT_SHADE_CLASS :: 32  // float
ROOT_CONSTANT_CAMERA_POS  :: 33  // float3

drawMeshInstances::proc(renderer: ^Renderer, meshes: []MeshInstance, view_projection: linalg.Matrix4f32){
	bind3DPipeline(renderer)
	for &instance in meshes{
		drawMeshInstance(renderer, &instance, view_projection)
	}
}

drawImage::proc(renderer: ^Renderer, image: ^MeshInstance){
	bind3DPipeline(renderer)
	drawMeshInstance(renderer, image, makeViewProjection(renderer))
}

bind3DPipeline::proc(renderer: ^Renderer){
	renderer.frame.command_list->SetGraphicsRootSignature(renderer.pipeline.root_signature)
	renderer.frame.command_list->SetPipelineState(renderer.pipeline.state_3d)
}

drawMeshInstance::proc(renderer: ^Renderer, instance: ^MeshInstance, view_projection: linalg.Matrix4f32){
	command_list := renderer.frame.command_list

	model_view_projection := view_projection * instance.transform
	command_list->SetGraphicsRoot32BitConstants(0, 16, &model_view_projection[0, 0], ROOT_CONSTANT_MVP)
	command_list->SetGraphicsRoot32BitConstants(0, 16, &instance.transform[0, 0], ROOT_CONSTANT_MODEL)
	command_list->SetGraphicsRoot32BitConstants(0, 1, &instance.shade_class, ROOT_CONSTANT_SHADE_CLASS)
	command_list->SetGraphicsRoot32BitConstants(0, 3, &renderer.camera.position[0], ROOT_CONSTANT_CAMERA_POS)

	texture_handle := renderer.srv_allocator.null_gpu_handle
	if instance.texture.resource != nil{
		texture_handle = instance.texture.srv_gpu_handle
	}
	command_list->SetGraphicsRootDescriptorTable(1, texture_handle)
	drawMesh(&renderer.frame, instance.mesh)
}