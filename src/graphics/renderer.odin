package graphics

import win "core:sys/windows"
import DXGI "vendor:directx/dxgi"
import D3D12 "vendor:directx/d3d12"
import imgs "../images"

FrameContext::struct{
	command_allocator: ^D3D12.ICommandAllocator,
	fence_value: u64
}

Renderer::struct{
	device: ^D3D12.IDevice,
	command_queue: ^D3D12.ICommandQueue,
	swapchain: ^DXGI.ISwapChain1,
	swapchain3: ^DXGI.ISwapChain3,

	rtv_heap: ^D3D12.IDescriptorHeap,
	back_buffers: [BACK_BUFFER_COUNT]^D3D12.IResource,
	rtv_descriptor_size: u32,
	dsv_heap: ^D3D12.IDescriptorHeap,
	depth_buffer: ^D3D12.IResource,
	dsv_handle: D3D12.CPU_DESCRIPTOR_HANDLE,

	frame_contexts: [BACK_BUFFER_COUNT]FrameContext,
	current_frame: u32,
	command_list: ^D3D12.IGraphicsCommandList,

	fence: ^D3D12.IFence,
	fence_event: win.HANDLE,
	fence_value: u64,

	root_signature: ^D3D12.IRootSignature,
	pipeline_2d_state: ^D3D12.IPipelineState,
	pipeline_3d_state: ^D3D12.IPipelineState,

	srv_heap: ^D3D12.IDescriptorHeap,
	null_srv_gpu_handle: D3D12.GPU_DESCRIPTOR_HANDLE,

    srv_descriptor_size: u32,
    srv_descriptor_capacity: u32,
    next_srv_descriptor: u32,
	free_srv_descriptors: [dynamic]u32,

	rectangle_batch: RectangleBatch,

	simple_text_font_handle: win.HANDLE,
	simple_text_cache: [dynamic]SimpleTextCacheEntry,
	frame_index: u64,
	camera_distance: f32,

	viewport_width, viewport_height: u32,
}

allocateSRV::proc(renderer: ^Renderer, cpu: ^D3D12.CPU_DESCRIPTOR_HANDLE, gpu: ^D3D12.GPU_DESCRIPTOR_HANDLE){
    renderer.srv_heap->GetCPUDescriptorHandleForHeapStart(cpu)
    renderer.srv_heap->GetGPUDescriptorHandleForHeapStart(gpu)

	descriptor_index: u32
	if len(renderer.free_srv_descriptors) > 0 {
		descriptor_index = renderer.free_srv_descriptors[len(renderer.free_srv_descriptors)-1]
		pop(&renderer.free_srv_descriptors)
	} else {
		assert(renderer.next_srv_descriptor < renderer.srv_descriptor_capacity, "DX12 SRV descriptor heap is full")
		descriptor_index = renderer.next_srv_descriptor
		renderer.next_srv_descriptor += 1
	}
	offset := u64(descriptor_index) * u64(renderer.srv_descriptor_size)

    cpu.ptr += D3D12.SIZE_T(offset)
    gpu.ptr += offset
}

releaseTexture::proc(renderer: ^Renderer, texture: ^Texture){
	if texture.resource != nil {
		texture.resource->Release()
		append(&renderer.free_srv_descriptors, texture.srv_descriptor_index)
	}
	texture^ = {}
}

queueRect::proc(renderer: ^Renderer, rect: Rect2D){
	left := rect.x
	top := rect.y
	right := rect.x + rect.width
	bottom := rect.y + rect.height

	vertices := [6]Vertex{
		{{left, top, 0}, rect.color, {0, 0}, 0},
		{{right, top, 0}, rect.color, {0, 0}, 0},
		{{right, bottom, 0}, rect.color, {0, 0}, 0},
		{{left, top, 0}, rect.color, {0, 0}, 0},
		{{right, bottom, 0}, rect.color, {0, 0}, 0},
		{{left, bottom, 0}, rect.color, {0, 0}, 0},
	}

	appendRectangleVertices(renderer, vertices[:], renderer.null_srv_gpu_handle)
}

queueTexturedRect::proc(renderer: ^Renderer, texture: Texture, rect: Rect2D){
	left := rect.x
	top := rect.y
	right := rect.x + rect.width
	bottom := rect.y + rect.height
	white := [4]f32{1, 1, 1, 1}

	vertices := [6]Vertex{
		{{left, top, 0}, white, {0, 0}, 1},
		{{right, top, 0}, white, {1, 0}, 1},
		{{right, bottom, 0}, white, {1, 1}, 1},
		{{left, top, 0}, white, {0, 0}, 1},
		{{right, bottom, 0}, white, {1, 1}, 1},
		{{left, bottom, 0}, white, {0, 1}, 1},
	}

	appendRectangleVertices(renderer, vertices[:], texture.srv_gpu_handle)
}

appendRectangleVertices::proc(renderer: ^Renderer, vertices: []Vertex, texture: D3D12.GPU_DESCRIPTOR_HANDLE){
	if len(vertices) == 0 {
		return
	}

	batch := &renderer.rectangle_batch
	needs_new_command := len(batch.commands) == 0
	if !needs_new_command {
		last := &batch.commands[len(batch.commands)-1]
		needs_new_command = last.texture.ptr != texture.ptr
	}

	if needs_new_command {
		append(&batch.commands, RectangleCommand{
			first_vertex = u32(len(batch.vertices)),
			texture = texture,
		})
	}

	for vertex in vertices {
		append(&batch.vertices, vertex)
	}
	batch.commands[len(batch.commands)-1].vertex_count += u32(len(vertices))
}

ensureRectangleBufferCapacity::proc(renderer: ^Renderer, required_vertices: u32){
	batch := &renderer.rectangle_batch
	if required_vertices <= batch.gpu_capacity {
		return
	}

	new_capacity := batch.gpu_capacity
	if new_capacity == 0 {
		new_capacity = 256
	}
	for new_capacity < required_vertices {
		new_capacity *= 2
	}

	byte_width := new_capacity * u32(size_of(Vertex))
	heap_properties := D3D12.HEAP_PROPERTIES{
		Type = .UPLOAD,
		CPUPageProperty = .UNKNOWN,
		MemoryPoolPreference = .UNKNOWN,
		CreationNodeMask = 1,
		VisibleNodeMask = 1,
	}
	resource_desc := D3D12.RESOURCE_DESC{
		Dimension = .BUFFER,
		Alignment = 0,
		Width = u64(byte_width),
		Height = 1,
		DepthOrArraySize = 1,
		MipLevels = 1,
		Format = .UNKNOWN,
		SampleDesc = {Count = 1, Quality = 0},
		Layout = .ROW_MAJOR,
		Flags = {},
	}

	new_buffer: ^D3D12.IResource
	hr := renderer.device->CreateCommittedResource(
		&heap_properties,
		{},
		&resource_desc,
		D3D12.RESOURCE_STATE_GENERIC_READ,
		nil,
		D3D12.IResource_UUID,
		transmute(^rawptr)(&new_buffer),
	)
	assert(hr >= 0, "Failed to grow DX12 rectangle vertex buffer")

	if batch.upload_buffer != nil {
		batch.upload_buffer->Release()
	}
	batch.upload_buffer = new_buffer
	batch.gpu_capacity = new_capacity
}

flushRectangleBatch::proc(renderer: ^Renderer){
	batch := &renderer.rectangle_batch
	vertex_count := len(batch.vertices)
	if vertex_count == 0 {
		return
	}

	ensureRectangleBufferCapacity(renderer, u32(vertex_count))

	read_range := D3D12.RANGE{Begin = 0, End = 0}
	mapped: rawptr
	hr := batch.upload_buffer->Map(0, &read_range, &mapped)
	assert(hr >= 0, "Failed to map DX12 rectangle vertex buffer")
	copy(([^]Vertex)(mapped)[:vertex_count], batch.vertices[:])
	batch.upload_buffer->Unmap(0, nil)

	vertex_view := D3D12.VERTEX_BUFFER_VIEW{
		BufferLocation = batch.upload_buffer->GetGPUVirtualAddress(),
		SizeInBytes = u32(vertex_count * size_of(Vertex)),
		StrideInBytes = u32(size_of(Vertex)),
	}
	renderer.command_list->IASetVertexBuffers(0, 1, &vertex_view)
	renderer.command_list->IASetPrimitiveTopology(.TRIANGLELIST)

	for command in batch.commands {
		renderer.command_list->SetGraphicsRootDescriptorTable(1, command.texture)
		renderer.command_list->DrawInstanced(command.vertex_count, 1, command.first_vertex, 0)
	}

	clear(&batch.vertices)
	clear(&batch.commands)
}

loadPng::proc(renderer: ^Renderer, resource_name: string) -> Texture{
    image := imgs.load_image_png(resource_name)
    defer imgs.destroy_image_data(&image)

    return createTextureFromRGBA(
        renderer,
        image.pixels,
        u32(image.width),
        u32(image.height),
    )
}

createTextureFromRGBA::proc(renderer: ^Renderer, pixels: [][4]u8, width, height: u32) -> Texture{
    assert(width > 0 && height > 0, "DX12 texture dimensions must be positive")
    assert(len(pixels) == int(width) * int(height), "DX12 texture pixel count does not match dimensions")

    texture_desc := D3D12.RESOURCE_DESC{
        Dimension        = .TEXTURE2D,
        Alignment        = 0,
        Width            = u64(width),
        Height           = height,
        DepthOrArraySize = 1,
        MipLevels        = 1,
        Format           = .R8G8B8A8_UNORM,
        SampleDesc       = {Count = 1, Quality = 0},
        Layout           = .UNKNOWN,
        Flags            = {},
    }

    default_heap := D3D12.HEAP_PROPERTIES{
        Type             = .DEFAULT,
        CreationNodeMask = 1,
        VisibleNodeMask  = 1,
    }

    texture: ^D3D12.IResource
    hr := renderer.device->CreateCommittedResource(&default_heap, {}, &texture_desc, {.COPY_DEST}, nil, D3D12.IResource_UUID, transmute(^rawptr)(&texture))
    assert(hr >= 0, "Failed to create DX12 texture")

    footprint: D3D12.PLACED_SUBRESOURCE_FOOTPRINT
    row_count: u32
    row_size: u64
    upload_size: u64
    renderer.device->GetCopyableFootprints(&texture_desc, 0, 1, 0, &footprint, &row_count, &row_size, &upload_size)

    upload_heap := D3D12.HEAP_PROPERTIES{
        Type             = .UPLOAD,
        CreationNodeMask = 1,
        VisibleNodeMask  = 1,
    }
    upload_desc := D3D12.RESOURCE_DESC{
        Dimension        = .BUFFER,
        Alignment        = 0,
        Width            = upload_size,
        Height           = 1,
        DepthOrArraySize = 1,
        MipLevels        = 1,
        Format           = .UNKNOWN,
        SampleDesc       = {Count = 1, Quality = 0},
        Layout           = .ROW_MAJOR,
        Flags            = {},
    }

    upload_buffer: ^D3D12.IResource
    hr = renderer.device->CreateCommittedResource(&upload_heap, {}, &upload_desc, D3D12.RESOURCE_STATE_GENERIC_READ, nil, D3D12.IResource_UUID, transmute(^rawptr)(&upload_buffer))
    assert(hr >= 0, "Failed to create DX12 texture upload buffer")

    read_range := D3D12.RANGE{Begin = 0, End = 0}
    mapped: rawptr
    hr = upload_buffer->Map(0, &read_range, &mapped)
    assert(hr >= 0, "Failed to map DX12 texture upload buffer")

    upload_bytes := ([^]u8)(mapped)[:int(upload_size)]
    source_bytes := ([^]u8)(raw_data(pixels))[:len(pixels) * 4]
    row_bytes := int(width) * 4

    for row in 0..<int(row_count) {
        source_offset := row * row_bytes
        upload_offset := int(footprint.Offset) + row * int(footprint.Footprint.RowPitch)
        copy(upload_bytes[upload_offset:upload_offset + row_bytes], source_bytes[source_offset:source_offset + row_bytes])
    }
    upload_buffer->Unmap(0, nil)

    wait_for_gpu(renderer)

    allocator := renderer.frame_contexts[renderer.current_frame].command_allocator
    hr = allocator->Reset()
    assert(hr >= 0, "Failed to reset DX12 command allocator for texture upload")
    hr = renderer.command_list->Reset(allocator, nil)
    assert(hr >= 0, "Failed to reset DX12 command list for texture upload")

    destination := D3D12.TEXTURE_COPY_LOCATION{
        pResource = texture,
        Type = .SUBRESOURCE_INDEX,
        SubresourceIndex = 0,
    }
    source := D3D12.TEXTURE_COPY_LOCATION{
        pResource = upload_buffer,
        Type = .PLACED_FOOTPRINT,
        PlacedFootprint = footprint,
    }
    renderer.command_list->CopyTextureRegion(&destination, 0, 0, 0, &source, nil)

    to_shader_resource := D3D12.RESOURCE_BARRIER{
        Type = .TRANSITION,
        Flags = {},
        Transition = {
            pResource = texture,
            Subresource = D3D12.RESOURCE_BARRIER_ALL_SUBRESOURCES,
            StateBefore = {.COPY_DEST},
            StateAfter = {.PIXEL_SHADER_RESOURCE},
        },
    }
    renderer.command_list->ResourceBarrier(1, &to_shader_resource)

    hr = renderer.command_list->Close()
    assert(hr >= 0, "Failed to close DX12 texture upload command list")

    command_lists := [1]^D3D12.ICommandList{
        transmute(^D3D12.ICommandList)renderer.command_list,
    }
    renderer.command_queue->ExecuteCommandLists(1, &command_lists[0])
    wait_for_gpu(renderer)
    upload_buffer->Release()

    cpu_srv: D3D12.CPU_DESCRIPTOR_HANDLE
    gpu_srv: D3D12.GPU_DESCRIPTOR_HANDLE
    allocateSRV(renderer, &cpu_srv, &gpu_srv)
	srv_heap_gpu_base: D3D12.GPU_DESCRIPTOR_HANDLE
	renderer.srv_heap->GetGPUDescriptorHandleForHeapStart(&srv_heap_gpu_base)
	descriptor_index := u32((gpu_srv.ptr - srv_heap_gpu_base.ptr) / u64(renderer.srv_descriptor_size))

    srv_desc := D3D12.SHADER_RESOURCE_VIEW_DESC{
        Format                  = .R8G8B8A8_UNORM,
        ViewDimension           = .TEXTURE2D,
        Shader4ComponentMapping = D3D12.ENCODE_SHADER_4_COMPONENT_MAPPING(0, 1, 2, 3),
        Texture2D = {
            MostDetailedMip = 0,
            MipLevels = 1,
            PlaneSlice = 0,
            ResourceMinLODClamp = 0,
        },
    }
    renderer.device->CreateShaderResourceView(texture, &srv_desc, cpu_srv)

    return Texture{
        resource = texture,
        srv_gpu_handle = gpu_srv,
        srv_descriptor_index = descriptor_index,
        width = width,
        height = height,
    }
}

wait_for_gpu::proc(renderer: ^Renderer){ //todo eventually maybe: no more waiting
    renderer.fence_value += 1

    hr := renderer.command_queue->Signal(renderer.fence, renderer.fence_value)
    assert(hr >= 0, "Failed to signal D3D12 fence")

    if renderer.fence->GetCompletedValue() < renderer.fence_value {
        hr = renderer.fence->SetEventOnCompletion(renderer.fence_value, renderer.fence_event)
        assert(hr >= 0, "Failed to set D3D12 fence event")

        result := win.WaitForSingleObject(renderer.fence_event, win.INFINITE)
        assert(result == win.WAIT_OBJECT_0, "Failed while waiting for D3D12 fence")
    }
}

beginFrame :: proc(renderer: ^Renderer) {
    renderer.current_frame = renderer.swapchain3->GetCurrentBackBufferIndex()
    frame := &renderer.frame_contexts[renderer.current_frame]

    // Wait only if the GPU is still using this frame context.
    if frame.fence_value != 0 &&
       renderer.fence->GetCompletedValue() < frame.fence_value {
        hr := renderer.fence->SetEventOnCompletion(
            frame.fence_value,
            renderer.fence_event,
        )
        assert(hr >= 0, "Failed to set D3D12 fence event")

        result := win.WaitForSingleObject(renderer.fence_event, win.INFINITE)
        assert(result == win.WAIT_OBJECT_0, "Failed while waiting for D3D12 fence")
    }

    hr := frame.command_allocator->Reset()
    assert(hr >= 0, "Failed to reset D3D12 command allocator")

    hr = renderer.command_list->Reset(frame.command_allocator, nil)
    assert(hr >= 0, "Failed to reset D3D12 command list")

	renderer.command_list->SetGraphicsRootSignature(renderer.root_signature)
	renderer.command_list->SetPipelineState(renderer.pipeline_2d_state)

	descriptor_heaps := [1]^D3D12.IDescriptorHeap{renderer.srv_heap}
	renderer.command_list->SetDescriptorHeaps(1, &descriptor_heaps[0])
	renderer.command_list->SetGraphicsRootDescriptorTable(1, renderer.null_srv_gpu_handle)

	renderer.command_list->IASetPrimitiveTopology(.TRIANGLELIST)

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

    buffer_index := renderer.swapchain3->GetCurrentBackBufferIndex()
    buffer := renderer.back_buffers[buffer_index]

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
    rtv.ptr += D3D12.SIZE_T(u64(buffer_index) * u64(renderer.rtv_descriptor_size))

    renderer.command_list->OMSetRenderTargets(1, &rtv, win.FALSE, &renderer.dsv_handle)

    clear_color := CLEAR_COLOR
    renderer.command_list->ClearRenderTargetView(rtv, &clear_color, 0, nil)
	renderer.command_list->ClearDepthStencilView(renderer.dsv_handle, {.DEPTH}, 1.0, 0, 0, nil)
}

endFrame::proc(renderer: ^Renderer){
    buffer_index := renderer.swapchain3->GetCurrentBackBufferIndex()
    buffer := renderer.back_buffers[buffer_index]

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

    hr := renderer.command_list->Close()
    assert(hr >= 0, "Failed to close D3D12 command list")

    command_lists := [1]^D3D12.ICommandList{
        transmute(^D3D12.ICommandList)renderer.command_list,
    }
    renderer.command_queue->ExecuteCommandLists(1, &command_lists[0])

	renderer.fence_value += 1
    hr = renderer.command_queue->Signal(renderer.fence, renderer.fence_value)
    assert(hr >= 0, "Failed to signal D3D12 fence")

    renderer.frame_contexts[renderer.current_frame].fence_value = renderer.fence_value

    hr = renderer.swapchain->Present(PRESENT_ON_VSYNC, {})
    assert(hr >= 0, "Failed to present D3D12 frame")
}
PRESENT_ON_VSYNC :: 1

resize::proc(renderer: ^Renderer, width, height: u32){
    if width == 0 || height == 0{
        return
    }

    wait_for_gpu(renderer)

    for &buffer in renderer.back_buffers{
        if buffer != nil {
            buffer->Release()
            buffer = nil
        }
    }

    hr := renderer.swapchain->ResizeBuffers(BACK_BUFFER_COUNT, width, height, .R8G8B8A8_UNORM, {})
    assert(hr >= 0, "Failed to resize DX12 swap chain")

    renderer.viewport_width = width
    renderer.viewport_height = height
    recreateBackBufferViews(renderer)
    createDepthBuffer(renderer)
}

destroy::proc(renderer: ^Renderer){
	if renderer.command_queue != nil && renderer.fence != nil {
		wait_for_gpu(renderer)
	}
	for &entry in renderer.simple_text_cache {
		if entry.texture.resource != nil { entry.texture.resource->Release() }
		delete(entry.text)
	}
	delete(renderer.simple_text_cache)
	delete(renderer.free_srv_descriptors)
	if renderer.rectangle_batch.upload_buffer != nil { renderer.rectangle_batch.upload_buffer->Release() }
	if renderer.depth_buffer != nil { renderer.depth_buffer->Release() }
	for &buffer in renderer.back_buffers {
		if buffer != nil { buffer->Release(); buffer = nil }
	}
	if renderer.pipeline_3d_state != nil { renderer.pipeline_3d_state->Release() }
	if renderer.pipeline_2d_state != nil { renderer.pipeline_2d_state->Release() }
	if renderer.root_signature != nil { renderer.root_signature->Release() }
	if renderer.command_list != nil { renderer.command_list->Release() }
	for &frame in renderer.frame_contexts {
		if frame.command_allocator != nil { frame.command_allocator->Release() }
	}
	if renderer.rtv_heap != nil { renderer.rtv_heap->Release() }
	if renderer.dsv_heap != nil { renderer.dsv_heap->Release() }
	if renderer.srv_heap != nil { renderer.srv_heap->Release() }
	if renderer.fence != nil { renderer.fence->Release() }
	if renderer.fence_event != nil { win.CloseHandle(renderer.fence_event) }
	if renderer.simple_text_font_handle != nil { RemoveFontMemResourceEx(renderer.simple_text_font_handle) }
	if renderer.swapchain3 != nil { renderer.swapchain3->Release() }
	if renderer.swapchain != nil { renderer.swapchain->Release() }
	if renderer.command_queue != nil { renderer.command_queue->Release() }
	if renderer.device != nil { renderer.device->Release() }
	renderer^ = {}
}
