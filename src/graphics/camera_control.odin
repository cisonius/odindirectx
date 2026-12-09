package graphics

CameraControlBindings::struct{
    move_left, move_right: u32,
    move_up, move_down: u32,
    move_z_negative, move_z_positive: u32,
    pan_speed: f32,
    move_z_speed: f32,
    wheel_z_step: f32,
    min_z, max_z: f32,
    min_x, max_x: f32,
    min_y, max_y: f32,
}

DEFAULT_CAMERA_CONTROLS :: CameraControlBindings{
    move_left = u32('A'), move_right = u32('D'),
    move_up = u32('W'), move_down = u32('S'),
    move_z_negative = u32('E'), move_z_positive = u32('Q'),
    pan_speed = 0.04,
    move_z_speed = 0.36,
    wheel_z_step = 0.1,
    min_z = 0.0,
    max_z = 5.0,
    min_x = -5.0,
    max_x = 5.0,
    min_y = -3.0,
    max_y = 3.0,
}

updateCameraControls::proc(renderer: ^Renderer, controls: CameraControlBindings){
    if isKeyDown(controls.move_left)  { renderer.camera.offset[0] -= controls.pan_speed }
    if isKeyDown(controls.move_right) { renderer.camera.offset[0] += controls.pan_speed }
    if isKeyDown(controls.move_up)    { renderer.camera.offset[1] += controls.pan_speed }
    if isKeyDown(controls.move_down)  { renderer.camera.offset[1] -= controls.pan_speed }

    renderer.camera.offset[0] = min(max(renderer.camera.offset[0], -controls.max_x), -controls.min_x)
    renderer.camera.offset[1] = min(max(renderer.camera.offset[1], -controls.max_y), -controls.min_y)

    if isKeyDown(controls.move_z_negative) { renderer.camera.distance -= controls.move_z_speed }
    if isKeyDown(controls.move_z_positive) { renderer.camera.distance += controls.move_z_speed }

    wheel_delta := mouseWheelDelta()
    renderer.camera.distance -= f32(wheel_delta) / 120.0 * controls.wheel_z_step
    renderer.camera.distance = min(max(renderer.camera.distance, controls.min_z), controls.max_z)
}
