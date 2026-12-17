package main

import win "core:sys/windows"
import gx "graphics"
import game "game"

TITLE :: "Odin DirectX Engine"
WIDTH :: 1920
HEIGHT :: 1080
DARK_TITLE_BAR :: 1

main::proc(){
    icon := loadEmbeddedIcon()
    hwnd := createWindow(TITLE, WIDTH, HEIGHT, DARK_TITLE_BAR, icon)

    renderer := gx.init(hwnd, WIDTH, HEIGHT)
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

ICON_BYTES::#load("../generated/icon/icon64.bin")

loadEmbeddedIcon::proc() -> win.HICON {
    assert(len(ICON_BYTES) > 0, "Preprocessed icon data is empty")
    icon := win.CreateIconFromResourceEx(transmute(win.PBYTE)raw_data(ICON_BYTES), win.DWORD(len(ICON_BYTES)), win.TRUE, 0x00030000, 64, 64, win.LR_DEFAULTCOLOR)
    assert(icon != nil, "Could not create icon from embedded ICO data")
    return icon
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
