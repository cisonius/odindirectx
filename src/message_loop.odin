package main

import gx "graphics"
import win "core:sys/windows"
import "base:runtime"
import game "game"

AppState::struct{
    hwnd: win.HWND,
    renderer: ^gx.Renderer,
    meshes:   []gx.MeshInstance,
    buttons:  []gx.Button,
    button_input: gx.Button_Input_State,
    loading: bool,
    fullscreen: bool,
    windowed_style: win.LONG_PTR,
    windowed_rect: win.RECT,
}

RESIZE_RENDER_TIMER :: win.UINT_PTR(1)

winProc::proc "stdcall" (hwnd: win.HWND, msg: win.UINT, w: win.WPARAM, l: win.LPARAM) -> win.LRESULT{
    context = runtime.default_context() // Win32 calls this with the system calling convention.
    if msg == win.WM_KEYDOWN && u32(w) == u32(win.VK_ESCAPE){
        win.PostMessageW(hwnd, win.WM_CLOSE, 0, 0)
        return 0
    }
    if gx.inputHandleWin32Message(msg, w, l){
        return 0
    }

    switch msg{
        case win.WM_SIZE:
            state := (^AppState)(uintptr(win.GetWindowLongPtrW(hwnd, win.GWLP_USERDATA)))
            if state != nil{
                width := u32(win.LOWORD(l))
                height := u32(win.HIWORD(l))
                gx.resize(state.renderer, width, height)
            }
            return 0
        case win.WM_ENTERSIZEMOVE:
            win.SetTimer(hwnd, RESIZE_RENDER_TIMER, 16, nil)
            return 0
        case win.WM_TIMER:
            if w == win.WPARAM(RESIZE_RENDER_TIMER){
                state := (^AppState)(uintptr(win.GetWindowLongPtrW(hwnd, win.GWLP_USERDATA)))
                if state != nil && !state.loading {
                    gx.draw(state.renderer, state.meshes)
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

pumpWindowMessages::proc() -> bool {
    msg: win.MSG
    running := true
    for win.PeekMessageW(&msg, nil, 0, 0, win.PM_REMOVE) != win.FALSE{
        if msg.message == win.WM_QUIT{
            runtime.exit(0)
        }
        win.TranslateMessage(&msg)
        win.DispatchMessageW(&msg)
    }
    return running
}

runMessageLoop::proc(state: ^AppState){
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

        if gx.wasKeyPressed(u32(win.VK_F11)){
            toggleFullscreen(state.hwnd, state)
        }

        client_rect: win.RECT
        if win.GetClientRect(state.hwnd, &client_rect) != win.FALSE{
            client_width := u32(client_rect.right - client_rect.left)
            client_height := u32(client_rect.bottom - client_rect.top)
            gx.handleButtonInput(state.buttons, &state.button_input, &game.global_state, client_width, client_height)
        }

        gx.draw(state.renderer, state.meshes)
    }
}
