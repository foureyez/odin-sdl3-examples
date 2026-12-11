package examples

import "core:math"
import "core:math/linalg"
import sdl "vendor:sdl3"

// Flies a first person camera around the instanced car grid, rendered with 4x MSAA.
// WASD to move, Space/Left Shift to go up/down, hold the right mouse button and move the mouse to look around.
camera_controls :: proc() {
	sample_count := sdl.GPUSampleCount._4
	swapchain_format := sdl.GetGPUSwapchainTextureFormat(ctx.device, ctx.window)
	if !sdl.GPUTextureSupportsSampleCount(ctx.device, swapchain_format, sample_count) {
		sample_count = ._1
	}
	scene := create_car_grid(sample_count)

	MOVE_SPEED :: 10 // units per second
	LOOK_SENSITIVITY :: 0.003 // radians per pixel
	MAX_PITCH :: math.PI / 2 - 0.01

	position := [3]f32{0, 3, 35}
	yaw, pitch: f32 // radians, yaw 0 looks along -Z
	looking := false

	for handle_events() {
		frame := begin_frame() or_continue

		if right_held := .RIGHT in sdl.GetMouseState(nil, nil); right_held != looking {
			looking = right_held
			_ = sdl.SetWindowRelativeMouseMode(ctx.window, looking)
		} else if looking {
			yaw -= ctx.mouse_delta.x * LOOK_SENSITIVITY
			pitch = clamp(pitch - ctx.mouse_delta.y * LOOK_SENSITIVITY, -MAX_PITCH, MAX_PITCH)
		}

		forward := [3]f32{-math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch)}
		right := linalg.normalize(linalg.cross(forward, [3]f32{0, 1, 0}))
		move: [3]f32
		if key_down(.W) do move += forward
		if key_down(.S) do move -= forward
		if key_down(.D) do move += right
		if key_down(.A) do move -= right
		if key_down(.SPACE) do move.y += 1
		if key_down(.LSHIFT) do move.y -= 1
		if move != 0 {
			position += linalg.normalize(move) * MOVE_SPEED * frame.delta_time
		}

		view := linalg.matrix4_look_at_f32(position, position + forward, {0, 1, 0})
		draw_car_grid(scene, frame, perspective(frame) * view)
		end_frame(frame)
	}
}
