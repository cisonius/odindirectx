package graphics

import linalg "core:math/linalg"
import "core:fmt"
import "core:time"

FRAME_TIMING_SAMPLE_NS :: 1_000_000_000

FrameTimingTracker::struct{
	sample_start: time.Tick,
	frame_count: i64,
	total_frame_time_ns: i64,
	total_present_time_ns: i64,
	initialized: bool,
}

frame_timing_tracker: FrameTimingTracker

draw::proc(renderer: ^Renderer, meshes: []MeshInstance){
	frame_start := time.tick_now()
	renderer.frame_index += 1

	if wasKeyPressed(u32(' ')) {
		renderer.spin_paused = !renderer.spin_paused
	}
	if !renderer.spin_paused {
		for &instance in meshes{
			rotateMesh(&instance, 0.5)
		}
	}

	updateShaderTuning(renderer)
	queueOverlay(renderer)
	updateCameraControls(renderer, renderer.camera_controls)

	beginFrame(renderer)
	flushRectangleBatch(renderer)
	view_projection := makeViewProjection(renderer)

    renderer.command_list->SetGraphicsRootSignature(renderer.root_signature)
    renderer.command_list->SetPipelineState(renderer.pipeline_3d_state)

	for &instance in meshes{
		model_view_projection := view_projection * instance.transform
		renderer.command_list->SetGraphicsRoot32BitConstants(0, 16, &model_view_projection[0, 0], 0)
		renderer.command_list->SetGraphicsRoot32BitConstants(0, 16, &instance.transform[0, 0], 16)
		shade_params := [4]f32{
			instance.shade_class,
			-renderer.camera_offset[0],
			-renderer.camera_offset[1],
			-renderer.camera_distance,
		}
		renderer.command_list->SetGraphicsRoot32BitConstants(0, 4, &shade_params[0], 32)
		tuning := renderer.shader_tuning
		lighting_params := [4]f32{
			tuning.toon_threshold,
			tuning.toon_softness,
			tuning.shadow_strength,
			tuning.skin_fill,
		}
		hair_params := [4]f32{tuning.hair_sheen, 0, 0, 0}
		renderer.command_list->SetGraphicsRoot32BitConstants(0, 4, &lighting_params[0], 36)
		renderer.command_list->SetGraphicsRoot32BitConstants(0, 4, &hair_params[0], 40)
		texture_handle := renderer.null_srv_gpu_handle
		if instance.texture.resource != nil{
			texture_handle = instance.texture.srv_gpu_handle
		}

		renderer.command_list->SetGraphicsRootDescriptorTable(1, texture_handle)
		drawMesh(renderer, instance.mesh)
	}

	endFrame(renderer)
}

makeViewProjection::proc(renderer: ^Renderer) -> linalg.Matrix4f32{
    aspect := f32(renderer.viewport_width) / f32(renderer.viewport_height)
    projection := linalg.matrix4_perspective(f32(1.0472), aspect, f32(0.1), f32(100.0), false)

    // Odin's perspective helper uses -1..1 clip depth.
    // Remap that to Direct3D's 0..1 clip depth.
    depth_remap := linalg.MATRIX4F32_IDENTITY
    depth_remap[2, 2] = 0.5
    depth_remap[2, 3] = 0.5

	view := linalg.matrix4_translate(linalg.Vector3f32{renderer.camera_offset[0], renderer.camera_offset[1], renderer.camera_distance})
	return depth_remap * projection * view
}
