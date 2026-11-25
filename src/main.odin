package main

import "core:fmt"
import win "core:sys/windows"

GREEN :: "\x1b[32m"
RESET :: "\x1b[0m"

console_attached: bool

main::proc(){
    console_attached = win.AttachConsole(0xFFFFFFFF) != win.FALSE
    if console_attached {
        fmt.println(GREEN, "DirectX2d starting...", RESET)
    }

    instance := win.HINSTANCE(win.GetModuleHandleW(nil))

    icon_handle := win.LoadImageW(instance, win.L("APP_ICON"), win.IMAGE_ICON, 64, 64, 0)
    assert(icon_handle != nil, "Failed to load embedded window icon")

    runWindow("Odin DirectX 2D Engine", 1920, 1080, 1, 0, win.HICON(icon_handle))
}