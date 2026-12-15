package main

import gx "graphics"

createDemoCube::proc(renderer: ^gx.Renderer) -> gx.Mesh {
    vertices := []gx.Vertex{
        // Front face (z = -1)
        {{-1, -1, -1}, {1, 0, 0, 1}, {0, 0}, 0, {0, 0, -1}},
        {{-1,  1, -1}, {1, 0, 0, 1}, {0, 0}, 0, {0, 0, -1}},
        {{ 1,  1, -1}, {1, 0, 0, 1}, {0, 0}, 0, {0, 0, -1}},
        {{ 1, -1, -1}, {1, 0, 0, 1}, {0, 0}, 0, {0, 0, -1}},

        // Back face (z = +1)
        {{ 1, -1,  1}, {0, 1, 0, 1}, {0, 0}, 0, {0, 0, 1}},
        {{ 1,  1,  1}, {0, 1, 0, 1}, {0, 0}, 0, {0, 0, 1}},
        {{-1,  1,  1}, {0, 1, 0, 1}, {0, 0}, 0, {0, 0, 1}},
        {{-1, -1,  1}, {0, 1, 0, 1}, {0, 0}, 0, {0, 0, 1}},

        // Top face (y = +1)
        {{-1,  1, -1}, {0, 0, 1, 1}, {0, 0}, 0, {0, 1, 0}},
        {{-1,  1,  1}, {0, 0, 1, 1}, {0, 0}, 0, {0, 1, 0}},
        {{ 1,  1,  1}, {0, 0, 1, 1}, {0, 0}, 0, {0, 1, 0}},
        {{ 1,  1, -1}, {0, 0, 1, 1}, {0, 0}, 0, {0, 1, 0}},

        // Bottom face (y = -1)
        {{-1, -1,  1}, {1, 1, 0, 1}, {0, 0}, 0, {0, -1, 0}},
        {{-1, -1, -1}, {1, 1, 0, 1}, {0, 0}, 0, {0, -1, 0}},
        {{ 1, -1, -1}, {1, 1, 0, 1}, {0, 0}, 0, {0, -1, 0}},
        {{ 1, -1,  1}, {1, 1, 0, 1}, {0, 0}, 0, {0, -1, 0}},

        // Right face (x = +1)
        {{ 1, -1, -1}, {1, 0, 1, 1}, {0, 0}, 0, {1, 0, 0}},
        {{ 1,  1, -1}, {1, 0, 1, 1}, {0, 0}, 0, {1, 0, 0}},
        {{ 1,  1,  1}, {1, 0, 1, 1}, {0, 0}, 0, {1, 0, 0}},
        {{ 1, -1,  1}, {1, 0, 1, 1}, {0, 0}, 0, {1, 0, 0}},

        // Left face (x = -1)
        {{-1, -1,  1}, {0, 1, 1, 1}, {0, 0}, 0, {-1, 0, 0}},
        {{-1,  1,  1}, {0, 1, 1, 1}, {0, 0}, 0, {-1, 0, 0}},
        {{-1,  1, -1}, {0, 1, 1, 1}, {0, 0}, 0, {-1, 0, 0}},
        {{-1, -1, -1}, {0, 1, 1, 1}, {0, 0}, 0, {-1, 0, 0}},
    }

    indices := []u32{
         0,  1,  2,  0,  2,  3,
         4,  5,  6,  4,  6,  7,
         8,  9, 10,  8, 10, 11,
        12, 13, 14, 12, 14, 15,
        16, 17, 18, 16, 18, 19,
        20, 21, 22, 20, 22, 23,
    }

    cube, ok := gx.createMesh(renderer, vertices, indices)
    assert(ok, "Failed to create demo cube")
    return cube
}


    // acheron_meshes := gx.loadGLBMeshesWithWindowMsgPump(&renderer, "resources/models/acheron.glb", pumpWindowMessages)

    // for &instance in acheron_meshes {
    //     instance.transform = linalg.matrix4_translate(linalg.Vector3f32{0, -1, 0})
    // }

    // baltimore := gx.makeImage(&renderer, "BALTIMORE_PNG")
    // baltimore.transform = linalg.matrix4_translate(linalg.Vector3f32{-2, 0, 0})

    // baltimore_mesh_group := [1]gx.MeshInstance{baltimore}
    // baltimore_overlay_width := f32(240)
    // baltimore_overlay_height := baltimore_overlay_width * f32(baltimore.texture.height) / f32(baltimore.texture.width)
    // append(&renderer.image_overlays, gx.ImageOverlay{
    //     image = &baltimore_mesh_group[0],
    //     rect = {x = 40, y = 80, width = baltimore_overlay_width, height = baltimore_overlay_height},
    // })

    // scene_objects := make([dynamic]gx.MeshObject)
    //append(&scene_objects, gx.MeshObject{name = "Acheron", meshes = acheron_meshes[:]})
    // append(&scene_objects, gx.MeshObject{name = "Baltimore image", meshes = baltimore_mesh_group[:]})
    // state.objects = scene_objects[:]

    // defer{
    //     for &object in scene_objects{
    //         for &instance in object.meshes{
    //             gx.destroyMesh(&instance.mesh)
    //             gx.releaseTexture(&renderer, &instance.texture)
    //         }
    //     }
    //     delete(scene_objects)
    //     //delete(acheron_meshes)
    // }