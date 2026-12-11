package examples

import "core:math/linalg"
import sdl "vendor:sdl3"

// Spins a quad by pushing a model-view-projection matrix to the vertex shader as uniform data every frame.
ubo_quad :: proc() {
	pipeline := create_pipeline({shader = "uboquad", vertex_type = PositionColorVertex})

	vertices := []PositionColorVertex {
		{position = {-0.5, -0.5, 0}, color = {0, 0, 255, 255}},
		{position = {0.5, -0.5, 0}, color = {255, 0, 0, 255}},
		{position = {0.5, 0.5, 0}, color = {255, 0, 0, 255}},
		{position = {-0.5, 0.5, 0}, color = {255, 0, 0, 255}},
	}
	indices := []u16{0, 1, 2, 0, 2, 3}
	mesh := create_mesh(vertices, indices)

	UBO :: struct {
		mvp: matrix[4, 4]f32,
	}

	ROTATION_SPEED :: 90 // degrees per second
	rotation: f32 = 0

	for handle_events() {
		frame := begin_frame() or_continue

		rotation = linalg.mod(rotation + ROTATION_SPEED * frame.delta_time, 360)
		model := linalg.matrix4_translate_f32({0, 0, -5}) * linalg.matrix4_rotate_f32(linalg.to_radians(rotation), {0, 1, 0})
		ubo := UBO {
			mvp = perspective(frame) * model,
		}

		render_pass := begin_render_pass(frame, sdl.FColor{1, 1, 1, 1})
		sdl.BindGPUGraphicsPipeline(render_pass, pipeline.handle)
		sdl.PushGPUVertexUniformData(frame.command_buffer, 0, &ubo, size_of(ubo))
		draw_mesh(render_pass, mesh)
		sdl.EndGPURenderPass(render_pass)
		end_frame(frame)
	}
}
