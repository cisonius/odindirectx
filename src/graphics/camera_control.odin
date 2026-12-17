package graphics

import linalg "core:math/linalg"
import math "core:math"

CameraControlBindings :: struct {
	move_left, move_right, move_forward, move_back: u32,
	move_speed, mouse_sensitivity: f32,
}

DEFAULT_CAMERA_CONTROLS :: CameraControlBindings{
	move_left = u32('A'), move_right = u32('D'),
	move_forward = u32('W'), move_back = u32('S'),
	move_speed = 0.12,
	mouse_sensitivity = 0.003,
}

updateCameraControls :: proc(camera: ^CameraState, controls: CameraControlBindings) {
	if isMouseButtonDown(.Right) || isMouseButtonDown(.Left) {
		delta_x, delta_y := mouseMovement()
		camera.yaw -= f32(delta_x) * controls.mouse_sensitivity
		camera.pitch -= f32(delta_y) * controls.mouse_sensitivity
		camera.pitch = min(max(camera.pitch, -1.45), 1.45)
	}

	// Follow the exact camera basis, projected onto the floor because height is locked.
	camera_forward := cameraForward(camera^)
	forward := [2]f32{camera_forward[0], camera_forward[2]}
	forward_length := math.sqrt(forward[0]*forward[0] + forward[1]*forward[1])
	if forward_length > 0.001 {
		forward[0] /= forward_length
		forward[1] /= forward_length
	}
	camera_right := cameraRight(camera^)
	right := [2]f32{camera_right[0], camera_right[2]}
	right_length := math.sqrt(right[0]*right[0] + right[1]*right[1])
	if right_length > 0.001 {
		right[0] /= right_length
		right[1] /= right_length
	}
	if isKeyDown(controls.move_forward) { camera.position[0] += forward[0] * controls.move_speed; camera.position[2] += forward[1] * controls.move_speed }
	if isKeyDown(controls.move_back) { camera.position[0] -= forward[0] * controls.move_speed; camera.position[2] -= forward[1] * controls.move_speed }
	if isKeyDown(controls.move_right) { camera.position[0] += right[0] * controls.move_speed; camera.position[2] += right[1] * controls.move_speed }
	if isKeyDown(controls.move_left) { camera.position[0] -= right[0] * controls.move_speed; camera.position[2] -= right[1] * controls.move_speed }
	camera.position[1] = 2.0
}

cameraForward :: proc(camera: CameraState) -> [3]f32 {
	direction := cameraRotation(camera) * linalg.Vector4f32{0, 0, 1, 0}
	return {direction[0], direction[1], direction[2]}
}

cameraRight :: proc(camera: CameraState) -> [3]f32 {
	direction := cameraRotation(camera) * linalg.Vector4f32{1, 0, 0, 0}
	return {direction[0], direction[1], direction[2]}
}

cameraRotation :: proc(camera: CameraState) -> linalg.Matrix4f32 {
	return linalg.matrix4_rotate(camera.yaw, linalg.Vector3f32{0, 1, 0}) *
		linalg.matrix4_rotate(camera.pitch, linalg.Vector3f32{1, 0, 0})
}

makeViewProjection :: proc(renderer: ^Renderer) -> linalg.Matrix4f32 {
	aspect := f32(renderer.swapchain.viewport_width) / f32(renderer.swapchain.viewport_height)
	projection := linalg.matrix4_perspective(f32(1.0472), aspect, f32(0.1), f32(1000.0), false)
	depth_remap := linalg.MATRIX4F32_IDENTITY
	depth_remap[2, 2] = 0.5
	depth_remap[2, 3] = 0.5
	eye := linalg.Vector3f32{renderer.camera.position[0], renderer.camera.position[1], renderer.camera.position[2]}
	camera_world := linalg.matrix4_translate(eye) * cameraRotation(renderer.camera)
	view := linalg.matrix4_inverse(camera_world)
	return depth_remap * projection * view
}
