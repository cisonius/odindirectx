package graphics

import "../game"

Button::struct{
    rect: Rect2D,
    callback: proc(game_state: ^game.GameState)
}

Button_Input_State::struct{
    pressed_button: int,
}

drawButtons::proc(renderer: ^Renderer, buttons: []Button, batch: ^Vertex_Batch){
    for button in buttons{
        queueRect(batch, button.rect)
    }
    drawRectangleBatch(renderer, batch)
}

handleButtonInput::proc(buttons: []Button, input: ^Button_Input_State, game_state: ^game.GameState, viewport_width, viewport_height: u32){
    if viewport_width == 0 || viewport_height == 0{
        return
    }

    hit_button := -1
    if wasMouseButtonPressed(.Left) || wasMouseButtonReleased(.Left){
        mouse_x, mouse_y := mousePosition()
        logical_x := f32(mouse_x) * LOGICAL_SIZE[0] / f32(viewport_width)
        logical_y := f32(mouse_y) * LOGICAL_SIZE[1] / f32(viewport_height)

        for i := len(buttons)-1; i >= 0; i -= 1{
            rect := buttons[i].rect
            if logical_x >= rect.x && logical_x < rect.x + rect.width && logical_y >= rect.y && logical_y < rect.y + rect.height{
                hit_button = i
                break
            }
        }
    }

    if wasMouseButtonPressed(.Left){
        input.pressed_button = hit_button
    }
    if wasMouseButtonReleased(.Left){
        pressed_button := input.pressed_button
        input.pressed_button = -1
        if pressed_button >= 0 && pressed_button == hit_button && pressed_button < len(buttons){
            callback := buttons[pressed_button].callback
            if callback != nil{
                callback(game_state)
            }
        }
    }
}
