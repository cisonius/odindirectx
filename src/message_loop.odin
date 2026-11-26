package main

import gx "graphics"
import asset "assets"
import win "core:sys/windows"
import "base:runtime"

App_State::struct{
    hwnd: win.HWND,
    renderer: ^gx.Renderer,
    meshes:   []gx.Mesh,
    buttons:  []gx.Button,
    assets:   ^asset.Manager,
    fullscreen: bool,
    windowed_style: win.LONG_PTR,
    windowed_rect: win.RECT,
}

RESIZE_RENDER_TIMER :: win.UINT_PTR(1)

winProc::proc "stdcall" (hwnd: win.HWND, msg: win.UINT, w: win.WPARAM, l: win.LPARAM) -> win.LRESULT{
    context = runtime.default_context() // Win32 calls this with the system calling convention.
    if gx.inputHandleWin32Message(msg, w, l){
        return 0
    }

    switch msg{
        case win.WM_SIZE:
            state := (^App_State)(uintptr(win.GetWindowLongPtrW(hwnd, win.GWLP_USERDATA)))
            if state != nil{
                width := u32(win.LOWORD(l))
                height := u32(win.HIWORD(l))
                gx.resizeViewport(state.renderer, width, height)
            }
            return 0
        case win.WM_ENTERSIZEMOVE:
            win.SetTimer(hwnd, RESIZE_RENDER_TIMER, 16, nil)
            return 0
        case win.WM_TIMER:
            if w == win.WPARAM(RESIZE_RENDER_TIMER) {
                state := (^App_State)(uintptr(win.GetWindowLongPtrW(hwnd, win.GWLP_USERDATA)))
                if state != nil {
                    gx.draw(state.renderer, state.meshes, state.buttons, state.assets)
                }
            }
            return 0
        case win.WM_EXITSIZEMOVE:
            win.KillTimer(hwnd, RESIZE_RENDER_TIMER)
            return 0
        case win.WM_DESTROY:
            win.PostQuitMessage(0)
            return 0
        case:
            return win.DefWindowProcW(hwnd, msg, w, l)
    }
}

runMessageLoop::proc(state: ^App_State){
    msg: win.MSG
    running := true

    for running{
        gx.inputBeginFrame()
        for win.PeekMessageW(&msg, nil, 0, 0, win.PM_REMOVE) != win.FALSE{
            if msg.message == win.WM_QUIT{
                running = false
                break
            }

            win.TranslateMessage(&msg)
            win.DispatchMessageW(&msg)
        }

        if !running{
            break
        }

        if gx.wasKeyPressed(u32(win.VK_F11)) {
            toggleFullscreen(state.hwnd, state)
        }
        if gx.wasKeyPressed(u32(win.VK_ESCAPE)){
            win.PostQuitMessage(0)
        }

        //handleInput(&game)
        //updateGame(&game, delta_time)
        gx.draw(state.renderer, state.meshes, state.buttons, state.assets)
    }
}
