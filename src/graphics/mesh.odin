package graphics

import D3D12 "vendor:directx/d3d12"
import linalg "core:math/linalg"

FLOOR_GRID_HALF_EXTENT :: 16
FLOOR_GRID_HEIGHT :: 0.002

createFloorGrid :: proc(renderer: ^Renderer) -> Mesh {
	extent: f32 = FLOOR_GRID_HALF_EXTENT
	height: f32 = FLOOR_GRID_HEIGHT
	white := [4]f32{1, 1, 1, 1}
	up := [3]f32{0, 1, 0}
	vertices := [4]Vertex{
		{{-extent, height, -extent}, white, {}, 0, up},
		{{ extent, height, -extent}, white, {}, 0, up},
		{{ extent, height,  extent}, white, {}, 0, up},
		{{-extent, height,  extent}, white, {}, 0, up},
	}
	indices := [6]u32{0, 1, 2, 0, 2, 3}
	mesh, ok := createMesh(renderer, vertices[:], indices[:])
	assert(ok, "Failed to create floor grid mesh")
	return mesh
}

rotateMesh::proc(instance: ^MeshInstance, degrees_y: f32){
	angle_radians := degrees_y * f32(linalg.PI / 180.0)
	rotation := linalg.matrix4_rotate(
		angle_radians,
		linalg.Vector3f32{0, 1, 0},
	)

	instance.transform = instance.transform * rotation
}

createMesh::proc(renderer: ^Renderer, vertices: []Vertex, indices: []u32 = nil, topology: D3D12.PRIMITIVE_TOPOLOGY = .TRIANGLELIST) -> (mesh: Mesh, ok: bool){
	if len(vertices) == 0{
		return {}, false
	}

	vertex_bytes := u32(len(vertices) * size_of(Vertex))
	mesh.vertex_buffer = createUploadBuffer(renderer, raw_data(vertices), vertex_bytes)
	mesh.vertex_view = {
		BufferLocation = mesh.vertex_buffer->GetGPUVirtualAddress(),
		SizeInBytes = vertex_bytes,
		StrideInBytes = u32(size_of(Vertex)),
	}
	mesh.vertex_count = u32(len(vertices))
	mesh.topology = topology

	if len(indices) > 0{
		index_bytes := u32(len(indices) * size_of(u32))
		mesh.index_buffer = createUploadBuffer(renderer, raw_data(indices), index_bytes)
		mesh.index_view = {
			BufferLocation = mesh.index_buffer->GetGPUVirtualAddress(),
			SizeInBytes = index_bytes,
			Format = .R32_UINT,
		}
		mesh.index_count = u32(len(indices))
	}

	return mesh, true
}

// makeImage loads an embedded PNG and creates an aspect-correct textured plane.
makeImage::proc(renderer: ^Renderer, resource_name: string) -> MeshInstance {
	texture := loadPng(renderer, resource_name)
	width := f32(texture.width) / f32(texture.height)
	vertices := [4]Vertex{
		{{-width/2, -0.5, 0}, {1, 1, 1, 1}, {0, 1}, 1, {0, 0, -1}},
		{{-width/2,  0.5, 0}, {1, 1, 1, 1}, {0, 0}, 1, {0, 0, -1}},
		{{ width/2,  0.5, 0}, {1, 1, 1, 1}, {1, 0}, 1, {0, 0, -1}},
		{{ width/2, -0.5, 0}, {1, 1, 1, 1}, {1, 1}, 1, {0, 0, -1}},
	}
	indices := [6]u32{0, 1, 2, 0, 2, 3}
	mesh, ok := createMesh(renderer, vertices[:], indices[:])
	assert(ok, "Failed to create image mesh")
	return MeshInstance{mesh = mesh, transform = linalg.MATRIX4F32_IDENTITY, texture = texture}
}

createUploadBuffer::proc(renderer: ^Renderer, source: rawptr, byte_count: u32) -> ^D3D12.IResource{
	heap_properties := D3D12.HEAP_PROPERTIES{
		Type = .UPLOAD,
		CreationNodeMask = 1,
		VisibleNodeMask = 1,
	}
	resource_desc := D3D12.RESOURCE_DESC{
		Dimension = .BUFFER,
		Width = u64(byte_count),
		Height = 1,
		DepthOrArraySize = 1,
		MipLevels = 1,
		Format = .UNKNOWN,
		SampleDesc = {Count = 1, Quality = 0},
		Layout = .ROW_MAJOR,
	}

	resource: ^D3D12.IResource
	hr := renderer.device->CreateCommittedResource( &heap_properties, {}, &resource_desc, D3D12.RESOURCE_STATE_GENERIC_READ, nil, D3D12.IResource_UUID, transmute(^rawptr)(&resource))
	assert(hr >= 0, "Failed to create DX12 mesh upload buffer")

	read_range := D3D12.RANGE{Begin = 0, End = 0}
	mapped: rawptr
	hr = resource->Map(0, &read_range, &mapped)
	assert(hr >= 0, "Failed to map DX12 mesh upload buffer")
	copy(([^]u8)(mapped)[:int(byte_count)], ([^]u8)(source)[:int(byte_count)])
	resource->Unmap(0, nil)
	return resource
}

drawMesh::proc(frame: ^FrameState, mesh: Mesh){
	if mesh.vertex_buffer == nil || mesh.vertex_count == 0{
		return
	}

	vertex_view := mesh.vertex_view
	frame.command_list->IASetVertexBuffers(0, 1, &vertex_view)
	frame.command_list->IASetPrimitiveTopology(mesh.topology)
	if mesh.index_buffer != nil && mesh.index_count > 0{
		index_view := mesh.index_view
		frame.command_list->IASetIndexBuffer(&index_view)
		frame.command_list->DrawIndexedInstanced(mesh.index_count, 1, 0, 0, 0)
	} else{
		frame.command_list->DrawInstanced(mesh.vertex_count, 1, 0, 0)
	}
}

destroyMesh::proc(mesh: ^Mesh){
	if mesh.index_buffer != nil{
		mesh.index_buffer->Release()
		mesh.index_buffer = nil
	}
	if mesh.vertex_buffer != nil{
		mesh.vertex_buffer->Release()
		mesh.vertex_buffer = nil
	}
	mesh^ = {}
}
