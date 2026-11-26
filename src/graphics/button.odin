package graphics

import "../game"

Button::struct{
    rect: Rect2D,
    callback: proc(game_state: ^game.GameState)
}

drawButtons::proc(renderer: ^Renderer, buttons: []Button, batch: ^Vertex_Batch){
    for button in buttons{
        queueRect(batch, button.rect)
    }
    drawRectangleBatch(renderer, batch)
}