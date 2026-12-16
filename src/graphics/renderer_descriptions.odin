package graphics

import win "core:sys/windows"
import DXGI "vendor:directx/dxgi"
import D3D12 "vendor:directx/d3d12"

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

STATIC_POINT_CLAMP_SAMPLER::D3D12.STATIC_SAMPLER_DESC{
	Filter           = .MIN_MAG_MIP_POINT,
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
	ShaderRegister   = 1, // s1
	RegisterSpace    = 0,
	ShaderVisibility = .PIXEL,
}