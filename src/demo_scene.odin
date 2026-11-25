package main

import gx "graphics"

createDemoMeshes::proc(renderer: ^gx.Renderer) -> (tri_mesh, quad_mesh: gx.Mesh){
    tri_verts := []gx.Vertex{
       {{640.0, 180.0, 0.0},{1.0, 0.0, 0.0, 1.0},{0, 0},0},
       {{960.0, 540.0, 0.0},{0.0, 1.0, 0.0, 1.0},{0, 0},0},
       {{320.0, 540.0, 0.0},{0.0, 0.0, 1.0, 1.0},{0, 0},0},
    }

    quad_verts := []gx.Vertex{
       {{512.0, 288.0, 0.0},{1.0, 1.0, 0.0, 1.0},{0, 0},0},
       {{768.0, 288.0, 0.0},{0.0, 1.0, 1.0, 1.0},{0, 0},0},
       {{768.0, 432.0, 0.0},{1.0, 0.0, 1.0, 1.0},{0, 0},0},
       {{512.0, 432.0, 0.0},{1.0, 1.0, 1.0, 1.0},{0, 0},0},
    }

    quad_indices := []u32{0, 1, 2, 0, 2, 3}

    tri_mesh, _  = gx.createMesh(renderer.device, tri_verts)
    quad_mesh, _ = gx.createMesh(renderer.device, quad_verts, quad_indices)
    return tri_mesh, quad_mesh
}
