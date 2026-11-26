package main

import gx "graphics"
import game "game"
import win "core:sys/windows"

createDemoButtons::proc() -> [3]gx.Button {
    return [3]gx.Button{
        gx.Button{
            rect = gx.Rect2D{x = 100, y = 400, width = 180, height = 60, color = {0.2, 0.7, 0.3, 1}},
            callback = proc(game_state: ^game.GameState) {
                win.PostQuitMessage(0)
            },
        },
        gx.Button{
            rect = gx.Rect2D{x = 300, y = 400, width = 180, height = 60, color = {0.3, 0.5, 0.9, 1}},
        },
        gx.Button{
            rect = gx.Rect2D{x = 500, y = 400, width = 180, height = 60, color = {0.9, 0.4, 0.2, 1}},
        },
    }
}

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
