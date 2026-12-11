package examples

import sdl "vendor:sdl3"

// Acquires the swapchain each frame and clears it to a colour.
clear_screen :: proc() {
	for handle_events() {
		frame := begin_frame() or_continue
		render_pass := begin_render_pass(frame, sdl.FColor{1, 0.5, 0.5, 1})
		sdl.EndGPURenderPass(render_pass)
		end_frame(frame)
	}
}
