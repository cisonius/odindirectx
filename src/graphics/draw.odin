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

	for &instance in meshes {
		rotateMesh(&instance, 0.5)
	}

	queueOverlay(renderer)
	updateCameraZoom(renderer, mouseWheelDelta())

	beginFrame(renderer)
	flushRectangleBatch(renderer)
	view_projection := makeViewProjection(renderer)

    renderer.command_list->SetGraphicsRootSignature(renderer.root_signature)
    renderer.command_list->SetPipelineState(renderer.pipeline_3d_state)

	for &instance in meshes {
		model_view_projection := view_projection * instance.transform
		renderer.command_list->SetGraphicsRoot32BitConstants(0, 16, &model_view_projection[0, 0], 0)
		texture_handle := renderer.null_srv_gpu_handle
		if instance.texture.resource != nil {
			texture_handle = instance.texture.srv_gpu_handle
		}

		renderer.command_list->SetGraphicsRootDescriptorTable(1, texture_handle)
		drawMesh(renderer, instance.mesh)
	}

	endFrame(renderer)
}

makeViewProjection::proc(renderer: ^Renderer) -> linalg.Matrix4f32 {
    aspect := f32(renderer.viewport_width) / f32(renderer.viewport_height)
    projection := linalg.matrix4_perspective(f32(1.0472), aspect, f32(0.1), f32(100.0), false)

    // Odin's perspective helper uses -1..1 clip depth.
    // Remap that to Direct3D's 0..1 clip depth.
    depth_remap := linalg.MATRIX4F32_IDENTITY
    depth_remap[2, 2] = 0.5
    depth_remap[2, 3] = 0.5

	view := linalg.matrix4_translate(linalg.Vector3f32{0, 0, renderer.camera_distance})
	return depth_remap * projection * view
}

updateCameraZoom::proc(renderer: ^Renderer, wheel_delta: i32){
	// Win32 reports 120 units per wheel notch. Apply smaller increments for
	// high-resolution wheels while keeping the camera inside useful bounds.
	steps := f32(wheel_delta) / 120.0
	if steps > 0 {
		for _ in 0..<int(steps) {
			renderer.camera_distance *= 0.9
		}
		if steps < 1 {
			renderer.camera_distance *= 1.0 - 0.1 * steps
		}
	} else if steps < 0 {
		steps = -steps
		for _ in 0..<int(steps) {
			renderer.camera_distance /= 0.9
		}
		if steps < 1 {
			renderer.camera_distance /= 1.0 - 0.1 * steps
		}
	}
	renderer.camera_distance = min(max(renderer.camera_distance, 2.0), 80.0)
}
