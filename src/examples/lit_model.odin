package examples

import sdl "vendor:sdl3"

// Matches `Light` in litmodel.slang and instanced.slang
Light :: struct {
	direction: [4]f32, // xyz: world space direction the light travels in
	color:     [4]f32,
	ambient:   [4]f32,
}

SUN :: Light {
	direction = {-0.5, -1, -0.7, 0},
	color     = {0.9, 0.85, 0.8, 1},
	ambient   = {0.3, 0.32, 0.38, 1},
}

// Spins a model lit by a directional light, using the mesh normals and a uniform buffer in the fragment shader.
lit_model :: proc() {
	pipeline := create_pipeline({shader = "litmodel", vertex_type = MeshVertex, depth_test = true, cull_mode = .BACK})
	mesh := load_mesh("ambulance.obj")
	texture := load_texture("textures/colormap.png")
	sampler := create_sampler(.NEAREST)

	Transforms :: struct {
		mvp:   matrix[4, 4]f32,
		model: matrix[4, 4]f32,
	}
	light := SUN

	for handle_events() {
		frame := begin_frame() or_continue

		model := spinning_model_matrix(frame.time)
		transforms := Transforms {
			mvp   = perspective(frame) * model,
			model = model,
		}

		render_pass := begin_render_pass(frame, sdl.FColor{0.2, 0.2, 0.2, 1}, depth = true)
		sdl.BindGPUGraphicsPipeline(render_pass, pipeline.handle)
		sdl.PushGPUVertexUniformData(frame.command_buffer, 0, &transforms, size_of(transforms))
		sdl.PushGPUFragmentUniformData(frame.command_buffer, 0, &light, size_of(light))
		bind_fragment_texture(render_pass, texture, sampler)
		draw_mesh(render_pass, mesh)
		sdl.EndGPURenderPass(render_pass)
		end_frame(frame)
	}
}
