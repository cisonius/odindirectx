package main

import win "core:sys/windows"
import gx "graphics"
import linalg "core:math/linalg"

TITLE :: "Odin DirectX Engine"
WIDTH :: 1920
HEIGHT :: 1080
DARK_TITLE_BAR :: 1

main::proc(){
    instance := win.HINSTANCE(win.GetModuleHandleW(nil))

    icon := win.HICON(win.LoadImageW(instance, win.L("APP_ICON"), win.IMAGE_ICON, 64, 64, 0))
    assert(icon != nil, "Failed to load embedded window icon")

    hwnd, window_width, window_height := createWindow(TITLE, WIDTH, HEIGHT, DARK_TITLE_BAR, icon)

    renderer := gx.init(hwnd, u32(window_width), u32(window_height))
    defer gx.destroy(&renderer)

    state := AppState{
        hwnd = hwnd,
        renderer = &renderer,
    }
    win.SetWindowLongPtrW(hwnd, win.GWLP_USERDATA, win.LONG_PTR(uintptr(&state)))
    win.ShowWindow(hwnd, win.SW_SHOWDEFAULT)
    win.UpdateWindow(hwnd)
    toggleFullscreen(hwnd, &state)

    gx.queueSimpleText(&renderer, "Loading...", 40, 40, 32)
    gx.beginFrame(&renderer)
    gx.flushRectangleBatch(&renderer)
    gx.endFrame(&renderer)

    acheron_meshes := gx.loadGLBMeshes(&renderer, "resources/models/acheron.glb")

    state.meshes = acheron_meshes[:]
    for &instance in state.meshes{
        instance.transform = linalg.matrix4_translate(linalg.Vector3f32{0, -1, 0})
    }

    defer{
        for &instance in state.meshes {
            gx.destroyMesh(&instance.mesh)
            gx.releaseTexture(&renderer, &instance.texture)
        }
        delete(acheron_meshes)
    }

    runMessageLoop(&state)
}
