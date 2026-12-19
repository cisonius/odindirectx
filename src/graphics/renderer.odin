package graphics

import win "core:sys/windows"
import DXGI "vendor:directx/dxgi"
import D3D12 "vendor:directx/d3d12"

Renderer::struct{
	device: ^D3D12.IDevice,
	command_queue: ^D3D12.ICommandQueue,
	swapchain: SwapchainState,
	frame: FrameState,
	pipeline: PipelineState,
	srv_allocator: SRVAllocator,

	pixel_art: PixelArtTargets,

	rectangle_batch: RectangleBatch,
	text: TextState,
	overlays: OverlayState,
	animation: AnimationState,

	camera: CameraState,
	floor_grid: Mesh,
	gltf_audit: GLTFAuditState,
}

wait_for_gpu::proc(renderer: ^Renderer){
    renderer.frame.fence_value += 1

    hr := renderer.command_queue->Signal(renderer.frame.fence, renderer.frame.fence_value)
    assert(hr >= 0, "Failed to signal D3D12 fence")

    if renderer.frame.fence->GetCompletedValue() < renderer.frame.fence_value{
        hr = renderer.frame.fence->SetEventOnCompletion(renderer.frame.fence_value, renderer.frame.fence_event)
        assert(hr >= 0, "Failed to set D3D12 fence event")

        result := win.WaitForSingleObject(renderer.frame.fence_event, win.INFINITE)
        assert(result == win.WAIT_OBJECT_0, "Failed while waiting for D3D12 fence")
    }
}

resize::proc(renderer: ^Renderer, width, height: u32){
    if width == 0 || height == 0{
        return
    }

    wait_for_gpu(renderer)

    for &buffer in renderer.swapchain.back_buffers{
        if buffer != nil{
            buffer->Release()
            buffer = nil
        }
    }

    hr := renderer.swapchain.swapchain->ResizeBuffers(BACK_BUFFER_COUNT, width, height, .R8G8B8A8_UNORM, {})
    assert(hr >= 0, "Failed to resize DX12 swap chain")

    renderer.swapchain.viewport_width = width
    renderer.swapchain.viewport_height = height
    recreateBackBufferViews(renderer)
    createPixelArtTarget(renderer)
}

destroy::proc(renderer: ^Renderer){
	if renderer.command_queue != nil && renderer.frame.fence != nil {
		wait_for_gpu(renderer)
	}
	destroyMesh(&renderer.floor_grid)
	for &entry in renderer.text.cache{
		if entry.texture.resource != nil { entry.texture.resource->Release() }
		delete(entry.text)
	}
	delete(renderer.text.cache)
	delete(renderer.overlays.images)
	for &icon in renderer.overlays.character_icons{
		releaseTexture(&renderer.srv_allocator, &icon)
	}
	delete(renderer.overlays.character_icons)
	destroyGLTFImportAudit(&renderer.gltf_audit)
	delete(renderer.srv_allocator.free_descriptors)
	if renderer.rectangle_batch.upload_buffer != nil { renderer.rectangle_batch.upload_buffer->Release() }
	if renderer.pixel_art.depth_buffer != nil { renderer.pixel_art.depth_buffer->Release() }
	for &buffer in renderer.swapchain.back_buffers{
		if buffer != nil { buffer->Release(); buffer = nil }
	}
	if renderer.pipeline.state_3d != nil { renderer.pipeline.state_3d->Release() }
	if renderer.pipeline.composite != nil { renderer.pipeline.composite->Release() }
	if renderer.pixel_art.scene_color != nil { renderer.pixel_art.scene_color->Release() }
	if renderer.pixel_art.history_color != nil { renderer.pixel_art.history_color->Release() }
	if renderer.pixel_art.rtv_heap != nil { renderer.pixel_art.rtv_heap->Release() }
	if renderer.pipeline.state_2d != nil { renderer.pipeline.state_2d->Release() }
	if renderer.pipeline.root_signature != nil { renderer.pipeline.root_signature->Release() }
	if renderer.frame.command_list != nil { renderer.frame.command_list->Release() }
	for &frame in renderer.frame.contexts {
		if frame.command_allocator != nil { frame.command_allocator->Release() }
	}
	if renderer.swapchain.rtv_heap != nil { renderer.swapchain.rtv_heap->Release() }
	if renderer.pixel_art.dsv_heap != nil { renderer.pixel_art.dsv_heap->Release() }
	if renderer.srv_allocator.heap != nil { renderer.srv_allocator.heap->Release() }
	if renderer.frame.fence != nil { renderer.frame.fence->Release() }
	if renderer.frame.fence_event != nil { win.CloseHandle(renderer.frame.fence_event) }
	if renderer.text.font_handle != nil { RemoveFontMemResourceEx(renderer.text.font_handle) }
	if renderer.swapchain.swapchain3 != nil { renderer.swapchain.swapchain3->Release() }
	if renderer.swapchain.swapchain != nil { renderer.swapchain.swapchain->Release() }
	if renderer.command_queue != nil { renderer.command_queue->Release() }
	if renderer.device != nil { renderer.device->Release() }
	renderer^ = {}
}