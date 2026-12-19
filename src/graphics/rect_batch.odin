package graphics

import win "core:sys/windows"
import DXGI "vendor:directx/dxgi"
import D3D12 "vendor:directx/d3d12"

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

	appendRectangleVertices(&renderer.rectangle_batch, vertices[:], renderer.srv_allocator.null_gpu_handle)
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

	appendRectangleVertices(&renderer.rectangle_batch, vertices[:], texture.srv_gpu_handle)
}

queueTexturedRectUV::proc(renderer: ^Renderer, texture: Texture, rect: Rect2D, u0, v0, u1, v1: f32){
	left := rect.x
	top := rect.y
	right := rect.x + rect.width
	bottom := rect.y + rect.height
	white := [4]f32{1, 1, 1, 1}
	vertices := [6]Vertex{
		{{left, top, 0}, white, {u0, v0}, 1, {0, 0, -1}},
		{{right, top, 0}, white, {u1, v0}, 1, {0, 0, -1}},
		{{right, bottom, 0}, white, {u1, v1}, 1, {0, 0, -1}},
		{{left, top, 0}, white, {u0, v0}, 1, {0, 0, -1}},
		{{right, bottom, 0}, white, {u1, v1}, 1, {0, 0, -1}},
		{{left, bottom, 0}, white, {u0, v1}, 1, {0, 0, -1}},
	}
	appendRectangleVertices(&renderer.rectangle_batch, vertices[:], texture.srv_gpu_handle)
}

appendRectangleVertices::proc(batch: ^RectangleBatch, vertices: []Vertex, texture: D3D12.GPU_DESCRIPTOR_HANDLE){
	if len(vertices) == 0{
		return
	}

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