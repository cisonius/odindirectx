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
	renderer.frame.current = renderer.swapchain.swapchain3->GetCurrentBackBufferIndex()
	frame := &renderer.frame.contexts[renderer.frame.current]

	if frame.fence_value != 0 &&
	   renderer.frame.fence->GetCompletedValue() < frame.fence_value{
		hr := renderer.frame.fence->SetEventOnCompletion(frame.fence_value, renderer.frame.fence_event)
		assert(hr >= 0, "Failed to set D3D12 fence event")

		result := win.WaitForSingleObject(renderer.frame.fence_event, win.INFINITE)
		assert(result == win.WAIT_OBJECT_0, "Failed while waiting for D3D12 fence")
	}
}

resetFrameCommands::#force_inline proc(renderer: ^Renderer){
	allocator := renderer.frame.contexts[renderer.frame.current].command_allocator
	hr := allocator->Reset()
	assert(hr >= 0, "Failed to reset D3D12 command allocator")

	hr = renderer.frame.command_list->Reset(allocator, nil)
	assert(hr >= 0, "Failed to reset D3D12 command list")
}

setupFramePipeline::#force_inline proc(renderer: ^Renderer){
	renderer.frame.command_list->SetGraphicsRootSignature(renderer.pipeline.root_signature)
	renderer.frame.command_list->SetPipelineState(renderer.pipeline.state_2d)

	descriptor_heaps := [1]^D3D12.IDescriptorHeap{renderer.srv_allocator.heap}
	renderer.frame.command_list->SetDescriptorHeaps(1, &descriptor_heaps[0])
	renderer.frame.command_list->SetGraphicsRootDescriptorTable(1, renderer.srv_allocator.null_gpu_handle)
	renderer.frame.command_list->IASetPrimitiveTopology(.TRIANGLELIST)
}

setupFrameViewport::#force_inline proc(renderer: ^Renderer){
	viewport_constants := ViewportConstants{
		viewport_size = {
			f32(renderer.swapchain.viewport_width),
			f32(renderer.swapchain.viewport_height),
		},
		logical_size = LOGICAL_SIZE,
	}
	renderer.frame.command_list->SetGraphicsRoot32BitConstants(0, 4, &viewport_constants, 0)

	viewport := D3D12.VIEWPORT{
		TopLeftX = 0,
		TopLeftY = 0,
		Width    = f32(renderer.swapchain.viewport_width),
		Height   = f32(renderer.swapchain.viewport_height),
		MinDepth = 0,
		MaxDepth = 1,
	}
	renderer.frame.command_list->RSSetViewports(1, &viewport)

	scissor := win.RECT{
		left   = 0,
		top    = 0,
		right  = i32(renderer.swapchain.viewport_width),
		bottom = i32(renderer.swapchain.viewport_height),
	}
	renderer.frame.command_list->RSSetScissorRects(1, &scissor)
}

beginBackBufferRender::#force_inline proc(renderer: ^Renderer){
	buffer := renderer.swapchain.back_buffers[renderer.frame.current]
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
	renderer.frame.command_list->ResourceBarrier(1, &to_render_target)

	rtv: D3D12.CPU_DESCRIPTOR_HANDLE
	renderer.swapchain.rtv_heap->GetCPUDescriptorHandleForHeapStart(&rtv)
	rtv.ptr += D3D12.SIZE_T(u64(renderer.frame.current) * u64(renderer.swapchain.rtv_descriptor_size))
	renderer.frame.command_list->OMSetRenderTargets(1, &rtv, win.FALSE, nil)

	clear_color := CLEAR_COLOR
	renderer.frame.command_list->ClearRenderTargetView(rtv, &clear_color, 0, nil)
}

endBackBufferRender::#force_inline proc(renderer: ^Renderer){
	buffer := renderer.swapchain.back_buffers[renderer.frame.current]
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
	renderer.frame.command_list->ResourceBarrier(1, &to_present)
}

executeFrameCommands::#force_inline proc(renderer: ^Renderer){
	hr := renderer.frame.command_list->Close()
	assert(hr >= 0, "Failed to close D3D12 command list")

	command_lists := [1]^D3D12.ICommandList{
		transmute(^D3D12.ICommandList)renderer.frame.command_list,
	}
	renderer.command_queue->ExecuteCommandLists(1, &command_lists[0])
}

signalFrameCompletion::#force_inline proc(renderer: ^Renderer){
	renderer.frame.fence_value += 1
	hr := renderer.command_queue->Signal(renderer.frame.fence, renderer.frame.fence_value)
	assert(hr >= 0, "Failed to signal D3D12 fence")
	renderer.frame.contexts[renderer.frame.current].fence_value = renderer.frame.fence_value
}

PRESENT_ON_VSYNC::1
presentFrame::#force_inline proc(renderer: ^Renderer){
	hr := renderer.swapchain.swapchain->Present(PRESENT_ON_VSYNC, {})
	assert(hr >= 0, "Failed to present D3D12 frame")
}
