package graphics

import win "core:sys/windows"
import DXGI "vendor:directx/dxgi"
import D3D12 "vendor:directx/d3d12"
import imgs "../images"

DX12_Rectangle_Command::struct {
	first_vertex: u32,
	vertex_count: u32,
	texture: D3D12.GPU_DESCRIPTOR_HANDLE,
}

DX12_Rectangle_Batch::struct {
	vertices: [dynamic]Vertex,
	commands: [dynamic]DX12_Rectangle_Command,
	upload_buffer: ^D3D12.IResource,
	gpu_capacity: u32,
}

DX12_Renderer::struct {
	device: ^D3D12.IDevice,
	command_queue: ^D3D12.ICommandQueue,
	swapchain: ^DXGI.ISwapChain1,
	swapchain3: ^DXGI.ISwapChain3,

	rtv_heap: ^D3D12.IDescriptorHeap,
	back_buffers: [2]^D3D12.IResource,
	rtv_descriptor_size: u32,
	
	command_allocator: ^D3D12.ICommandAllocator,
	command_list: ^D3D12.IGraphicsCommandList,

	fence: ^D3D12.IFence,
	fence_event: win.HANDLE,
	fence_value: u64,

	root_signature: ^D3D12.IRootSignature,
	pipeline_state: ^D3D12.IPipelineState,

	srv_heap: ^D3D12.IDescriptorHeap,
	null_srv_gpu_handle: D3D12.GPU_DESCRIPTOR_HANDLE,

    srv_descriptor_size: u32,
    srv_descriptor_capacity: u32,
    next_srv_descriptor: u32,

    image_texture: DX12_Texture,
    rectangle_batch: DX12_Rectangle_Batch,

	viewport_width, viewport_height: u32,
}

DX12_Texture::struct{
    resource: ^D3D12.IResource,
    srv_gpu_handle: D3D12.GPU_DESCRIPTOR_HANDLE,
    width, height: u32,
}

dx12_init::proc(hwnd: win.HWND, width, height: u32) -> DX12_Renderer{
	renderer: DX12_Renderer
    renderer.viewport_width = width
	renderer.viewport_height = height

	dx12_create_device(&renderer)
	dx12_create_swap_chain(&renderer, hwnd, width, height)
	dx12_create_back_buffer_views(&renderer)
	dx12_create_command_objects(&renderer)
	dx12_create_root_signature(&renderer)
	dx12_create_pipeline_state(&renderer)
	dx12_create_null_srv(&renderer)
	dx12_create_fence(&renderer)

    renderer.image_texture = dx12_load_png(&renderer, "BALTIMORE_PNG")

	return renderer
}

dx12_create_device::proc(renderer: ^DX12_Renderer){
    hr := D3D12.CreateDevice(nil, ._11_0, D3D12.IDevice_UUID, transmute(^rawptr)(&renderer.device))
	assert(hr >= 0, "Failed to create D3D12 device")

	queue_desc := D3D12.COMMAND_QUEUE_DESC{
		Type     = .DIRECT,
		Priority = 0,
		Flags    = {},
		NodeMask = 0,
	}
	hr = renderer.device->CreateCommandQueue(&queue_desc, D3D12.ICommandQueue_UUID, transmute(^rawptr)(&renderer.command_queue))
	assert(hr >= 0, "Failed to create D3D12 direct command queue")
}

dx12_create_swap_chain::proc(renderer: ^DX12_Renderer, hwnd: win.HWND, width, height: u32){
    factory: ^DXGI.IFactory2
    hr := DXGI.CreateDXGIFactory2({}, DXGI.IFactory2_UUID, transmute(^rawptr)(&factory))
    assert(hr >= 0, "Failed to create DXGI factory")
    defer factory->Release()

	desc := DXGI.SWAP_CHAIN_DESC1{
        Width       = width,
        Height      = height,
        Format      = .R8G8B8A8_UNORM,
        Stereo      = win.FALSE,
        SampleDesc  = {Count = 1, Quality = 0},
        BufferUsage = {.RENDER_TARGET_OUTPUT},
        BufferCount = 2,
        Scaling     = .STRETCH,
        SwapEffect  = .FLIP_DISCARD,
        AlphaMode   = .UNSPECIFIED,
        Flags       = {},
    }

	hr = factory->CreateSwapChainForHwnd(transmute(^DXGI.IUnknown)renderer.command_queue, hwnd, &desc, nil, nil, &renderer.swapchain)
    assert(hr >= 0, "Failed to create DX12 swap chain")

	hr = renderer.swapchain->QueryInterface(DXGI.ISwapChain3_UUID, transmute(^rawptr)(&renderer.swapchain3))
	assert(hr >= 0, "Failed to get DXGI swap-chain 3 interface")
}

dx12_create_back_buffer_views::proc(renderer: ^DX12_Renderer){
    heap_desc := D3D12.DESCRIPTOR_HEAP_DESC{
        Type           = .RTV,
        NumDescriptors = 2,
        Flags          = {},
        NodeMask       = 0,
    }

    hr := renderer.device->CreateDescriptorHeap(&heap_desc, D3D12.IDescriptorHeap_UUID, transmute(^rawptr)(&renderer.rtv_heap))
    assert(hr >= 0, "Failed to create RTV descriptor heap")

    renderer.rtv_descriptor_size =
        renderer.device->GetDescriptorHandleIncrementSize(.RTV)

    dx12_recreate_back_buffer_views(renderer)
}

dx12_recreate_back_buffer_views::proc(renderer: ^DX12_Renderer){
    handle: D3D12.CPU_DESCRIPTOR_HANDLE
    renderer.rtv_heap->GetCPUDescriptorHandleForHeapStart(&handle)

    for i in 0..<2 {
        hr := renderer.swapchain->GetBuffer(u32(i), D3D12.IResource_UUID, transmute(^rawptr)(&renderer.back_buffers[i]))
        assert(hr >= 0, "Failed to get swap-chain back buffer")

        renderer.device->CreateRenderTargetView(renderer.back_buffers[i], nil, handle)

        handle.ptr += D3D12.SIZE_T(u64(renderer.rtv_descriptor_size))
    }
}

dx12_create_command_objects::proc(renderer: ^DX12_Renderer){
    hr := renderer.device->CreateCommandAllocator(.DIRECT, D3D12.ICommandAllocator_UUID, transmute(^rawptr)(&renderer.command_allocator))
    assert(hr >= 0, "Failed to create D3D12 command allocator")

    hr = renderer.device->CreateCommandList(0, .DIRECT, renderer.command_allocator, nil, D3D12.IGraphicsCommandList_UUID, transmute(^rawptr)(&renderer.command_list))
    assert(hr >= 0, "Failed to create D3D12 graphics command list")

    hr = renderer.command_list->Close()
    assert(hr >= 0, "Failed to close initial D3D12 command list")
}

dx12_create_root_signature::proc(renderer: ^DX12_Renderer){
    srv_range := D3D12.DESCRIPTOR_RANGE{
        RangeType                         = .SRV,
        NumDescriptors                    = 1,
        BaseShaderRegister                = 0, // t0
        RegisterSpace                     = 0,
        OffsetInDescriptorsFromTableStart = 0,
    }

    parameters := [2]D3D12.ROOT_PARAMETER{
        {
			ParameterType = ._32BIT_CONSTANTS,
			Constants = {
				ShaderRegister = 0, // b0
				RegisterSpace = 0,
				Num32BitValues = 4,
			},
			ShaderVisibility = .VERTEX,
		},
        {
            ParameterType = .DESCRIPTOR_TABLE,
            DescriptorTable = {
                NumDescriptorRanges = 1,
                pDescriptorRanges = &srv_range,
            },
            ShaderVisibility = .PIXEL,
        },
    }

    sampler := D3D12.STATIC_SAMPLER_DESC{
        Filter           = .MIN_MAG_MIP_LINEAR,
        AddressU         = .CLAMP,
        AddressV         = .CLAMP,
        AddressW         = .CLAMP,
        MipLODBias       = 0,
        MaxAnisotropy    = 1,
        ComparisonFunc   = .NEVER,
        BorderColor      = .TRANSPARENT_BLACK,
        MinLOD           = 0,
        MaxLOD           = 3.402823e+38,
        ShaderRegister   = 0, // s0
        RegisterSpace    = 0,
        ShaderVisibility = .PIXEL,
    }

    desc := D3D12.ROOT_SIGNATURE_DESC{
        NumParameters     = u32(len(parameters)),
        pParameters       = &parameters[0],
        NumStaticSamplers = 1,
        pStaticSamplers   = &sampler,
        Flags             = {.ALLOW_INPUT_ASSEMBLER_INPUT_LAYOUT},
    }

    serialized: ^D3D12.IBlob
    errors: ^D3D12.IBlob
    hr := D3D12.SerializeRootSignature(&desc, ._1, &serialized, &errors)

    if errors != nil {
        errors->Release()
    }
    assert(hr >= 0, "Failed to serialize DX12 root signature")
    defer serialized->Release()

    hr = renderer.device->CreateRootSignature(
        0,
        serialized->GetBufferPointer(),
        serialized->GetBufferSize(),
        D3D12.IRootSignature_UUID,
        transmute(^rawptr)(&renderer.root_signature),
    )
    assert(hr >= 0, "Failed to create DX12 root signature")
}

dx12_create_pipeline_state::proc(renderer: ^DX12_Renderer){
	vertex_blob := compileShader(VERTEX_SHADER_SOURCE, "vertex.hlsl", "vs_5_0")
	defer vertex_blob->Release()
	pixel_blob := compileShader(PIXEL_SHADER_SOURCE, "pixel.hlsl", "ps_5_0")
	defer pixel_blob->Release()

	input_elements := [4]D3D12.INPUT_ELEMENT_DESC{
		{
			SemanticName = "POSITION", Format = .R32G32B32_FLOAT,
			InputSlot = 0, AlignedByteOffset = 0,
			InputSlotClass = .PER_VERTEX_DATA, InstanceDataStepRate = 0,
		},
		{
			SemanticName = "COLOR", Format = .R32G32B32A32_FLOAT,
			InputSlot = 0, AlignedByteOffset = 12,
			InputSlotClass = .PER_VERTEX_DATA, InstanceDataStepRate = 0,
		},
		{
			SemanticName = "TEXCOORD", Format = .R32G32_FLOAT,
			InputSlot = 0, AlignedByteOffset = 28,
			InputSlotClass = .PER_VERTEX_DATA, InstanceDataStepRate = 0,
		},
		{
			SemanticName = "TEXTURED", Format = .R32_FLOAT,
			InputSlot = 0, AlignedByteOffset = 36,
			InputSlotClass = .PER_VERTEX_DATA, InstanceDataStepRate = 0,
		},
	}

	blend := D3D12.BLEND_DESC{
		AlphaToCoverageEnable = win.FALSE,
		IndependentBlendEnable = win.FALSE,
		RenderTarget = [8]D3D12.RENDER_TARGET_BLEND_DESC{
			{
				BlendEnable           = win.TRUE,
				LogicOpEnable         = win.FALSE,
				SrcBlend              = .SRC_ALPHA,
				DestBlend             = .INV_SRC_ALPHA,
				BlendOp               = .ADD,
				SrcBlendAlpha         = .ONE,
				DestBlendAlpha        = .INV_SRC_ALPHA,
				BlendOpAlpha          = .ADD,
				LogicOp               = .NOOP,
				RenderTargetWriteMask = 0x0F,
			},
			{}, {}, {}, {}, {}, {}, {},
		},
	}

	desc := D3D12.GRAPHICS_PIPELINE_STATE_DESC{
		pRootSignature = renderer.root_signature,
		VS = {
			pShaderBytecode = vertex_blob->GetBufferPointer(),
			BytecodeLength = vertex_blob->GetBufferSize(),
		},
		PS = {
			pShaderBytecode = pixel_blob->GetBufferPointer(),
			BytecodeLength = pixel_blob->GetBufferSize(),
		},
		BlendState = blend,
		SampleMask = 0xFFFFFFFF,
		RasterizerState = {
			FillMode = .SOLID,
			CullMode = .NONE,
			FrontCounterClockwise = win.FALSE,
			DepthBias = 0,
			DepthBiasClamp = 0,
			SlopeScaledDepthBias = 0,
			DepthClipEnable = win.TRUE,
			MultisampleEnable = win.FALSE,
			AntialiasedLineEnable = win.FALSE,
			ForcedSampleCount = 0,
			ConservativeRaster = .OFF,
		},
		DepthStencilState = {
			DepthEnable = win.FALSE,
			DepthWriteMask = .ZERO,
			DepthFunc = .ALWAYS,
			StencilEnable = win.FALSE,
		},
		InputLayout = {
			pInputElementDescs = &input_elements[0],
			NumElements = u32(len(input_elements)),
		},
		IBStripCutValue = .DISABLED,
		PrimitiveTopologyType = .TRIANGLE,
		NumRenderTargets = 1,
		SampleDesc = {Count = 1, Quality = 0},
	}
	desc.RTVFormats[0] = .R8G8B8A8_UNORM

	hr := renderer.device->CreateGraphicsPipelineState(
		&desc,
		D3D12.IPipelineState_UUID,
		transmute(^rawptr)(&renderer.pipeline_state),
	)
	assert(hr >= 0, "Failed to create DX12 graphics pipeline state")
}

dx12_create_null_srv::proc(renderer: ^DX12_Renderer){
    heap_desc := D3D12.DESCRIPTOR_HEAP_DESC{
        Type           = .CBV_SRV_UAV,
        NumDescriptors = 64,
        Flags          = {.SHADER_VISIBLE},
        NodeMask       = 0,
    }

    hr := renderer.device->CreateDescriptorHeap(&heap_desc, D3D12.IDescriptorHeap_UUID, transmute(^rawptr)(&renderer.srv_heap))
    assert(hr >= 0, "Failed to create shader resource descriptor heap")

    renderer.srv_descriptor_size = renderer.device->GetDescriptorHandleIncrementSize(.CBV_SRV_UAV)
    renderer.srv_descriptor_capacity = 64

    cpu_handle: D3D12.CPU_DESCRIPTOR_HANDLE
    renderer.srv_heap->GetCPUDescriptorHandleForHeapStart(&cpu_handle)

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
    renderer.device->CreateShaderResourceView(nil, &srv_desc, cpu_handle)

    renderer.srv_heap->GetGPUDescriptorHandleForHeapStart(&renderer.null_srv_gpu_handle)

    renderer.next_srv_descriptor = 1
}

dx12_allocate_srv::proc(renderer: ^DX12_Renderer, cpu: ^D3D12.CPU_DESCRIPTOR_HANDLE, gpu: ^D3D12.GPU_DESCRIPTOR_HANDLE){
    assert(renderer.next_srv_descriptor < renderer.srv_descriptor_capacity, "DX12 SRV descriptor heap is full")

    renderer.srv_heap->GetCPUDescriptorHandleForHeapStart(cpu)
    renderer.srv_heap->GetGPUDescriptorHandleForHeapStart(gpu)

    offset := u64(renderer.next_srv_descriptor) * u64(renderer.srv_descriptor_size)

    cpu.ptr += D3D12.SIZE_T(offset)
    gpu.ptr += offset

    renderer.next_srv_descriptor += 1
}

dx12_queue_rect::proc(renderer: ^DX12_Renderer, rect: Rect2D) {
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

	dx12_append_rectangle_vertices(renderer, vertices[:], renderer.null_srv_gpu_handle)
}

dx12_queue_textured_rect::proc(renderer: ^DX12_Renderer, texture: DX12_Texture, rect: Rect2D){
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

	dx12_append_rectangle_vertices(renderer, vertices[:], texture.srv_gpu_handle)
}

dx12_append_rectangle_vertices::proc(renderer: ^DX12_Renderer, vertices: []Vertex, texture: D3D12.GPU_DESCRIPTOR_HANDLE){
	if len(vertices) == 0 {
		return
	}

	batch := &renderer.rectangle_batch
	needs_new_command := len(batch.commands) == 0
	if !needs_new_command {
		last := &batch.commands[len(batch.commands)-1]
		is_textured := texture.ptr != renderer.null_srv_gpu_handle.ptr
		last_is_textured := last.texture.ptr != renderer.null_srv_gpu_handle.ptr

		if is_textured {
			if last_is_textured && last.texture.ptr != texture.ptr {
				needs_new_command = true
			} else {
				last.texture = texture
			}
		}
	}

	if needs_new_command {
		append(&batch.commands, DX12_Rectangle_Command{
			first_vertex = u32(len(batch.vertices)),
			texture = texture,
		})
	}

	for vertex in vertices {
		append(&batch.vertices, vertex)
	}
	batch.commands[len(batch.commands)-1].vertex_count += u32(len(vertices))
}

dx12_ensure_rectangle_buffer_capacity::proc(renderer: ^DX12_Renderer, required_vertices: u32) {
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

dx12_flush_rectangle_batch::proc(renderer: ^DX12_Renderer) {
	batch := &renderer.rectangle_batch
	vertex_count := len(batch.vertices)
	if vertex_count == 0 {
		return
	}

	dx12_ensure_rectangle_buffer_capacity(renderer, u32(vertex_count))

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

dx12_load_png::proc(renderer: ^DX12_Renderer, resource_name: string) -> DX12_Texture{
    image := imgs.load_image_png(resource_name)
    defer imgs.destroy_image_data(&image)

    return dx12_create_texture_from_rgba(
        renderer,
        image.pixels,
        u32(image.width),
        u32(image.height),
    )
}

dx12_create_texture_from_rgba::proc(renderer: ^DX12_Renderer, pixels: [][4]u8, width, height: u32) -> DX12_Texture{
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

    dx12_wait_for_gpu(renderer)

    hr = renderer.command_allocator->Reset()
    assert(hr >= 0, "Failed to reset DX12 command allocator for texture upload")
    hr = renderer.command_list->Reset(renderer.command_allocator, nil)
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
    dx12_wait_for_gpu(renderer)
    upload_buffer->Release()

    cpu_srv: D3D12.CPU_DESCRIPTOR_HANDLE
    gpu_srv: D3D12.GPU_DESCRIPTOR_HANDLE
    dx12_allocate_srv(renderer, &cpu_srv, &gpu_srv)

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

    return DX12_Texture{
        resource = texture,
        srv_gpu_handle = gpu_srv,
        width = width,
        height = height,
    }
}

dx12_create_fence::proc(renderer: ^DX12_Renderer){
    hr := renderer.device->CreateFence(0, {}, D3D12.IFence_UUID, transmute(^rawptr)(&renderer.fence))
    assert(hr >= 0, "Failed to create D3D12 fence")

    renderer.fence_event = win.CreateEventW(nil, win.FALSE, win.FALSE, nil)
    assert(renderer.fence_event != nil, "Failed to create D3D12 fence event")
}

dx12_wait_for_gpu::proc(renderer: ^DX12_Renderer){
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

dx12_render_clear_frame::proc(renderer: ^DX12_Renderer) {
    dx12_wait_for_gpu(renderer)

    hr := renderer.command_allocator->Reset()
    assert(hr >= 0, "Failed to reset D3D12 command allocator")

    hr = renderer.command_list->Reset(renderer.command_allocator, nil)
    assert(hr >= 0, "Failed to reset D3D12 command list")

	renderer.command_list->SetGraphicsRootSignature(renderer.root_signature)
	renderer.command_list->SetPipelineState(renderer.pipeline_state)

	descriptor_heaps := [1]^D3D12.IDescriptorHeap{renderer.srv_heap}
	renderer.command_list->SetDescriptorHeaps(1, &descriptor_heaps[0])
	renderer.command_list->SetGraphicsRootDescriptorTable(1, renderer.null_srv_gpu_handle)

	renderer.command_list->IASetPrimitiveTopology(.TRIANGLELIST)

	viewport_constants := Viewport_Constants{
		viewport_size = {
			f32(renderer.viewport_width),
			f32(renderer.viewport_height),
		},
		logical_size = LOGICAL_SIZE,
	}

	renderer.command_list->SetGraphicsRoot32BitConstants(
		0,
		4,
		&viewport_constants,
		0,
	)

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

    renderer.command_list->OMSetRenderTargets(1, &rtv, win.FALSE, nil)

    clear_color := [4]f32{0.05, 0.08, 0.12, 1.0}
    renderer.command_list->ClearRenderTargetView(rtv, &clear_color, 0, nil)

	display_width: f32 = 300
	display_height := display_width * f32(renderer.image_texture.height) / f32(renderer.image_texture.width)
	dx12_queue_textured_rect(renderer, renderer.image_texture, Rect2D{
		x = 850,
		y = 100,
		width = display_width,
		height = display_height,
	})
	dx12_flush_rectangle_batch(renderer)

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

    hr = renderer.command_list->Close()
    assert(hr >= 0, "Failed to close D3D12 command list")

    command_lists := [1]^D3D12.ICommandList{
        transmute(^D3D12.ICommandList)renderer.command_list,
    }
    renderer.command_queue->ExecuteCommandLists(1, &command_lists[0])

    hr = renderer.swapchain->Present(1, {})
    assert(hr >= 0, "Failed to present D3D12 frame")
}

dx12_resize::proc(renderer: ^DX12_Renderer, width, height: u32) {
    if width == 0 || height == 0{
        return
    }

    dx12_wait_for_gpu(renderer)

    for &buffer in renderer.back_buffers{
        if buffer != nil {
            buffer->Release()
            buffer = nil
        }
    }

    hr := renderer.swapchain->ResizeBuffers(
        2,
        width,
        height,
        .R8G8B8A8_UNORM,
        {},
    )
    assert(hr >= 0, "Failed to resize DX12 swap chain")

    renderer.viewport_width = width
    renderer.viewport_height = height
    dx12_recreate_back_buffer_views(renderer)
}

dx12_set_viewport_size::proc(renderer: ^DX12_Renderer, width, height: u32){
	renderer.viewport_width = width
	renderer.viewport_height = height
}

dx12_destroy::proc(renderer: ^DX12_Renderer){
	if renderer.swapchain != nil {
		renderer.swapchain->Release()
		renderer.swapchain = nil
	}
	if renderer.command_queue != nil {
		renderer.command_queue->Release()
		renderer.command_queue = nil
	}
	if renderer.device != nil {
		renderer.device->Release()
		renderer.device = nil
	}
}
