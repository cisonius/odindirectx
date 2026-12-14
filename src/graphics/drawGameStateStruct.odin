package graphics

import "../game"

queueActionBarOverlay :: proc(renderer: ^Renderer) {
    state, ok := game.viewGlobalState()
    if ok {
        queueRect(renderer, Rect2D{1600, 200, 100, 100, {0, 0, 1, 1}})
    }
}
