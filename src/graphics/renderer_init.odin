package graphics

import win "core:sys/windows"
import DXGI "vendor:directx/dxgi"
import D3D12 "vendor:directx/d3d12"

DEFAULT_CAMERA_DISTANCE::14.5
BACK_BUFFER_COUNT::2
SRV_HEAP_CAPACITY::4096
FRAME_BUFFER_FORMAT::DXGI.FORMAT.R8G8B8A8_UNORM
DEPTH_BUFFER_FORMAT::DXGI.FORMAT.D32_FLOAT

DEFAULT_HEAP_PROPS::D3D12.HEAP_PROPERTIES{
	Type             = .DEFAULT,
	CreationNodeMask = 1,
	VisibleNodeMask  = 1,
}

DEFAULT_RASTERIZER_DESC::D3D12.RASTERIZER_DESC{
	FillMode              = .SOLID,
	CullMode              = .NONE,
	FrontCounterClockwise = win.FALSE,
	DepthBias             = 0,
	DepthBiasClamp        = 0,
	SlopeScaledDepthBias  = 0,
	DepthClipEnable       = win.TRUE,
	MultisampleEnable     = win.FALSE,
	AntialiasedLineEnable = win.FALSE,
	ForcedSampleCount     = 0,
	ConservativeRaster    = .OFF,
}

DEPTH_STENCIL_2D::D3D12.DEPTH_STENCIL_DESC{
	DepthEnable    = win.FALSE,
	DepthWriteMask = .ZERO,
	DepthFunc      = .ALWAYS,
	StencilEnable  = win.FALSE,
}

DEPTH_STENCIL_3D::D3D12.DEPTH_STENCIL_DESC{
	DepthEnable    = win.TRUE,
	DepthWriteMask = .ALL,
	DepthFunc      = .LESS,
	StencilEnable  = win.FALSE,
}

ALPHA_BLEND_DESC::D3D12.BLEND_DESC{
	AlphaToCoverageEnable  = win.FALSE,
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
		{},{},{},{},{},{},{},
	},
}

OPAQUE_BLEND_DESC::D3D12.BLEND_DESC{
	AlphaToCoverageEnable  = win.FALSE,
	IndependentBlendEnable = win.FALSE,
	RenderTarget = [8]D3D12.RENDER_TARGET_BLEND_DESC{
		{RenderTargetWriteMask = 0x0F},
		{},{},{},{},{},{},{},
	},
}

VERTEX_INPUT_ELEMENTS::[5]D3D12.INPUT_ELEMENT_DESC{
	{
		SemanticName         = "POSITION",
		Format               = .R32G32B32_FLOAT,
		InputSlot            = 0,
		AlignedByteOffset    = 0,
		InputSlotClass       = .PER_VERTEX_DATA,
		InstanceDataStepRate = 0,
	},
	{
		SemanticName         = "COLOR",
		Format               = .R32G32B32A32_FLOAT,
		InputSlot            = 0,
		AlignedByteOffset    = 12,
		InputSlotClass       = .PER_VERTEX_DATA,
		InstanceDataStepRate = 0,
	},
	{
		SemanticName         = "TEXCOORD",
		Format               = .R32G32_FLOAT,
		InputSlot            = 0,
		AlignedByteOffset    = 28,
		InputSlotClass       = .PER_VERTEX_DATA,
		InstanceDataStepRate = 0,
	},
	{
		SemanticName         = "TEXTURED",
		Format               = .R32_FLOAT,
		InputSlot            = 0,
		AlignedByteOffset    = 36,
		InputSlotClass       = .PER_VERTEX_DATA,
		InstanceDataStepRate = 0,
	},
	{
		SemanticName         = "NORMAL",
		Format               = .R32G32B32_FLOAT,
		InputSlot            = 0,
		AlignedByteOffset    = 40,
		InputSlotClass       = .PER_VERTEX_DATA,
		InstanceDataStepRate = 0,
	},
}

STATIC_LINEAR_CLAMP_SAMPLER::D3D12.STATIC_SAMPLER_DESC{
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

init::proc(hwnd: win.HWND, width, height: u32) -> Renderer{
	renderer: Renderer
	renderer.viewport_width = width
	renderer.viewport_height = height
	renderer.camera_distance = DEFAULT_CAMERA_DISTANCE
	renderer.camera_controls = DEFAULT_CAMERA_CONTROLS
	renderer.shader_tuning = DEFAULT_SHADER_TUNING

	createDevice(&renderer)
	createSwapChain(&renderer, hwnd, width, height)
	createBackBufferViews(&renderer)
	createDepthBuffer(&renderer)
	createCommandObjects(&renderer)
	createFence(&renderer)
	createRootSignature(&renderer)
	create2DPipelineState(&renderer)
	create3DPipelineState(&renderer)
	createNullSRV(&renderer)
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
		Format      = FRAME_BUFFER_FORMAT,
		Stereo      = win.FALSE,
		SampleDesc  = {Count = 1, Quality = 0},
		BufferUsage = {.RENDER_TARGET_OUTPUT},
		BufferCount = BACK_BUFFER_COUNT,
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
	renderer.rtv_heap, renderer.rtv_descriptor_size = createDescriptorHeap(renderer.device, .RTV, BACK_BUFFER_COUNT, {}, "Failed to create RTV descriptor heap")

	recreateBackBufferViews(renderer)
}

recreateBackBufferViews::proc(renderer: ^Renderer){
	start_handle: D3D12.CPU_DESCRIPTOR_HANDLE
	renderer.rtv_heap->GetCPUDescriptorHandleForHeapStart(&start_handle)

	for i in 0..<BACK_BUFFER_COUNT{
		hr := renderer.swapchain->GetBuffer(u32(i), D3D12.IResource_UUID, transmute(^rawptr)(&renderer.back_buffers[i]))
		assert(hr >= 0, "Failed to get swap-chain back buffer")

		handle := advanceCPUHandle(start_handle, renderer.rtv_descriptor_size, u32(i))
		renderer.device->CreateRenderTargetView(renderer.back_buffers[i], nil, handle)
	}
}

createDepthBuffer::proc(renderer: ^Renderer){
	if renderer.dsv_heap == nil{
		renderer.dsv_heap, _ = createDescriptorHeap(renderer.device, .DSV, 1, {}, "Failed to create depth-stencil descriptor heap")
		renderer.dsv_heap->GetCPUDescriptorHandleForHeapStart(&renderer.dsv_handle)
	}

	if renderer.depth_buffer != nil{
		renderer.depth_buffer->Release()
		renderer.depth_buffer = nil
	}

	heap_properties := DEFAULT_HEAP_PROPS

	resource_desc := D3D12.RESOURCE_DESC{
		Dimension        = .TEXTURE2D,
		Width            = u64(renderer.viewport_width),
		Height           = renderer.viewport_height,
		DepthOrArraySize = 1,
		MipLevels        = 1,
		Format           = DEPTH_BUFFER_FORMAT,
		SampleDesc       = {Count = 1, Quality = 0},
		Layout           = .UNKNOWN,
		Flags            = {.ALLOW_DEPTH_STENCIL},
	}

	clear_value: D3D12.CLEAR_VALUE
	clear_value.Format = DEPTH_BUFFER_FORMAT
	clear_value.DepthStencil = {Depth = 1.0, Stencil = 0}

	hr := renderer.device->CreateCommittedResource(&heap_properties, {}, &resource_desc, {.DEPTH_WRITE}, &clear_value, D3D12.IResource_UUID, transmute(^rawptr)(&renderer.depth_buffer))
	assert(hr >= 0, "Failed to create depth buffer")

	dsv_desc := D3D12.DEPTH_STENCIL_VIEW_DESC{
		Format        = DEPTH_BUFFER_FORMAT,
		ViewDimension = .TEXTURE2D,
		Flags         = {},
		Texture2D     = {MipSlice = 0},
	}

	renderer.device->CreateDepthStencilView(renderer.depth_buffer, &dsv_desc, renderer.dsv_handle)
}

createCommandObjects::proc(renderer: ^Renderer){
	for i in 0..<BACK_BUFFER_COUNT {
		hr := renderer.device->CreateCommandAllocator(
			.DIRECT,
			D3D12.ICommandAllocator_UUID,
			transmute(^rawptr)(&renderer.frame_contexts[i].command_allocator),
		)
		assert(hr >= 0, "Failed to create D3D12 command allocator")
	}

	hr := renderer.device->CreateCommandList(0, .DIRECT, renderer.frame_contexts[0].command_allocator, nil, D3D12.IGraphicsCommandList_UUID, transmute(^rawptr)(&renderer.command_list))
	assert(hr >= 0, "Failed to create D3D12 graphics command list")

	hr = renderer.command_list->Close()
	assert(hr >= 0, "Failed to close initial D3D12 command list")
}

createFence::proc(renderer: ^Renderer){
	hr := renderer.device->CreateFence(0, {}, D3D12.IFence_UUID, transmute(^rawptr)(&renderer.fence))
	assert(hr >= 0, "Failed to create D3D12 fence")

	renderer.fence_event = win.CreateEventW(nil, win.FALSE, win.FALSE, nil)
	assert(renderer.fence_event != nil, "Failed to create D3D12 fence event")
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
				RegisterSpace  = 0,
				Num32BitValues = 44,
			},
			ShaderVisibility = .VERTEX,
		},
		{
			ParameterType = .DESCRIPTOR_TABLE,
			DescriptorTable = {
				NumDescriptorRanges = 1,
				pDescriptorRanges   = &srv_range,
			},
			ShaderVisibility = .PIXEL,
		},
	}

	sampler := STATIC_LINEAR_CLAMP_SAMPLER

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

	if errors != nil{
		errors->Release()
	}
	assert(hr >= 0, "Failed to serialize DX12 root signature")
	defer serialized->Release()

	hr = renderer.device->CreateRootSignature(0, serialized->GetBufferPointer(), serialized->GetBufferSize(), D3D12.IRootSignature_UUID, transmute(^rawptr)(&renderer.root_signature))
	assert(hr >= 0, "Failed to create DX12 root signature")
}

create2DPipelineState::proc(renderer: ^Renderer){
	vertex_blob := compileShader(VERTEX_SHADER_SOURCE, "vertex.hlsl", "main", "vs_5_0")
	defer vertex_blob->Release()
	pixel_blob := compileShader(PIXEL_SHADER_SOURCE, "pixel.hlsl", "main", "ps_5_0")
	defer pixel_blob->Release()

	input_elements := VERTEX_INPUT_ELEMENTS
	desc := basePipelineDesc(renderer, vertex_blob, pixel_blob, &input_elements[0], u32(len(input_elements)))
	desc.BlendState = ALPHA_BLEND_DESC
	desc.DepthStencilState = DEPTH_STENCIL_2D

	hr := renderer.device->CreateGraphicsPipelineState(&desc, D3D12.IPipelineState_UUID, transmute(^rawptr)(&renderer.pipeline_2d_state))
	assert(hr >= 0, "Failed to create 2D graphics pipeline state")
}

create3DPipelineState::proc(renderer: ^Renderer){
	vertex_blob := compileShader(MESH_3D_VERTEX_SHADER_SOURCE, "mesh_3d_vertex.hlsl", "main", "vs_5_0")
	defer vertex_blob->Release()
	pixel_blob := compileShader(MESH_3D_PIXEL_SHADER_SOURCE, "mesh_3d_pixel.hlsl", "main", "ps_5_0")
	defer pixel_blob->Release()

	input_elements := VERTEX_INPUT_ELEMENTS
	desc := basePipelineDesc(renderer, vertex_blob, pixel_blob, &input_elements[0], u32(len(input_elements)))
	desc.BlendState = OPAQUE_BLEND_DESC
	desc.DepthStencilState = DEPTH_STENCIL_3D

	hr := renderer.device->CreateGraphicsPipelineState(&desc, D3D12.IPipelineState_UUID, transmute(^rawptr)(&renderer.pipeline_3d_state))
	assert(hr >= 0, "Failed to create 3D graphics pipeline state")
}

createNullSRV::proc(renderer: ^Renderer){
    renderer.srv_heap, renderer.srv_descriptor_size = createDescriptorHeap(renderer.device, .CBV_SRV_UAV, SRV_HEAP_CAPACITY, {.SHADER_VISIBLE}, "Failed to create shader resource descriptor heap")
	renderer.srv_descriptor_capacity = SRV_HEAP_CAPACITY

	cpu_handle: D3D12.CPU_DESCRIPTOR_HANDLE
	renderer.srv_heap->GetCPUDescriptorHandleForHeapStart(&cpu_handle)

	srv_desc := D3D12.SHADER_RESOURCE_VIEW_DESC{
		Format                  = FRAME_BUFFER_FORMAT,
		ViewDimension           = .TEXTURE2D,
		Shader4ComponentMapping = D3D12.ENCODE_SHADER_4_COMPONENT_MAPPING(0, 1, 2, 3),
		Texture2D = {
			MostDetailedMip     = 0,
			MipLevels           = 1,
			PlaneSlice          = 0,
			ResourceMinLODClamp = 0,
		},
	}
	renderer.device->CreateShaderResourceView(nil, &srv_desc, cpu_handle)

	renderer.srv_heap->GetGPUDescriptorHandleForHeapStart(&renderer.null_srv_gpu_handle)
	renderer.next_srv_descriptor = 1
}

basePipelineDesc::proc(renderer: ^Renderer, vs_blob, ps_blob: ^D3D12.IBlob, input_elements: ^D3D12.INPUT_ELEMENT_DESC, num_input_elements: u32) -> D3D12.GRAPHICS_PIPELINE_STATE_DESC{
	desc := D3D12.GRAPHICS_PIPELINE_STATE_DESC{
		pRootSignature = renderer.root_signature,
		VS = {
			pShaderBytecode = vs_blob->GetBufferPointer(),
			BytecodeLength  = vs_blob->GetBufferSize(),
		},
		PS = {
			pShaderBytecode = ps_blob->GetBufferPointer(),
			BytecodeLength  = ps_blob->GetBufferSize(),
		},
		SampleMask            = 0xFFFFFFFF,
		RasterizerState       = DEFAULT_RASTERIZER_DESC,
		InputLayout = {
			pInputElementDescs = input_elements,
			NumElements        = num_input_elements,
		},
		IBStripCutValue       = .DISABLED,
		PrimitiveTopologyType = .TRIANGLE,
		NumRenderTargets      = 1,
		SampleDesc            = {Count = 1, Quality = 0},
	}
	desc.RTVFormats[0] = FRAME_BUFFER_FORMAT
	return desc
}

createDescriptorHeap::proc(device: ^D3D12.IDevice, heap_type: D3D12.DESCRIPTOR_HEAP_TYPE, num_descriptors: u32, flags: D3D12.DESCRIPTOR_HEAP_FLAGS = {}, fail_msg: string = "Failed to create descriptor heap") -> (heap: ^D3D12.IDescriptorHeap, increment_size: u32){
	desc := D3D12.DESCRIPTOR_HEAP_DESC{
		Type           = heap_type,
		NumDescriptors = num_descriptors,
		Flags          = flags,
		NodeMask       = 0,
	}

	hr := device->CreateDescriptorHeap(&desc, D3D12.IDescriptorHeap_UUID, transmute(^rawptr)(&heap))
	assert(hr >= 0, fail_msg)

	return heap, device->GetDescriptorHandleIncrementSize(heap_type)
}

advanceCPUHandle::proc(handle: D3D12.CPU_DESCRIPTOR_HANDLE, increment_size: u32, index: u32 = 1) -> D3D12.CPU_DESCRIPTOR_HANDLE{
	out := handle
	out.ptr += D3D12.SIZE_T(u64(increment_size) * u64(index))
	return out
}
