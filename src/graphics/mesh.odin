package graphics
import D3D11 "vendor:directx/d3d11"

createMesh::proc(device: ^D3D11.IDevice, vertices: []Vertex, indices: []u32 = nil, topology: D3D11.PRIMITIVE_TOPOLOGY = .TRIANGLELIST) -> (mesh: Mesh, ok: bool){
    if len(vertices) == 0{
        return {}, false
    }

    vb_desc := D3D11.BUFFER_DESC{
        ByteWidth = u32(len(vertices) * size_of(Vertex)),
        Usage     = .IMMUTABLE,
        BindFlags = {.VERTEX_BUFFER},
    }
    vb_data := D3D11.SUBRESOURCE_DATA{
        pSysMem = raw_data(vertices),
    }
    hr := device->CreateBuffer(&vb_desc, &vb_data, &mesh.vertex_buffer)
    assert(hr >= 0, "Failed to create vertex buffer")

    mesh.vertex_count = u32(len(vertices))
    mesh.topology = topology

    if len(indices) > 0{
        ib_desc := D3D11.BUFFER_DESC{
            ByteWidth = u32(len(indices) * size_of(u32)),
            Usage     = .IMMUTABLE,
            BindFlags = {.INDEX_BUFFER},
        }
        ib_data := D3D11.SUBRESOURCE_DATA{
            pSysMem = raw_data(indices),
        }
        hr = device->CreateBuffer(&ib_desc, &ib_data, &mesh.index_buffer)
        assert(hr >= 0, "Failed to create index buffer")
        mesh.index_count = u32(len(indices))
    }

    return mesh, true
}

drawMesh::proc(renderer: ^Renderer, mesh: Mesh){
    stride := u32(size_of(Vertex))
    offset: u32 = 0
    vertex_buffer := mesh.vertex_buffer

    renderer.device_context->IASetVertexBuffers(0, 1, &vertex_buffer, &stride, &offset)
    renderer.device_context->IASetPrimitiveTopology(mesh.topology)

    if mesh.index_buffer != nil && mesh.index_count > 0{
        renderer.device_context->IASetIndexBuffer(mesh.index_buffer, .R32_UINT, 0)
        renderer.device_context->DrawIndexed(mesh.index_count, 0, 0)
    } else{
        renderer.device_context->Draw(mesh.vertex_count, 0)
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
}
