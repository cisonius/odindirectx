package graphics

import win "core:sys/windows"
import D3D12 "vendor:directx/d3d12"
import linalg "core:math/linalg"

renderPixelArtScene::proc(renderer: ^Renderer, objects: []MeshObject){
	view_projection := makeViewProjection(renderer)
	beginPixelArtScenePass(renderer)
	for object in objects {
		drawMeshInstances(renderer, object.meshes, view_projection)
	}
	drawFloorGrid(renderer, view_projection)
	finishPixelArtScenePass(renderer)
}

beginPixelArtScenePass::proc(renderer: ^Renderer){
	transitionPixelArtResource(&renderer.frame, renderer.pixel_art.scene_color, {.PIXEL_SHADER_RESOURCE}, {.RENDER_TARGET})
	renderer.frame.command_list->OMSetRenderTargets(1, &renderer.pixel_art.rtv_handle, win.FALSE, &renderer.pixel_art.dsv_handle)
	setPixelArtViewport(renderer)
	clearPixelArtTargets(renderer)
}

drawFloorGrid::proc(renderer: ^Renderer, view_projection: linalg.Matrix4f32){
	camera_position := renderer.camera.position
	grid := MeshInstance{
		mesh = renderer.floor_grid,
		transform = linalg.matrix4_translate(linalg.Vector3f32{camera_position[0], 0, camera_position[2]}),
		shade_class = SHADE_CLASS_GRID,
	}
	instances := [1]MeshInstance{grid}
	drawMeshInstances(renderer, instances[:], view_projection)
}

setPixelArtViewport::proc(renderer: ^Renderer){
	viewport := D3D12.VIEWPORT{
		Width = f32(renderer.pixel_art.width),
		Height = f32(renderer.pixel_art.height),
		MinDepth = 0,
		MaxDepth = 1,
	}
	renderer.frame.command_list->RSSetViewports(1, &viewport)

	scissor := win.RECT{
		left = 0,
		top = 0,
		right = i32(renderer.pixel_art.width),
		bottom = i32(renderer.pixel_art.height),
	}
	renderer.frame.command_list->RSSetScissorRects(1, &scissor)
}

clearPixelArtTargets::proc(renderer: ^Renderer){
	clear_color := CLEAR_COLOR
	renderer.frame.command_list->ClearRenderTargetView(renderer.pixel_art.rtv_handle, &clear_color, 0, nil)
	renderer.frame.command_list->ClearDepthStencilView(renderer.pixel_art.dsv_handle, {.DEPTH}, 1.0, 0, 0, nil)
}

finishPixelArtScenePass::proc(renderer: ^Renderer){
	transitionPixelArtResource(&renderer.frame, renderer.pixel_art.scene_color, {.RENDER_TARGET}, {.PIXEL_SHADER_RESOURCE})
}

drawPixelArtComposite::proc(renderer: ^Renderer){
	bindPixelArtCompositeTarget(renderer)
	bindPixelArtCompositeInputs(renderer)
	drawFullscreenTriangle(renderer)
}

bindPixelArtCompositeTarget::proc(renderer: ^Renderer){
	back_buffer_rtv := backBufferRTV(renderer)
	renderer.frame.command_list->OMSetRenderTargets(1, &back_buffer_rtv, win.FALSE, nil)
	setupFrameViewport(renderer)
	renderer.frame.command_list->SetPipelineState(renderer.pipeline.composite)
}

bindPixelArtCompositeInputs::proc(renderer: ^Renderer){
	renderer.frame.command_list->SetGraphicsRootDescriptorTable(1, renderer.pixel_art.scene_srv_gpu_handle)

	history_handle := renderer.pixel_art.scene_srv_gpu_handle
	history_valid := f32(0)
	if renderer.pixel_art.history_valid {
		history_handle = renderer.pixel_art.history_srv_gpu_handle
		history_valid = 1
	}
	renderer.frame.command_list->SetGraphicsRootDescriptorTable(2, history_handle)

	temporal_settings := [2]f32{PIXEL_HISTORY_WEIGHT, history_valid}
	renderer.frame.command_list->SetGraphicsRoot32BitConstants(0, u32(len(temporal_settings)), &temporal_settings[0], 0)
}

drawFullscreenTriangle::proc(renderer: ^Renderer){
	renderer.frame.command_list->IASetVertexBuffers(0, 0, nil)
	renderer.frame.command_list->DrawInstanced(3, 1, 0, 0)
}

storePixelArtHistory::proc(renderer: ^Renderer){
	transitionPixelArtResource(&renderer.frame, renderer.pixel_art.scene_color, {.PIXEL_SHADER_RESOURCE}, {.COPY_SOURCE})
	if renderer.pixel_art.history_valid {
		transitionPixelArtResource(&renderer.frame, renderer.pixel_art.history_color, {.PIXEL_SHADER_RESOURCE}, {.COPY_DEST})
	}
	renderer.frame.command_list->CopyResource(renderer.pixel_art.history_color, renderer.pixel_art.scene_color)

	transitionPixelArtResource(&renderer.frame, renderer.pixel_art.scene_color, {.COPY_SOURCE}, {.PIXEL_SHADER_RESOURCE})
	transitionPixelArtResource(&renderer.frame, renderer.pixel_art.history_color, {.COPY_DEST}, {.PIXEL_SHADER_RESOURCE})
	renderer.pixel_art.history_valid = true
}

transitionPixelArtResource::proc(frame: ^FrameState, resource: ^D3D12.IResource, before, after: D3D12.RESOURCE_STATES){
	// D3D12 requires a barrier whenever a texture changes how the GPU will use it.
	barrier := D3D12.RESOURCE_BARRIER{
		Type = .TRANSITION,
		Flags = {},
		Transition = {
			pResource = resource,
			Subresource = D3D12.RESOURCE_BARRIER_ALL_SUBRESOURCES,
			StateBefore = before,
			StateAfter = after,
		},
	}
	frame.command_list->ResourceBarrier(1, &barrier)
}

backBufferRTV::proc(renderer: ^Renderer) -> D3D12.CPU_DESCRIPTOR_HANDLE{
	rtv: D3D12.CPU_DESCRIPTOR_HANDLE
	renderer.swapchain.rtv_heap->GetCPUDescriptorHandleForHeapStart(&rtv)
	rtv.ptr += D3D12.SIZE_T(u64(renderer.frame.current) * u64(renderer.swapchain.rtv_descriptor_size))
	return rtv
}
