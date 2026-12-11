package examples

import "core:math/linalg"
import sdl "vendor:sdl3"

// Loads an OBJ model and a PNG texture and spins the model, using a depth buffer so nearer faces hide farther ones.
textured_model :: proc() {
	pipeline := create_pipeline({shader = "model", vertex_type = MeshVertex, depth_test = true, cull_mode = .BACK})
	mesh := load_mesh("taxi.obj")
	texture := load_texture("textures/colormap.png")
	sampler := create_sampler(.NEAREST)

	UBO :: struct {
		mvp: matrix[4, 4]f32,
	}

	for handle_events() {
		frame := begin_frame() or_continue

		ubo := UBO {
			mvp = perspective(frame) * spinning_model_matrix(frame.time),
		}

		render_pass := begin_render_pass(frame, sdl.FColor{0.2, 0.2, 0.2, 1}, depth = true)
		sdl.BindGPUGraphicsPipeline(render_pass, pipeline.handle)
		sdl.PushGPUVertexUniformData(frame.command_buffer, 0, &ubo, size_of(ubo))
		bind_fragment_texture(render_pass, texture, sampler)
		draw_mesh(render_pass, mesh)
		sdl.EndGPURenderPass(render_pass)
		end_frame(frame)
	}
}

// Places a model (origin at its base, about 1.5 units tall) in front of the camera, rotating around the Y axis.
spinning_model_matrix :: proc(time: f32) -> matrix[4, 4]f32 {
	ROTATION_SPEED :: 90 // degrees per second
	angle := linalg.to_radians(linalg.mod(time * ROTATION_SPEED, 360))
	return linalg.matrix4_translate_f32({0, -0.8, -5}) * linalg.matrix4_rotate_f32(angle, {0, 1, 0})
}
