package examples

import sdl "vendor:sdl3"

// Draws a triangle whose positions are hard coded in the vertex shader, so no vertex buffer is needed.
basic_triangle :: proc() {
	pipeline := create_pipeline({shader = "triangle"})

	for handle_events() {
		frame := begin_frame() or_continue
		render_pass := begin_render_pass(frame, sdl.FColor{1, 1, 1, 1})
		sdl.BindGPUGraphicsPipeline(render_pass, pipeline.handle)
		sdl.DrawGPUPrimitives(render_pass, 3, 1, 0, 0)
		sdl.EndGPURenderPass(render_pass)
		end_frame(frame)
	}
}
