package graphics

import win "core:sys/windows"

Mouse_Button::enum u16{
    Left,
    Right,
    Middle,
    X1,
    X2,
}

Input_State::struct{
    keys_down:       [256]bool,
    keys_pressed:    [256]bool,
    keys_released:   [256]bool,
    mouse_down:      [5]bool,
    mouse_pressed:   [5]bool,
    mouse_released:  [5]bool,
    mouse_x, mouse_y: i32,
    mouse_position_initialized: bool,
    mouse_delta_x, mouse_delta_y: i32,
    wheel_delta:     i32,
    horizontal_wheel_delta: i32,
    text:            [64]u16,
    text_count:      int,
}

input_state: Input_State

inputBeginFrame::proc(){
    for key in 0..<256{
        input_state.keys_pressed[key] = false
        input_state.keys_released[key] = false
    }
    for button in 0..<5{
        input_state.mouse_pressed[button] = false
        input_state.mouse_released[button] = false
    }

    input_state.mouse_delta_x = 0
    input_state.mouse_delta_y = 0
    input_state.wheel_delta = 0
    input_state.horizontal_wheel_delta = 0
    input_state.text_count = 0
}

inputHandleWin32Message::proc(msg: win.UINT, w: win.WPARAM, l: win.LPARAM) -> bool{
    switch msg{
    case win.WM_KEYDOWN, win.WM_SYSKEYDOWN:
        key := u32(w) & 0xFF
        if !input_state.keys_down[key]{
            input_state.keys_pressed[key] = true
        }
        input_state.keys_down[key] = true
        return msg == win.WM_KEYDOWN

    case win.WM_KEYUP, win.WM_SYSKEYUP:
        key := u32(w) & 0xFF
        if input_state.keys_down[key]{
            input_state.keys_released[key] = true
        }
        input_state.keys_down[key] = false
        return msg == win.WM_KEYUP

    case win.WM_CHAR:
        if input_state.text_count < len(input_state.text){
            input_state.text[input_state.text_count] = u16(w)
            input_state.text_count += 1
        }
        return true

    case win.WM_MOUSEMOVE:
        x := i32(i16(win.LOWORD(l)))
        y := i32(i16(win.HIWORD(l)))
        if input_state.mouse_position_initialized{
            input_state.mouse_delta_x += x - input_state.mouse_x
            input_state.mouse_delta_y += y - input_state.mouse_y
        }
        input_state.mouse_x = x
        input_state.mouse_y = y
        input_state.mouse_position_initialized = true
        return true

    case win.WM_LBUTTONDOWN:
        setMouseButton(.Left, true)
        return true
    case win.WM_LBUTTONUP:
        setMouseButton(.Left, false)
        return true
    case win.WM_RBUTTONDOWN:
        setMouseButton(.Right, true)
        return true
    case win.WM_RBUTTONUP:
        setMouseButton(.Right, false)
        return true
    case win.WM_MBUTTONDOWN:
        setMouseButton(.Middle, true)
        return true
    case win.WM_MBUTTONUP:
        setMouseButton(.Middle, false)
        return true
    case win.WM_XBUTTONDOWN:
        setMouseButton(xButtonFromWParam(w), true)
        return false
    case win.WM_XBUTTONUP:
        setMouseButton(xButtonFromWParam(w), false)
        return false

    case win.WM_MOUSEWHEEL:
        input_state.wheel_delta += i32(i16(win.HIWORD(w)))
        return true
    case win.WM_MOUSEHWHEEL:
        input_state.horizontal_wheel_delta += i32(i16(win.HIWORD(w)))
        return true

    case win.WM_KILLFOCUS:
        releaseAllInput()
        return false
    }

    return false
}

isKeyDown::proc(key: u32) -> bool{
    return key < 256 && input_state.keys_down[key]
}

wasKeyPressed::proc(key: u32) -> bool{
    return key < 256 && input_state.keys_pressed[key]
}

wasKeyReleased::proc(key: u32) -> bool{
    return key < 256 && input_state.keys_released[key]
}

isMouseButtonDown::proc(button: Mouse_Button) -> bool{
    return input_state.mouse_down[int(button)]
}

wasMouseButtonPressed::proc(button: Mouse_Button) -> bool{
    return input_state.mouse_pressed[int(button)]
}

wasMouseButtonReleased::proc(button: Mouse_Button) -> bool{
    return input_state.mouse_released[int(button)]
}

mousePosition::proc() -> (x, y: i32){
    return input_state.mouse_x, input_state.mouse_y
}

mouseMovement::proc() -> (delta_x, delta_y: i32){
    return input_state.mouse_delta_x, input_state.mouse_delta_y
}

mouseWheelDelta::proc() -> i32{
    return input_state.wheel_delta
}

mouseHorizontalWheelDelta::proc() -> i32{
    return input_state.horizontal_wheel_delta
}

typedCharacters::proc() -> []u16{
    return input_state.text[:input_state.text_count]
}

setMouseButton::proc(button: Mouse_Button, down: bool){
    index := int(button)
    if down{
        if !input_state.mouse_down[index]{
            input_state.mouse_pressed[index] = true
        }
    } else if input_state.mouse_down[index]{
        input_state.mouse_released[index] = true
    }
    input_state.mouse_down[index] = down
}

xButtonFromWParam::proc(w: win.WPARAM) -> Mouse_Button{
    if win.HIWORD(w) == 1{
        return .X1
    }
    return .X2
}

releaseAllInput::proc(){
    for key in 0..<256{
        if input_state.keys_down[key]{
            input_state.keys_released[key] = true
        }
        input_state.keys_down[key] = false
    }
    for button in 0..<5{
        if input_state.mouse_down[button]{
            input_state.mouse_released[button] = true
        }
        input_state.mouse_down[button] = false
    }
    input_state.mouse_position_initialized = false
}
