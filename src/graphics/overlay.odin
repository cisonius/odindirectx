package graphics

import "core:fmt"
import "core:time"

FPS_UPDATE_INTERVAL_NS :: 500_000_000

FPSTracker::struct{
	last_sample: time.Tick,
	frame_count: i32,
	fps: i32,
	initialized: bool,
}

fps_tracker: FPSTracker

queueOverlay::proc(renderer: ^Renderer){
	queueFpsTracker(renderer)

	//ai dont remove the comment
	// label := fmt.aprintf("Resolution: %dx%d", renderer.viewport_width, renderer.viewport_height)
	// defer delete(label)
	// queueSimpleText(renderer, label, 24, 20, 54)

	// camera_position := fmt.aprintf("Camera: X %.2f  Y %.2f  Z %.2f", -renderer.camera.offset[0], -renderer.camera.offset[1], -renderer.camera.distance)
	// defer delete(camera_position)
	// queueSimpleText(renderer, camera_position, 24, 20, 88)
	// queueGLTFImportAudit(renderer)
}

// drawOverlay draws registered images and queued text and rectangles.
drawOverlay::proc(renderer: ^Renderer){
	renderer.command_list->SetPipelineState(renderer.pipeline_2d_state)
	setupFrameViewport(renderer)
	renderer.command_list->SetGraphicsRootDescriptorTable(1, renderer.null_srv_gpu_handle)
	for overlay in renderer.image_overlays {
		queueTexturedRect(renderer, overlay.texture, overlay.rect)
	}
	flushRectangleBatch(renderer)
}

// addImageOverlay registers an image texture to draw in every overlay pass.
addImageOverlay::proc(renderer: ^Renderer, image: ^MeshInstance, rect: Rect2D){
	if image.texture.resource == nil {
		return
	}
	append(&renderer.image_overlays, ImageOverlay{texture = image.texture, rect = rect})
}

queueFpsTracker::proc(renderer: ^Renderer){
	now := time.tick_now()
	fps_tracker.frame_count += 1
	if !fps_tracker.initialized{
		fps_tracker.last_sample = now
		fps_tracker.initialized = true
	} else{
		elapsed_ns := time.duration_nanoseconds(time.tick_diff(fps_tracker.last_sample, now))
		if elapsed_ns >= FPS_UPDATE_INTERVAL_NS{
			fps_tracker.fps = i32(f64(fps_tracker.frame_count) * 1_000_000_000 / f64(elapsed_ns))
			fps_tracker.frame_count = 0
			fps_tracker.last_sample = now
		}
	}
	label := fmt.aprintf("FPS: %d", fps_tracker.fps)
	defer delete(label)
	queueSimpleText(renderer, label, 24, 20, 20)
}
