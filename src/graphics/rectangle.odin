package graphics

import D3D11 "vendor:directx/d3d11"

Rect2D :: struct{
    x, y, width, height: f32,
    color: [4]f32,
}

queueRect::proc(renderer: ^Renderer, rect: Rect2D){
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
    appendRectangleVertices(renderer, vertices[:], nil)
}

queueTexturedRect::proc(renderer: ^Renderer, texture: ^D3D11.IShaderResourceView, rect: Rect2D){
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
    appendRectangleVertices(renderer, vertices[:], texture)
}

appendRectangleVertices::proc(renderer: ^Renderer, vertices: []Vertex, texture: ^D3D11.IShaderResourceView){
    if len(vertices) == 0 {
        return
    }

    needs_new_batch := len(renderer.rectangle_batches) == 0
    if !needs_new_batch {
        last_index := len(renderer.rectangle_batches) - 1
        last := &renderer.rectangle_batches[last_index]

        if texture != nil {
            if last.texture != nil && last.texture != texture {
                needs_new_batch = true
            } else {
                // Untextured vertices can share the first textured batch because
                // the pixel shader skips sampling when their textured flag is 0.
                last.texture = texture
            }
        }
    }

    if needs_new_batch {
        append(&renderer.rectangle_batches, Rectangle_Batch{
            first_vertex = u32(len(renderer.rectangle_vertices)),
            texture = texture,
        })
    }

    for vertex in vertices {
        append(&renderer.rectangle_vertices, vertex)
    }
    renderer.rectangle_batches[len(renderer.rectangle_batches)-1].vertex_count += u32(len(vertices))
}

ensureRectangleBufferCapacity::proc(renderer: ^Renderer, required: u32){
    if required <= renderer.rectangle_vertex_capacity{
        return
    }

    new_capacity := renderer.rectangle_vertex_capacity
    if new_capacity == 0{
        new_capacity = 256
    }
    for new_capacity < required{
        new_capacity *= 2
    }

    desc := D3D11.BUFFER_DESC{
        ByteWidth      = new_capacity * u32(size_of(Vertex)),
        Usage          = .DYNAMIC,
        BindFlags      ={.VERTEX_BUFFER},
        CPUAccessFlags ={.WRITE},
    }

    new_buffer: ^D3D11.IBuffer
    hr := renderer.device->CreateBuffer(&desc, nil, &new_buffer)
    assert(hr >= 0, "Failed to grow rectangle vertex buffer")

    if renderer.rectangle_vertex_buffer != nil{
        renderer.rectangle_vertex_buffer->Release()
    }
    renderer.rectangle_vertex_buffer = new_buffer
    renderer.rectangle_vertex_capacity = new_capacity
}

drawRectangleBatch::proc(renderer: ^Renderer){
    vertex_count := len(renderer.rectangle_vertices)
    if vertex_count == 0{
        return
    }

    ensureRectangleBufferCapacity(renderer, u32(vertex_count))

    resource := transmute(^D3D11.IResource)renderer.rectangle_vertex_buffer
    mapped: D3D11.MAPPED_SUBRESOURCE
    hr := renderer.device_context->Map(resource, 0, .WRITE_DISCARD,{}, &mapped)
    assert(hr >= 0, "Failed to map rectangle vertex buffer")

    gpu_vertices := ([^]Vertex)(mapped.pData)
    for i in 0..<vertex_count{
        gpu_vertices[i] = renderer.rectangle_vertices[i]
    }
    renderer.device_context->Unmap(resource, 0)

    stride := u32(size_of(Vertex))
    offset: u32 = 0
    renderer.device_context->IASetVertexBuffers(
        0, 1, &renderer.rectangle_vertex_buffer, &stride, &offset,
    )
    renderer.device_context->IASetPrimitiveTopology(.TRIANGLELIST)
    for batch in renderer.rectangle_batches {
        bindTexture(renderer, batch.texture)
        renderer.device_context->Draw(batch.vertex_count, batch.first_vertex)
    }
    // Drop the context's COM reference before short-lived text SRVs are released.
    bindTexture(renderer, nil)

    clear(&renderer.rectangle_vertices)
    clear(&renderer.rectangle_batches)
}
