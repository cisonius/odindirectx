package graphics

import win "core:sys/windows"
import DXGI "vendor:directx/dxgi"
import D3D12 "vendor:directx/d3d12"
import imgs "../images"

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
	gltf_audit: GLTFAuditState,
}

allocateSRV::proc(renderer: ^Renderer, cpu: ^D3D12.CPU_DESCRIPTOR_HANDLE, gpu: ^D3D12.GPU_DESCRIPTOR_HANDLE){
    renderer.srv_allocator.heap->GetCPUDescriptorHandleForHeapStart(cpu)
    renderer.srv_allocator.heap->GetGPUDescriptorHandleForHeapStart(gpu)

	descriptor_index: u32
	if len(renderer.srv_allocator.free_descriptors) > 0{
		descriptor_index = renderer.srv_allocator.free_descriptors[len(renderer.srv_allocator.free_descriptors)-1]
		pop(&renderer.srv_allocator.free_descriptors)
	} else{
		assert(renderer.srv_allocator.next_descriptor < renderer.srv_allocator.capacity, "DX12 SRV descriptor heap is full")
		descriptor_index = renderer.srv_allocator.next_descriptor
		renderer.srv_allocator.next_descriptor += 1
	}
	offset := u64(descriptor_index) * u64(renderer.srv_allocator.descriptor_size)

    cpu.ptr += D3D12.SIZE_T(offset)
    gpu.ptr += offset
}

loadPng::proc(renderer: ^Renderer, resource_name: string, generate_mipmaps: bool = false) -> Texture{
    image := imgs.load_prebuilt_image(resource_name)
    defer imgs.destroy_image_data(&image)

    return createTextureFromRGBA(renderer, image.pixels, u32(image.width), u32(image.height), generate_mipmaps)
}

createTextureFromRGBA::proc(renderer: ^Renderer, pixels: [][4]u8, width, height: u32, generate_mipmaps: bool = false) -> Texture{
    assert(width > 0 && height > 0, "DX12 texture dimensions must be positive")
    assert(len(pixels) == int(width) * int(height), "DX12 texture pixel count does not match dimensions")

    mip_levels := make([dynamic]TextureMipLevel)
    append(&mip_levels, TextureMipLevel{pixels = pixels, width = width, height = height})
    defer{
        for level in mip_levels[1:]{
            delete(level.pixels)
        }
        delete(mip_levels)
    }
    if generate_mipmaps{
        for mip_levels[len(mip_levels)-1].width > 1 || mip_levels[len(mip_levels)-1].height > 1{
            previous := mip_levels[len(mip_levels)-1]
            next_width := max(1, previous.width / 2)
            next_height := max(1, previous.height / 2)
            next_pixels := make([][4]u8, int(next_width * next_height))
            for y in 0..<next_height{
                for x in 0..<next_width{
                    sums := [4]u32{}
                    samples: u32 = 0
                    for oy in 0..<2 {
                        for ox in 0..<2{
                            source_x := x * 2 + u32(ox)
                            source_y := y * 2 + u32(oy)
                            if source_x >= previous.width || source_y >= previous.height do continue
                            color := previous.pixels[int(source_y * previous.width + source_x)]
                            for channel in 0..<4 { sums[channel] += u32(color[channel]) }
                            samples += 1
                        }
                    }
                    color: [4]u8
                    for channel in 0..<4 { color[channel] = u8(sums[channel] / samples) }
                    next_pixels[int(y * next_width + x)] = color
                }
            }
            append(&mip_levels, TextureMipLevel{pixels = next_pixels, width = next_width, height = next_height})
        }
    }

    texture_desc := D3D12.RESOURCE_DESC{
        Dimension        = .TEXTURE2D,
        Alignment        = 0,
        Width            = u64(width),
        Height           = height,
        DepthOrArraySize = 1,
        MipLevels        = u16(len(mip_levels)),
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

    layouts := make([]D3D12.PLACED_SUBRESOURCE_FOOTPRINT, len(mip_levels))
    defer delete(layouts)
    row_counts := make([]u32, len(mip_levels))
    defer delete(row_counts)
    row_sizes := make([]u64, len(mip_levels))
    defer delete(row_sizes)
    upload_size: u64
    renderer.device->GetCopyableFootprints(&texture_desc, 0, u32(len(mip_levels)), 0, &layouts[0], &row_counts[0], &row_sizes[0], &upload_size)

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
    for mip_index in 0..<len(mip_levels){
        level := mip_levels[mip_index]
        source_bytes := ([^]u8)(raw_data(level.pixels))[:len(level.pixels) * 4]
        row_bytes := int(row_sizes[mip_index])
        for row in 0..<int(row_counts[mip_index]){
            source_offset := row * int(level.width) * 4
            upload_offset := int(layouts[mip_index].Offset) + row * int(layouts[mip_index].Footprint.RowPitch)
            copy(upload_bytes[upload_offset:upload_offset + row_bytes], source_bytes[source_offset:source_offset + row_bytes])
        }
    }
    upload_buffer->Unmap(0, nil)

    wait_for_gpu(renderer)

    allocator := renderer.frame.contexts[renderer.frame.current].command_allocator
    hr = allocator->Reset()
    assert(hr >= 0, "Failed to reset DX12 command allocator for texture upload")
    hr = renderer.frame.command_list->Reset(allocator, nil)
    assert(hr >= 0, "Failed to reset DX12 command list for texture upload")

    for mip_index in 0..<len(mip_levels){
        destination := D3D12.TEXTURE_COPY_LOCATION{pResource = texture, Type = .SUBRESOURCE_INDEX, SubresourceIndex = u32(mip_index)}
        source := D3D12.TEXTURE_COPY_LOCATION{pResource = upload_buffer, Type = .PLACED_FOOTPRINT, PlacedFootprint = layouts[mip_index]}
        renderer.frame.command_list->CopyTextureRegion(&destination, 0, 0, 0, &source, nil)
    }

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
    renderer.frame.command_list->ResourceBarrier(1, &to_shader_resource)

    hr = renderer.frame.command_list->Close()
    assert(hr >= 0, "Failed to close DX12 texture upload command list")

    command_lists := [1]^D3D12.ICommandList{
        transmute(^D3D12.ICommandList)renderer.frame.command_list,
    }
    renderer.command_queue->ExecuteCommandLists(1, &command_lists[0])
    wait_for_gpu(renderer)
    upload_buffer->Release()

    cpu_srv: D3D12.CPU_DESCRIPTOR_HANDLE
    gpu_srv: D3D12.GPU_DESCRIPTOR_HANDLE
    allocateSRV(renderer, &cpu_srv, &gpu_srv)
	srv_heap_gpu_base: D3D12.GPU_DESCRIPTOR_HANDLE
	renderer.srv_allocator.heap->GetGPUDescriptorHandleForHeapStart(&srv_heap_gpu_base)
	descriptor_index := u32((gpu_srv.ptr - srv_heap_gpu_base.ptr) / u64(renderer.srv_allocator.descriptor_size))

    srv_desc := D3D12.SHADER_RESOURCE_VIEW_DESC{
        Format                  = .R8G8B8A8_UNORM,
        ViewDimension           = .TEXTURE2D,
        Shader4ComponentMapping = D3D12.ENCODE_SHADER_4_COMPONENT_MAPPING(0, 1, 2, 3),
        Texture2D = {
            MostDetailedMip = 0,
            MipLevels = u32(len(mip_levels)),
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
        mip_levels = u16(len(mip_levels)),
    }
}

releaseTexture::proc(renderer: ^Renderer, texture: ^Texture){
	if texture.resource != nil{
		texture.resource->Release()
		append(&renderer.srv_allocator.free_descriptors, texture.srv_descriptor_index)
	}
	texture^ = {}
}

queueRect::proc(renderer: ^Renderer, rect: Rect2D){
	left := rect.x
	top := rect.y
	right := rect.x + rect.width
	bottom := rect.y + rect.height

	vertices := [6]Vertex{
		{{left, top, 0}, rect.color, {0, 0}, 0, {0, 0, -1}},
		{{right, top, 0}, rect.color, {0, 0}, 0, {0, 0, -1}},
		{{right, bottom, 0}, rect.color, {0, 0}, 0, {0, 0, -1}},
		{{left, top, 0}, rect.color, {0, 0}, 0, {0, 0, -1}},
		{{right, bottom, 0}, rect.color, {0, 0}, 0, {0, 0, -1}},
		{{left, bottom, 0}, rect.color, {0, 0}, 0, {0, 0, -1}},
	}

	appendRectangleVertices(renderer, vertices[:], renderer.srv_allocator.null_gpu_handle)
}

queueTexturedRect::proc(renderer: ^Renderer, texture: Texture, rect: Rect2D){
	left := rect.x
	top := rect.y
	right := rect.x + rect.width
	bottom := rect.y + rect.height
	white := [4]f32{1, 1, 1, 1}

	vertices := [6]Vertex{
		{{left, top, 0}, white, {0, 0}, 1, {0, 0, -1}},
		{{right, top, 0}, white, {1, 0}, 1, {0, 0, -1}},
		{{right, bottom, 0}, white, {1, 1}, 1, {0, 0, -1}},
		{{left, top, 0}, white, {0, 0}, 1, {0, 0, -1}},
		{{right, bottom, 0}, white, {1, 1}, 1, {0, 0, -1}},
		{{left, bottom, 0}, white, {0, 1}, 1, {0, 0, -1}},
	}

	appendRectangleVertices(renderer, vertices[:], texture.srv_gpu_handle)
}

appendRectangleVertices::proc(renderer: ^Renderer, vertices: []Vertex, texture: D3D12.GPU_DESCRIPTOR_HANDLE){
	if len(vertices) == 0{
		return
	}

	batch := &renderer.rectangle_batch
	needs_new_command := len(batch.commands) == 0
	if !needs_new_command{
		last := &batch.commands[len(batch.commands)-1]
		needs_new_command = last.texture.ptr != texture.ptr
	}

	if needs_new_command{
		append(&batch.commands, RectangleCommand{
			first_vertex = u32(len(batch.vertices)),
			texture = texture,
		})
	}

	for vertex in vertices{
		append(&batch.vertices, vertex)
	}
	batch.commands[len(batch.commands)-1].vertex_count += u32(len(vertices))
}

ensureRectangleBufferCapacity::proc(renderer: ^Renderer, required_vertices: u32){
	batch := &renderer.rectangle_batch
	if required_vertices <= batch.gpu_capacity{
		return
	}

	new_capacity := batch.gpu_capacity
	if new_capacity == 0{
		new_capacity = 256
	}
	for new_capacity < required_vertices{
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

	if batch.upload_buffer != nil{
		batch.upload_buffer->Release()
	}
	batch.upload_buffer = new_buffer
	batch.gpu_capacity = new_capacity
}

flushRectangleBatch::proc(renderer: ^Renderer){
	batch := &renderer.rectangle_batch
	vertex_count := len(batch.vertices)
	if vertex_count == 0{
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
	renderer.frame.command_list->IASetVertexBuffers(0, 1, &vertex_view)
	renderer.frame.command_list->IASetPrimitiveTopology(.TRIANGLELIST)

	for command in batch.commands{
		renderer.frame.command_list->SetGraphicsRootDescriptorTable(1, command.texture)
		renderer.frame.command_list->DrawInstanced(command.vertex_count, 1, command.first_vertex, 0)
	}

	clear(&batch.vertices)
	clear(&batch.commands)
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

// destroy releases renderer resources. Call it after the last draw.
destroy::proc(renderer: ^Renderer){
	if renderer.command_queue != nil && renderer.frame.fence != nil {
		wait_for_gpu(renderer)
	}
	for &entry in renderer.text.cache{
		if entry.texture.resource != nil { entry.texture.resource->Release() }
		delete(entry.text)
	}
	delete(renderer.text.cache)
	delete(renderer.overlays.images)
	for &icon in renderer.overlays.character_icons{
		releaseTexture(renderer, &icon)
	}
	delete(renderer.overlays.character_icons)
	destroyGLTFImportAudit(renderer)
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
