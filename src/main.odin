package main

import win "core:sys/windows"
import gx "graphics"
import linalg "core:math/linalg"
import game "game"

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

    game.init()
    defer game.shutdown()

    state := AppState{
        hwnd = hwnd,
        renderer = &renderer,
        buttons = []gx.Button{{rect = gx.ADVANCE_BUTTON_RECT, callback = advanceActionButton}},
        button_input = {pressed_button = -1},
        loading = true,
    }
    loadingScreen(hwnd, &state, &renderer)

    state.loading = false
    runMessageLoop(&state)
}

advanceActionButton :: proc(game_state: ^game.GameState){
	game.advanceToNextAction()
}

loadingScreen::proc(hwnd: win.HWND, state: ^AppState, renderer: ^gx.Renderer){
    win.SetWindowLongPtrW(hwnd, win.GWLP_USERDATA, win.LONG_PTR(uintptr(state)))
    win.ShowWindow(hwnd, win.SW_SHOWDEFAULT)
    win.UpdateWindow(hwnd)
    toggleFullscreen(hwnd, state)

    gx.queueSimpleText(renderer, "Loading...", 40, 40, 32)
    gx.beginFrame(renderer)
    gx.flushRectangleBatch(renderer)
    gx.endFrame(renderer)
}
