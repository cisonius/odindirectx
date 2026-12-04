package graphics

import linalg "core:math/linalg"

demo_cube_rotation_radians: f32

draw::proc(renderer: ^Renderer, meshes: []Mesh){
	renderer.frame_index += 1

	queueOverlay(renderer)

	beginFrame(renderer)
	flushRectangleBatch(renderer)
	demo_cube_rotation_radians += 0.01
	view_projection := makeCubeViewProjection(renderer, demo_cube_rotation_radians)

    renderer.command_list->SetGraphicsRootSignature(renderer.root_signature)
    renderer.command_list->SetPipelineState(renderer.pipeline_3d_state)
    renderer.command_list->SetGraphicsRoot32BitConstants(0, 16, &view_projection[0, 0], 0)

	for mesh in meshes {
		drawMesh(renderer, mesh)
	}
	endFrame(renderer)
}

makeCubeViewProjection::proc(renderer: ^Renderer, spin_y: f32) -> linalg.Matrix4f32 {
    rotation_x := linalg.matrix4_rotate(
        f32(0.45),
        linalg.Vector3f32{1, 0, 0},
    )
    rotation_y := linalg.matrix4_rotate(
        spin_y,
        linalg.Vector3f32{0, 1, 0},
    )

    // With column vectors, apply X rotation, then Y rotation.
    model := rotation_y * rotation_x

    // Move the cube forward from the camera.
    view := linalg.matrix4_translate(
        linalg.Vector3f32{0, 0, 14.5},
    )

    aspect := f32(renderer.viewport_width) / f32(renderer.viewport_height)
    projection := linalg.matrix4_perspective(
        f32(1.0472), // 60 degrees, in radians
        aspect,
        f32(0.1),
        f32(100.0),
        false, // Keep +Z as forward.
    )

    // Odin's perspective helper uses -1..1 clip depth.
    // Remap that to Direct3D's 0..1 clip depth.
    depth_remap := linalg.MATRIX4F32_IDENTITY
    depth_remap[2, 2] = 0.5
    depth_remap[2, 3] = 0.5

    return depth_remap * projection * view * model
}
