package main

import gx "graphics"
import asset "assets"
import win "core:sys/windows"
import "core:unicode/utf16"

foreign import dwmapi "system:dwmapi.lib"

foreign dwmapi{
    DwmSetWindowAttribute :: proc "stdcall" (hwnd: win.HWND, attribute: u32, value: rawptr, value_size: u32) -> i32 ---
}

WINDOW_CLASS :: "Odin2DWindow"

runWindow::proc(title: string, width, height: i32, title_bar_color: i32 = 0, windowed_mode: i32 = 0, icon: win.HICON = nil){
    assert(width > 0 && height > 0, "Window width and height must be positive")
    assert(title_bar_color == 0 || title_bar_color == 1, "Title bar color must be 0 or 1")
    assert(windowed_mode == 0 || windowed_mode == 1, "Windowed mode must be 0 or 1")

    hwnd, window_width, window_height := createWindow(title, width, height, title_bar_color, windowed_mode, icon)

    dx12 := gx.dx12_init(hwnd, u32(window_width), u32(window_height))
    defer gx.dx12_destroy(&dx12)

    win.ShowWindow(hwnd, win.SW_SHOWDEFAULT)
    win.UpdateWindow(hwnd)

    msg: win.MSG
    running := true
    for running {
        for win.PeekMessageW(&msg, nil, 0, 0, win.PM_REMOVE) != win.FALSE {
            if msg.message == win.WM_QUIT {
                running = false
                break
            }
            if msg.message == win.WM_SIZE {
                width := u32(win.LOWORD(msg.lParam))
                height := u32(win.HIWORD(msg.lParam))
                gx.dx12_resize(&dx12, width, height)
            }
            win.TranslateMessage(&msg)
            win.DispatchMessageW(&msg)
        }

        if running {
            gx.dx12_render_clear_frame(&dx12)
            win.Sleep(16)
        }
    }
    /*
    renderer := gx.dx11_init(hwnd, u32(window_width), u32(window_height))
    defer gx.dx11_destroy(&renderer)

    assets := asset.init(renderer.device)
    defer asset.destroy(&assets)
    asset.loadPng(&assets, "BALTIMORE_PNG")

    tri_mesh, quad_mesh := createDemoMeshes(&renderer)
    defer gx.destroyMesh(&tri_mesh)
    defer gx.destroyMesh(&quad_mesh)
    meshes := []gx.Mesh{tri_mesh, quad_mesh}
    buttons := createDemoButtons()

    state := App_State{
        hwnd     = hwnd,
        renderer = &renderer,
        meshes   = meshes,
        buttons  = buttons[:],
        button_input = {pressed_button = -1},
        assets   = &assets,
    }
    win.SetWindowLongPtrW(hwnd, win.GWLP_USERDATA, win.LONG_PTR(uintptr(&state)))

    win.ShowWindow(hwnd, win.SW_SHOWDEFAULT)
    win.UpdateWindow(hwnd)

    runMessageLoop(&state) */
}

createWindow::proc(title: string, width, height: i32, title_bar_color, windowed_mode: i32, icon: win.HICON) -> (hwnd: win.HWND, window_width, window_height: i32){
    instance := win.HINSTANCE(win.GetModuleHandleW(nil))
    window_class := win.WNDCLASSW{
        lpfnWndProc = winProc,
        lpszClassName = win.L(WINDOW_CLASS),
        hInstance = instance,
        hCursor = win.LoadCursorA(nil, win.IDC_ARROW),
        hIcon = icon,
    }

    class := win.RegisterClassW(&window_class)

    style := win.WS_OVERLAPPEDWINDOW
    x, y := i32(win.CW_USEDEFAULT), i32(win.CW_USEDEFAULT)
    window_width, window_height = width, height
    if windowed_mode == 1{
        style = win.WS_POPUP
        x, y = 0, 0
        window_width = i32(win.GetSystemMetrics(0)) // SM_CXSCREEN
        window_height = i32(win.GetSystemMetrics(1)) // SM_CYSCREEN
    }

    title_wide := make([]u16, len(title)+1)
    defer delete(title_wide)
    title_wide_length := utf16.encode_string(title_wide[:len(title)], title)
    title_wide[title_wide_length] = 0

    hwnd = win.CreateWindowW(win.L(WINDOW_CLASS), cstring16(raw_data(title_wide)), style, x, y, window_width, window_height, nil, nil, instance, nil)
    assert(hwnd != nil, "Failed to create window")

    if windowed_mode == 0{
        setTitleBarColor(hwnd, title_bar_color)
    }

    return hwnd, window_width, window_height
}

setTitleBarColor::proc(hwnd: win.HWND, color: i32){
    caption_color: u32 = 0x00FFFFFF
    text_color: u32 = 0x00000000
    if color == 1{
        caption_color = 0x00000000
        text_color = 0x00FFFFFF
    }

    // DWMWA_CAPTION_COLOR = 35, DWMWA_TEXT_COLOR = 36.
    hr := DwmSetWindowAttribute(hwnd, 35, rawptr(&caption_color), u32(size_of(caption_color)))
    assert(hr >= 0, "Failed to set title bar color")
    hr = DwmSetWindowAttribute(hwnd, 36, rawptr(&text_color), u32(size_of(text_color)))
    assert(hr >= 0, "Failed to set title bar text color")
}

toggleFullscreen::proc(hwnd: win.HWND, state: ^App_State){
    if state.fullscreen{
        win.SetWindowLongPtrW(hwnd, win.GWL_STYLE, state.windowed_style)
        win.SetWindowPos(hwnd, nil, state.windowed_rect.left, state.windowed_rect.top, state.windowed_rect.right - state.windowed_rect.left, state.windowed_rect.bottom - state.windowed_rect.top, win.SWP_NOZORDER | win.SWP_NOOWNERZORDER | win.SWP_FRAMECHANGED)
        state.fullscreen = false
    } else{
        win.GetWindowRect(hwnd, &state.windowed_rect)
        state.windowed_style = win.GetWindowLongPtrW(hwnd, win.GWL_STYLE)
        monitor_width := win.GetSystemMetrics(win.SM_CXSCREEN)
        monitor_height := win.GetSystemMetrics(win.SM_CYSCREEN)
        win.SetWindowLongPtrW(hwnd, win.GWL_STYLE, win.LONG_PTR(win.WS_POPUP | win.WS_VISIBLE))
        win.SetWindowPos(hwnd, nil, 0, 0, monitor_width, monitor_height, win.SWP_NOZORDER | win.SWP_NOOWNERZORDER | win.SWP_FRAMECHANGED)
        state.fullscreen = true
    }
}
