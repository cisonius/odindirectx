package main

import "core:fmt"
import win "core:sys/windows"
import gx "graphics"
import linalg "core:math/linalg"

TITLE :: "Odin DirectX Engine"
WIDTH :: 1920
HEIGHT :: 1080
DARK_TITLE_BAR :: 1

GREEN :: "\x1b[32m"
RESET :: "\x1b[0m"

console_attached: bool

main::proc(){
    console_attached = win.AttachConsole(0xFFFFFFFF) != win.FALSE
    if console_attached {
        fmt.println(GREEN + "DirectX starting..." + RESET)
    }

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

    cube := createDemoCube(&renderer)
    cube_transform := linalg.matrix4_rotate(-0.45, linalg.Vector3f32{1, 0, 0})
    state.meshes = []gx.MeshInstance{{
        mesh = cube,
        transform = cube_transform
    }}
    defer gx.destroyMesh(&state.meshes[0].mesh)

    win.SetWindowLongPtrW(hwnd, win.GWLP_USERDATA, win.LONG_PTR(uintptr(&state)))
    win.ShowWindow(hwnd, win.SW_SHOWDEFAULT)
    win.UpdateWindow(hwnd)

    toggleFullscreen(hwnd, &state)
    runMessageLoop(&state)
}
