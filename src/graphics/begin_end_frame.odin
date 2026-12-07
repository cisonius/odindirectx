package graphics

import win "core:sys/windows"
import DXGI "vendor:directx/dxgi"
import D3D12 "vendor:directx/d3d12"

beginFrame::#force_inline proc(renderer: ^Renderer){ //functions with queue come before beginFrame functions with draw/flush come after
	acquireFrameContext(renderer)
	resetFrameCommands(renderer)
	setupFramePipeline(renderer)
	setupFrameViewport(renderer)
	beginBackBufferRender(renderer)
}

endFrame::#force_inline proc(renderer: ^Renderer){
	endBackBufferRender(renderer)
	executeFrameCommands(renderer)
	signalFrameCompletion(renderer)
	presentFrame(renderer)
}

acquireFrameContext::#force_inline proc(renderer: ^Renderer){
	renderer.current_frame = renderer.swapchain3->GetCurrentBackBufferIndex()
	frame := &renderer.frame_contexts[renderer.current_frame]

	if frame.fence_value != 0 &&
	   renderer.fence->GetCompletedValue() < frame.fence_value{
		hr := renderer.fence->SetEventOnCompletion(frame.fence_value, renderer.fence_event)
		assert(hr >= 0, "Failed to set D3D12 fence event")

		result := win.WaitForSingleObject(renderer.fence_event, win.INFINITE)
		assert(result == win.WAIT_OBJECT_0, "Failed while waiting for D3D12 fence")
	}
}

resetFrameCommands::#force_inline proc(renderer: ^Renderer){
	allocator := renderer.frame_contexts[renderer.current_frame].command_allocator
	hr := allocator->Reset()
	assert(hr >= 0, "Failed to reset D3D12 command allocator")

	hr = renderer.command_list->Reset(allocator, nil)
	assert(hr >= 0, "Failed to reset D3D12 command list")
}

setupFramePipeline::#force_inline proc(renderer: ^Renderer){
	renderer.command_list->SetGraphicsRootSignature(renderer.root_signature)
	renderer.command_list->SetPipelineState(renderer.pipeline_2d_state)

	descriptor_heaps := [1]^D3D12.IDescriptorHeap{renderer.srv_heap}
	renderer.command_list->SetDescriptorHeaps(1, &descriptor_heaps[0])
	renderer.command_list->SetGraphicsRootDescriptorTable(1, renderer.null_srv_gpu_handle)
	renderer.command_list->IASetPrimitiveTopology(.TRIANGLELIST)
}

setupFrameViewport::#force_inline proc(renderer: ^Renderer){
	viewport_constants := ViewportConstants{
		viewport_size = {
			f32(renderer.viewport_width),
			f32(renderer.viewport_height),
		},
		logical_size = LOGICAL_SIZE,
	}
	renderer.command_list->SetGraphicsRoot32BitConstants(0, 4, &viewport_constants, 0)

	viewport := D3D12.VIEWPORT{
		TopLeftX = 0,
		TopLeftY = 0,
		Width    = f32(renderer.viewport_width),
		Height   = f32(renderer.viewport_height),
		MinDepth = 0,
		MaxDepth = 1,
	}
	renderer.command_list->RSSetViewports(1, &viewport)

	scissor := win.RECT{
		left   = 0,
		top    = 0,
		right  = i32(renderer.viewport_width),
		bottom = i32(renderer.viewport_height),
	}
	renderer.command_list->RSSetScissorRects(1, &scissor)
}

beginBackBufferRender::#force_inline proc(renderer: ^Renderer){
	buffer := renderer.back_buffers[renderer.current_frame]
	to_render_target := D3D12.RESOURCE_BARRIER{
		Type = .TRANSITION,
		Flags = {},
		Transition = {
			pResource = buffer,
			Subresource = D3D12.RESOURCE_BARRIER_ALL_SUBRESOURCES,
			StateBefore = {},
			StateAfter = {.RENDER_TARGET},
		},
	}
	renderer.command_list->ResourceBarrier(1, &to_render_target)

	rtv: D3D12.CPU_DESCRIPTOR_HANDLE
	renderer.rtv_heap->GetCPUDescriptorHandleForHeapStart(&rtv)
	rtv.ptr += D3D12.SIZE_T(u64(renderer.current_frame) * u64(renderer.rtv_descriptor_size))
	renderer.command_list->OMSetRenderTargets(1, &rtv, win.FALSE, &renderer.dsv_handle)

	clear_color := CLEAR_COLOR
	renderer.command_list->ClearRenderTargetView(rtv, &clear_color, 0, nil)
	renderer.command_list->ClearDepthStencilView(renderer.dsv_handle, {.DEPTH}, 1.0, 0, 0, nil)
}

endBackBufferRender::#force_inline proc(renderer: ^Renderer){
	buffer := renderer.back_buffers[renderer.current_frame]
	to_present := D3D12.RESOURCE_BARRIER{
		Type = .TRANSITION,
		Flags = {},
		Transition = {
			pResource = buffer,
			Subresource = D3D12.RESOURCE_BARRIER_ALL_SUBRESOURCES,
			StateBefore = {.RENDER_TARGET},
			StateAfter = {},
		},
	}
	renderer.command_list->ResourceBarrier(1, &to_present)
}

executeFrameCommands::#force_inline proc(renderer: ^Renderer){
	hr := renderer.command_list->Close()
	assert(hr >= 0, "Failed to close D3D12 command list")

	command_lists := [1]^D3D12.ICommandList{
		transmute(^D3D12.ICommandList)renderer.command_list,
	}
	renderer.command_queue->ExecuteCommandLists(1, &command_lists[0])
}

signalFrameCompletion::#force_inline proc(renderer: ^Renderer){
	renderer.fence_value += 1
	hr := renderer.command_queue->Signal(renderer.fence, renderer.fence_value)
	assert(hr >= 0, "Failed to signal D3D12 fence")
	renderer.frame_contexts[renderer.current_frame].fence_value = renderer.fence_value
}

presentFrame::#force_inline proc(renderer: ^Renderer){
	hr := renderer.swapchain->Present(PRESENT_ON_VSYNC, {})
	assert(hr >= 0, "Failed to present D3D12 frame")
}

PRESENT_ON_VSYNC::1
