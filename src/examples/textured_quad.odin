package examples

import sdl "vendor:sdl3"

PositionTextureVertex :: struct {
	position: [3]f32,
	uv:       [2]f32,
}

// Draws a quad sampling a texture loaded from a BMP file.
textured_quad :: proc() {
	pipeline := create_pipeline({shader = "texturedquad", vertex_type = PositionTextureVertex})
	texture := load_texture("textures/ravioli.bmp")
	sampler := create_sampler(.NEAREST)

	vertices := []PositionTextureVertex {
		{position = {-0.5, 0.5, 0}, uv = {0, 0}},
		{position = {0.5, 0.5, 0}, uv = {1, 0}},
		{position = {0.5, -0.5, 0}, uv = {1, 1}},
		{position = {-0.5, -0.5, 0}, uv = {0, 1}},
	}
	indices := []u16{0, 1, 2, 0, 2, 3}
	mesh := create_mesh(vertices, indices)

	for handle_events() {
		frame := begin_frame() or_continue
		render_pass := begin_render_pass(frame, sdl.FColor{0.2, 0.2, 0.2, 1})
		sdl.BindGPUGraphicsPipeline(render_pass, pipeline.handle)
		bind_fragment_texture(render_pass, texture, sampler)
		draw_mesh(render_pass, mesh)
		sdl.EndGPURenderPass(render_pass)
		end_frame(frame)
	}
}
