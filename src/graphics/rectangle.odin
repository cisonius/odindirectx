package graphics

import D3D11 "vendor:directx/d3d11"

Rect2D::struct{
    x, y, width, height: f32,
    color: [4]f32,
}

queueRect::proc(batch: ^Vertex_Batch, rect: Rect2D){
    left   := rect.x
    top    := rect.y
    right  := rect.x + rect.width
    bottom := rect.y + rect.height

    vertices := [6]Vertex{
        {{left,  top,    0}, rect.color, {0, 0}, 0},
        {{right, top,    0}, rect.color, {0, 0}, 0},
        {{right, bottom, 0}, rect.color, {0, 0}, 0},
        {{left,  top,    0}, rect.color, {0, 0}, 0},
        {{right, bottom, 0}, rect.color, {0, 0}, 0},
        {{left,  bottom, 0}, rect.color, {0, 0}, 0},
    }
    appendRectangleVertices(batch, vertices[:], nil)
}

queueTexturedRect::proc(batch: ^Vertex_Batch, texture: ^D3D11.IShaderResourceView, rect: Rect2D){
    left   := rect.x
    top    := rect.y
    right  := rect.x + rect.width
    bottom := rect.y + rect.height

    white := [4]f32{1, 1, 1, 1}
    vertices := [6]Vertex{
        {{left,  top,    0}, white, {0, 0}, 1},
        {{right, top,    0}, white, {1, 0}, 1},
        {{right, bottom, 0}, white, {1, 1}, 1},
        {{left,  top,    0}, white, {0, 0}, 1},
        {{right, bottom, 0}, white, {1, 1}, 1},
        {{left,  bottom, 0}, white, {0, 1}, 1},
    }
    appendRectangleVertices(batch, vertices[:], texture)
}

appendRectangleVertices::proc(batch: ^Vertex_Batch, vertices: []Vertex, texture: ^D3D11.IShaderResourceView){
    if len(vertices) == 0{
        return
    }

    needs_new_batch := len(batch.commands) == 0
    if !needs_new_batch{
        last_index := len(batch.commands) - 1
        last := &batch.commands[last_index]

        if texture != nil{
            if last.texture != nil && last.texture != texture{
                needs_new_batch = true
            } else {
                // Untextured vertices can share the first textured batch because
                // the pixel shader skips sampling when their textured flag is 0.
                last.texture = texture
            }
        }
    }

    if needs_new_batch{
        append(&batch.commands, Rectangle_Batch{
            first_vertex = u32(len(batch.vertices)),
            texture = texture,
        })
    }

    for vertex in vertices {
        append(&batch.vertices, vertex)
    }
    batch.commands[len(batch.commands)-1].vertex_count += u32(len(vertices))
}

ensureVertexBufferCapacity::proc(renderer: ^Renderer, batch: ^Vertex_Batch, required: u32) {
    if required <= batch.gpu_capacity {
        return
    }

    new_capacity := batch.gpu_capacity
    if new_capacity == 0 {
        new_capacity = 256
    }
    for new_capacity < required {
        new_capacity *= 2
    }

    desc := D3D11.BUFFER_DESC{
        ByteWidth      = new_capacity * u32(size_of(Vertex)),
        Usage          = .DYNAMIC,
        BindFlags      = {.VERTEX_BUFFER},
        CPUAccessFlags = {.WRITE},
    }

    new_buffer: ^D3D11.IBuffer
    hr := renderer.device->CreateBuffer(&desc, nil, &new_buffer)
    assert(hr >= 0, "Failed to grow vertex buffer")

    if batch.gpu_buffer != nil {
        batch.gpu_buffer->Release()
    }

    batch.gpu_buffer = new_buffer
    batch.gpu_capacity = new_capacity
}

drawRectangleBatch::proc(renderer: ^Renderer, batch: ^Vertex_Batch){
    vertex_count := len(batch.vertices)
    if vertex_count == 0{
        return
    }

    ensureVertexBufferCapacity(renderer, batch, u32(vertex_count))

    resource := transmute(^D3D11.IResource)batch.gpu_buffer
    mapped: D3D11.MAPPED_SUBRESOURCE
    hr := renderer.device_context->Map(resource, 0, .WRITE_DISCARD,{}, &mapped)
    assert(hr >= 0, "Failed to map rectangle vertex buffer")

    gpu_vertices := ([^]Vertex)(mapped.pData)
    for i in 0..<vertex_count{
        gpu_vertices[i] = batch.vertices[i]
    }
    renderer.device_context->Unmap(resource, 0)

    stride := u32(size_of(Vertex))
    offset: u32 = 0
    renderer.device_context->IASetVertexBuffers(
        0, 1, &batch.gpu_buffer, &stride, &offset,
    )
    renderer.device_context->IASetPrimitiveTopology(.TRIANGLELIST)
    for command in batch.commands {
        bindTexture(renderer, command.texture)
        renderer.device_context->Draw(command.vertex_count, command.first_vertex)
    }
    // Drop the context's COM reference before short-lived text SRVs are released.
    bindTexture(renderer, nil)

    clear(&batch.vertices)
    clear(&batch.commands)
}
