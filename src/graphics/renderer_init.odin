package graphics

import win "core:sys/windows"
import DXGI "vendor:directx/dxgi"
import D3D12 "vendor:directx/d3d12"

init::proc(hwnd: win.HWND, width, height: u32) -> Renderer{
	renderer: Renderer
    renderer.viewport_width = width
	renderer.viewport_height = height
	renderer.camera_distance = 14.5

	createDevice(&renderer)
	createSwapChain(&renderer, hwnd, width, height)
	createBackBufferViews(&renderer)
    createDepthBuffer(&renderer)
	createCommandObjects(&renderer)
	createRootSignature(&renderer)
    create2DPipelineState(&renderer)
    create3DPipelineState(&renderer)
	createNullSRV(&renderer)
	createFence(&renderer)
	renderer.simple_text_font_handle = loadSimpleTextFont()

	return renderer
}

createDevice::proc(renderer: ^Renderer){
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

createSwapChain::proc(renderer: ^Renderer, hwnd: win.HWND, width, height: u32){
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

createBackBufferViews::proc(renderer: ^Renderer){
    heap_desc := D3D12.DESCRIPTOR_HEAP_DESC{
        Type           = .RTV,
		NumDescriptors = 3,
        Flags          = {},
        NodeMask       = 0,
    }

    hr := renderer.device->CreateDescriptorHeap(&heap_desc, D3D12.IDescriptorHeap_UUID, transmute(^rawptr)(&renderer.rtv_heap))
    assert(hr >= 0, "Failed to create RTV descriptor heap")

    renderer.rtv_descriptor_size =
        renderer.device->GetDescriptorHandleIncrementSize(.RTV)

    recreateBackBufferViews(renderer)
}

recreateBackBufferViews::proc(renderer: ^Renderer){
    handle: D3D12.CPU_DESCRIPTOR_HANDLE
    renderer.rtv_heap->GetCPUDescriptorHandleForHeapStart(&handle)

    for i in 0..<2 {
        hr := renderer.swapchain->GetBuffer(u32(i), D3D12.IResource_UUID, transmute(^rawptr)(&renderer.back_buffers[i]))
        assert(hr >= 0, "Failed to get swap-chain back buffer")

        renderer.device->CreateRenderTargetView(renderer.back_buffers[i], nil, handle)

        handle.ptr += D3D12.SIZE_T(u64(renderer.rtv_descriptor_size))
    }
}

createDepthBuffer::proc(renderer: ^Renderer) {
    if renderer.dsv_heap == nil{
        heap_desc := D3D12.DESCRIPTOR_HEAP_DESC{
            Type = .DSV,
            NumDescriptors = 1,
            Flags = {},
            NodeMask = 0,
        }

        hr := renderer.device->CreateDescriptorHeap(
            &heap_desc,
            D3D12.IDescriptorHeap_UUID,
            transmute(^rawptr)(&renderer.dsv_heap),
        )
        assert(hr >= 0, "Failed to create depth-stencil descriptor heap")

        renderer.dsv_heap->GetCPUDescriptorHandleForHeapStart(&renderer.dsv_handle)
    }

    if renderer.depth_buffer != nil{
        renderer.depth_buffer->Release()
        renderer.depth_buffer = nil
    }

    heap_properties := D3D12.HEAP_PROPERTIES{
        Type = .DEFAULT,
        CreationNodeMask = 1,
        VisibleNodeMask = 1,
    }

    resource_desc := D3D12.RESOURCE_DESC{
        Dimension = .TEXTURE2D,
        Width = u64(renderer.viewport_width),
        Height = renderer.viewport_height,
        DepthOrArraySize = 1,
        MipLevels = 1,
        Format = .D32_FLOAT,
        SampleDesc = {Count = 1, Quality = 0},
        Layout = .UNKNOWN,
        Flags = {.ALLOW_DEPTH_STENCIL},
    }

    clear_value := D3D12.CLEAR_VALUE{
        Format = .D32_FLOAT,
        DepthStencil = {Depth = 1.0, Stencil = 0},
    }

    hr := renderer.device->CreateCommittedResource(&heap_properties, {}, &resource_desc, {.DEPTH_WRITE}, &clear_value, D3D12.IResource_UUID, transmute(^rawptr)(&renderer.depth_buffer))
    assert(hr >= 0, "Failed to create depth buffer")

    dsv_desc := D3D12.DEPTH_STENCIL_VIEW_DESC{
        Format = .D32_FLOAT,
        ViewDimension = .TEXTURE2D,
        Flags = {},
        Texture2D = {MipSlice = 0},
    }

    renderer.device->CreateDepthStencilView(renderer.depth_buffer, &dsv_desc, renderer.dsv_handle)
}

createCommandObjects::proc(renderer: ^Renderer){
    hr := renderer.device->CreateCommandAllocator(.DIRECT, D3D12.ICommandAllocator_UUID, transmute(^rawptr)(&renderer.command_allocator))
    assert(hr >= 0, "Failed to create D3D12 command allocator")

    hr = renderer.device->CreateCommandList(0, .DIRECT, renderer.command_allocator, nil, D3D12.IGraphicsCommandList_UUID, transmute(^rawptr)(&renderer.command_list))
    assert(hr >= 0, "Failed to create D3D12 graphics command list")

    hr = renderer.command_list->Close()
    assert(hr >= 0, "Failed to close initial D3D12 command list")
}

createRootSignature::proc(renderer: ^Renderer){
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
				Num32BitValues = 16,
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

vertexInputElements2D::proc() -> [4]D3D12.INPUT_ELEMENT_DESC {
	return [4]D3D12.INPUT_ELEMENT_DESC{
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
}

create2DPipelineState::proc(renderer: ^Renderer){
	vertex_blob := compileShader(VERTEX_SHADER_SOURCE, "vertex.hlsl", "main", "vs_5_0")
	defer vertex_blob->Release()
	pixel_blob := compileShader(PIXEL_SHADER_SOURCE, "pixel.hlsl", "main", "ps_5_0")
	defer pixel_blob->Release()

	input_elements := vertexInputElements2D()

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

	hr := renderer.device->CreateGraphicsPipelineState(&desc, D3D12.IPipelineState_UUID, transmute(^rawptr)(&renderer.pipeline_2d_state))
	assert(hr >= 0, "Failed to create DX12 graphics pipeline state")
}

create3DPipelineState::proc(renderer: ^Renderer){
    vertex_blob := compileShader(MESH_3D_VERTEX_SHADER_SOURCE, "mesh_3d_vertex.hlsl", "main", "vs_5_0",)
    defer vertex_blob->Release()
    pixel_blob := compileShader(MESH_3D_PIXEL_SHADER_SOURCE, "mesh_3d_pixel.hlsl", "main", "ps_5_0",)
    defer pixel_blob->Release()

    input_elements := [4]D3D12.INPUT_ELEMENT_DESC{
        {
            SemanticName = "POSITION",
            Format = .R32G32B32_FLOAT,
            InputSlot = 0,
            AlignedByteOffset = 0,
            InputSlotClass = .PER_VERTEX_DATA,
            InstanceDataStepRate = 0,
        },
        {
            SemanticName = "COLOR",
            Format = .R32G32B32A32_FLOAT,
            InputSlot = 0,
            AlignedByteOffset = 12,
            InputSlotClass = .PER_VERTEX_DATA,
            InstanceDataStepRate = 0,
        },
        {
            SemanticName = "TEXCOORD",
            Format = .R32G32_FLOAT,
            InputSlot = 0,
            AlignedByteOffset = 28,
            InputSlotClass = .PER_VERTEX_DATA,
            InstanceDataStepRate = 0,
        },
        {
            SemanticName = "TEXTURED",
            Format = .R32_FLOAT,
            InputSlot = 0,
            AlignedByteOffset = 36,
            InputSlotClass = .PER_VERTEX_DATA,
            InstanceDataStepRate = 0,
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
        BlendState = {
            AlphaToCoverageEnable = win.FALSE,
            IndependentBlendEnable = win.FALSE,
            RenderTarget = [8]D3D12.RENDER_TARGET_BLEND_DESC{
                {RenderTargetWriteMask = 0x0F},
                {}, {}, {}, {}, {}, {}, {},
            },
        },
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
            DepthEnable = win.TRUE,
            DepthWriteMask = .ALL,
            DepthFunc = .LESS,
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
        transmute(^rawptr)(&renderer.pipeline_3d_state),
    )
    assert(hr >= 0, "Failed to create 3D graphics pipeline state")
}

createNullSRV::proc(renderer: ^Renderer){
    heap_desc := D3D12.DESCRIPTOR_HEAP_DESC{
        Type           = .CBV_SRV_UAV,
	NumDescriptors = 4096,
        Flags          = {.SHADER_VISIBLE},
        NodeMask       = 0,
    }

    hr := renderer.device->CreateDescriptorHeap(&heap_desc, D3D12.IDescriptorHeap_UUID, transmute(^rawptr)(&renderer.srv_heap))
    assert(hr >= 0, "Failed to create shader resource descriptor heap")

    renderer.srv_descriptor_size = renderer.device->GetDescriptorHandleIncrementSize(.CBV_SRV_UAV)
    renderer.srv_descriptor_capacity = 4096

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

createFence::proc(renderer: ^Renderer){
    hr := renderer.device->CreateFence(0, {}, D3D12.IFence_UUID, transmute(^rawptr)(&renderer.fence))
    assert(hr >= 0, "Failed to create D3D12 fence")

    renderer.fence_event = win.CreateEventW(nil, win.FALSE, win.FALSE, nil)
    assert(renderer.fence_event != nil, "Failed to create D3D12 fence event")
}
