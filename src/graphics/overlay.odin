package graphics

import "core:fmt"
import "core:time"

FPS_UPDATE_INTERVAL_NS :: 500_000_000

FPSTracker::struct{
	last_sample: time.Tick,
	frame_count: i32,
	fps: i32,
	initialized: bool,
	camera_label: string,
}

fps_tracker: FPSTracker

queueOverlay::proc(renderer: ^Renderer){
	queueFpsTracker(renderer)
	queueImageOverlay(renderer)
	queueAdvanceButtonOverlay(renderer)
	queueActionBarOverlay(renderer)

	//ai dont remove the comment
	// label := fmt.aprintf("Resolution: %dx%d", renderer.swapchain.viewport_width, renderer.swapchain.viewport_height)
	// defer delete(label)
	// queueSimpleText(renderer, label, 24, 20, 54)

	// camera_position := fmt.aprintf("Camera: X %.2f  Y %.2f  Z %.2f", -renderer.camera.offset[0], -renderer.camera.offset[1], -renderer.camera.distance)
	// defer delete(camera_position)
	// queueSimpleText(renderer, camera_position, 24, 20, 88)
	// queueGLTFImportAudit(renderer)
}

queueAdvanceButtonOverlay::proc(renderer: ^Renderer){
	rect := ADVANCE_BUTTON_RECT
	queueRect(renderer, Rect2D{x = rect.x + 3, y = rect.y + 4, width = rect.width, height = rect.height, color = {0.08, 0.005, 0.015, 1}})
	queueRect(renderer, Rect2D{x = rect.x, y = rect.y, width = rect.width, height = rect.height, color = {0.62, 0.035, 0.075, 1}})
	queueRect(renderer, Rect2D{x = rect.x + 3, y = rect.y + 3, width = rect.width - 6, height = rect.height - 6, color = {0.22, 0.015, 0.04, 1}})
	queueRect(renderer, Rect2D{x = rect.x + 8, y = rect.y + 7, width = rect.width - 16, height = 2, color = {1, 0.18, 0.25, 1}})
	queueRect(renderer, Rect2D{x = rect.x + 8, y = rect.y + rect.height - 9, width = 18, height = 2, color = {1, 0.12, 0.22, 1}})
	queueRect(renderer, Rect2D{x = rect.x + rect.width - 26, y = rect.y + rect.height - 9, width = 18, height = 2, color = {1, 0.12, 0.22, 1}})
	queueSimpleText(renderer, "NEXT TURN", 18, rect.x + 20, rect.y + 22)
}

// drawOverlay draws images, text, and rectangles queued for this frame.
drawOverlay::proc(renderer: ^Renderer){
	renderer.frame.command_list->SetPipelineState(renderer.pipeline.state_2d)
	setupFrameViewport(renderer)
	renderer.frame.command_list->SetGraphicsRootDescriptorTable(1, renderer.srv_allocator.null_gpu_handle)
	flushRectangleBatch(renderer)
}

queueImageOverlay::proc(renderer: ^Renderer){
	for overlay in renderer.overlays.images{
		if overlay.image != nil && overlay.image.texture.resource != nil{
			queueTexturedRect(renderer, overlay.image.texture, overlay.rect)
		}
	}
}

queueFpsTracker::proc(renderer: ^Renderer){
	now := time.tick_now()
	fps_tracker.frame_count += 1
	if !fps_tracker.initialized{
		fps_tracker.last_sample = now
		fps_tracker.initialized = true
		fps_tracker.camera_label = formatCameraReadout(renderer, fps_tracker.fps)
	} else{
		elapsed_ns := time.duration_nanoseconds(time.tick_diff(fps_tracker.last_sample, now))
		if elapsed_ns >= FPS_UPDATE_INTERVAL_NS{
			fps_tracker.fps = i32(f64(fps_tracker.frame_count) * 1_000_000_000 / f64(elapsed_ns))
			fps_tracker.frame_count = 0
			fps_tracker.last_sample = now
			delete(fps_tracker.camera_label)
			fps_tracker.camera_label = formatCameraReadout(renderer, fps_tracker.fps)
		}
	}
	queueSimpleText(renderer, fps_tracker.camera_label, 24, 20, 20)
}

formatCameraReadout :: proc(renderer: ^Renderer, fps: i32) -> string {
	direction := cameraForward(renderer.camera)
	return fmt.aprintf("FPS %d | POS %.1f %.1f %.1f | DIR %.2f %.2f %.2f", fps,
		renderer.camera.position[0], renderer.camera.position[1], renderer.camera.position[2],
		direction[0], direction[1], direction[2])
}
