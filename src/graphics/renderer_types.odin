package graphics

import D3D12 "vendor:directx/d3d12"
import linalg "core:math/linalg"

CLEAR_COLOR :: [4]f32{0.0, 0.0, 0.0, 1.0}
PIXEL_RENDER_SCALE :: 2
PIXEL_HISTORY_WEIGHT :: 0.25
LOGICAL_SIZE :: [2]f32{1920, 1080}
MAX_CACHED_SIMPLE_TEXTS :: 256
SHADE_CLASS_TOON :: 0
SHADE_CLASS_GRID :: 3

Vertex::struct{
	position: [3]f32,
	color:    [4]f32,
	texcoord: [2]f32,
	textured: f32,
	normal:   [3]f32,
}

Rect2D::struct{
	x, y, width, height: f32,
	color: [4]f32,
}

Mesh::struct{
	vertex_buffer: ^D3D12.IResource,
	index_buffer:  ^D3D12.IResource,
	vertex_view:   D3D12.VERTEX_BUFFER_VIEW,
	index_view:    D3D12.INDEX_BUFFER_VIEW,
	vertex_count:  u32,
	index_count:   u32,
	topology:      D3D12.PRIMITIVE_TOPOLOGY,
}

MeshInstance::struct{
	mesh: Mesh,
	transform: linalg.Matrix4f32,
	texture: Texture,
	shade_class: f32,
}

ImageOverlay::struct{
	image: ^MeshInstance,
	rect: Rect2D,
}

MeshObject::struct{
	name: string,
	meshes: []MeshInstance,
}

Texture::struct{
    resource: ^D3D12.IResource,
    srv_gpu_handle: D3D12.GPU_DESCRIPTOR_HANDLE,
    srv_descriptor_index: u32,
    width, height: u32,
    mip_levels: u16,
}

TextureMipLevel::struct{
    pixels: [][4]u8,
    width, height: u32,
}

SimpleTextCacheEntry::struct{
	text: string,
	size: i32,
	width, height: i32,
	texture: Texture,
	last_used_frame: u64,
}

RectangleCommand::struct{
	first_vertex: u32,
	vertex_count: u32,
	texture: D3D12.GPU_DESCRIPTOR_HANDLE,
}

RectangleBatch::struct{
	vertices: [dynamic]Vertex,
	commands: [dynamic]RectangleCommand,
	upload_buffer: ^D3D12.IResource,
	gpu_capacity: u32,
}

ViewportConstants::struct{
	viewport_size: [2]f32,
	logical_size:  [2]f32,
}

PixelArtTargets::struct{
	scene_color: ^D3D12.IResource,
	history_color: ^D3D12.IResource,
	depth_buffer: ^D3D12.IResource,

	rtv_heap: ^D3D12.IDescriptorHeap,
	rtv_handle: D3D12.CPU_DESCRIPTOR_HANDLE,
	dsv_heap: ^D3D12.IDescriptorHeap,
	dsv_handle: D3D12.CPU_DESCRIPTOR_HANDLE,

	scene_srv_gpu_handle: D3D12.GPU_DESCRIPTOR_HANDLE,
	scene_srv_descriptor_index: u32,
	history_srv_gpu_handle: D3D12.GPU_DESCRIPTOR_HANDLE,
	history_srv_descriptor_index: u32,
	history_valid: bool,

	width, height: u32,
}

CameraState::struct{
	position: [3]f32,
	yaw, pitch: f32,
	controls: CameraControlBindings,
}
