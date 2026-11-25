package graphics
import D3D11 "vendor:directx/d3d11"

createMesh::proc(device: ^D3D11.IDevice, vertices: []Vertex, indices: []u32 = nil, topology: D3D11.PRIMITIVE_TOPOLOGY = .TRIANGLELIST,) -> (mesh: Mesh, ok: bool) {
    if len(vertices) == 0 {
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

    if len(indices) > 0 {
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

destroyMesh :: proc(mesh: ^Mesh) {
    if mesh.index_buffer != nil {
        mesh.index_buffer->Release()
        mesh.index_buffer = nil
    }
    if mesh.vertex_buffer != nil {
        mesh.vertex_buffer->Release()
        mesh.vertex_buffer = nil
    }
}
