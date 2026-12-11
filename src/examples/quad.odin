package examples

import sdl "vendor:sdl3"

PositionColorVertex :: struct {
	position: [3]f32,
	color:    [4]u8,
}

// Draws a quad from vertex and index buffers, with colours interpolated between the vertices.
quad :: proc() {
	pipeline := create_pipeline({shader = "quad", vertex_type = PositionColorVertex})

	vertices := []PositionColorVertex {
		{position = {-0.5, -0.5, 0}, color = {0, 0, 255, 255}},
		{position = {0.5, -0.5, 0}, color = {255, 0, 0, 255}},
		{position = {0.5, 0.5, 0}, color = {255, 0, 0, 255}},
		{position = {-0.5, 0.5, 0}, color = {255, 0, 0, 255}},
	}
	indices := []u16{0, 1, 2, 0, 2, 3}
	mesh := create_mesh(vertices, indices)

	for handle_events() {
		frame := begin_frame() or_continue
		render_pass := begin_render_pass(frame, sdl.FColor{1, 1, 1, 1})
		sdl.BindGPUGraphicsPipeline(render_pass, pipeline.handle)
		draw_mesh(render_pass, mesh)
		sdl.EndGPURenderPass(render_pass)
		end_frame(frame)
	}
}
