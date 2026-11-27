package graphics

import "core:fmt"
import "core:time"
import DXGI "vendor:directx/dxgi"

FPS_UPDATE_INTERVAL_NS :: 500_000_000

FPS_Tracker::struct{
    last_sample: time.Tick,
    frame_count: i32,
    fps: i32,
    initialized: bool,
}

fps_tracker: FPS_Tracker

overlay::proc(renderer: ^Renderer){
    drawFpsTracker(renderer)
    drawScreenResTracker(renderer)
    drawRectangleBatch(renderer, &renderer.rectangle_batch)
}

drawFpsTracker::proc(renderer: ^Renderer) {
    now := time.tick_now()
    fps_tracker.frame_count += 1

    if !fps_tracker.initialized{
        fps_tracker.last_sample = now
        fps_tracker.initialized = true
    } else{
        elapsed_ns := time.duration_nanoseconds(time.tick_diff(fps_tracker.last_sample, now))
        if elapsed_ns >= FPS_UPDATE_INTERVAL_NS {
            fps_tracker.fps = i32(f64(fps_tracker.frame_count) * 1_000_000_000 / f64(elapsed_ns))
            fps_tracker.frame_count = 0
            fps_tracker.last_sample = now
        }
    }

    label := fmt.aprintf("FPS: %d", fps_tracker.fps)
    defer delete(label)
    drawSimpleText(renderer, label, 24, 20, 20)
}

drawScreenResTracker :: proc(renderer: ^Renderer) {
    desc: DXGI.SWAP_CHAIN_DESC
    if renderer.swapchain->GetDesc(&desc) == 0{
        label := fmt.tprintf("Resolution: %dx%d", desc.BufferDesc.Width, desc.BufferDesc.Height)
        drawSimpleText(renderer, label, 24, 20, 54)
    }
}
