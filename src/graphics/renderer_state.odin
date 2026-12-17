package graphics

import win "core:sys/windows"
import DXGI "vendor:directx/dxgi"
import D3D12 "vendor:directx/d3d12"

FrameContext::struct{
	command_allocator: ^D3D12.ICommandAllocator,
	fence_value: u64,
}

FrameState::struct{
	contexts: [BACK_BUFFER_COUNT]FrameContext,
	current: u32,
	command_list: ^D3D12.IGraphicsCommandList,
	fence: ^D3D12.IFence,
	fence_event: win.HANDLE,
	fence_value: u64,
}

SwapchainState::struct{
	swapchain: ^DXGI.ISwapChain1,
	swapchain3: ^DXGI.ISwapChain3,
	rtv_heap: ^D3D12.IDescriptorHeap,
	back_buffers: [BACK_BUFFER_COUNT]^D3D12.IResource,
	rtv_descriptor_size: u32,
	viewport_width, viewport_height: u32,
}

PipelineState::struct{
	root_signature: ^D3D12.IRootSignature,
	state_2d: ^D3D12.IPipelineState,
	state_3d: ^D3D12.IPipelineState,
	composite: ^D3D12.IPipelineState,
}

SRVAllocator::struct{
	heap: ^D3D12.IDescriptorHeap,
	null_gpu_handle: D3D12.GPU_DESCRIPTOR_HANDLE,
	descriptor_size: u32,
	capacity: u32,
	next_descriptor: u32,
	free_descriptors: [dynamic]u32,
}

TextState::struct{
	font_handle: win.HANDLE,
	cache: [dynamic]SimpleTextCacheEntry,
}

OverlayState::struct{
	images: [dynamic]ImageOverlay,
	character_icons: [dynamic]Texture,
}

AnimationState::struct{
	frame_index: u64,
	spin_paused: bool,
}

GLTFAuditState::struct{
	gltf_import: GLTFImportAudit,
	materials: [dynamic]GLTFMaterialAuditEntry,
}
