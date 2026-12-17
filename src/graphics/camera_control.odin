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
    move_z_speed = 0.06,
    wheel_z_step = 0.1,
    min_z = 0.0,
    max_z = 5.0,
    min_x = -5.0,
    max_x = 5.0,
    min_y = -3.0,
    max_y = 3.0,
}

updateCameraControls::proc(camera: ^CameraState, controls: CameraControlBindings){
    if isKeyDown(controls.move_left)  { camera.offset[0] -= controls.pan_speed }
    if isKeyDown(controls.move_right) { camera.offset[0] += controls.pan_speed }
    if isKeyDown(controls.move_up)    { camera.offset[1] += controls.pan_speed }
    if isKeyDown(controls.move_down)  { camera.offset[1] -= controls.pan_speed }

    camera.offset[0] = min(max(camera.offset[0], -controls.max_x), -controls.min_x)
    camera.offset[1] = min(max(camera.offset[1], -controls.max_y), -controls.min_y)

    if isKeyDown(controls.move_z_negative) { camera.distance -= controls.move_z_speed }
    if isKeyDown(controls.move_z_positive) { camera.distance += controls.move_z_speed }

    wheel_delta := mouseWheelDelta()
    camera.distance -= f32(wheel_delta) / 120.0 * controls.wheel_z_step
    camera.distance = min(max(camera.distance, controls.min_z), controls.max_z)
}
