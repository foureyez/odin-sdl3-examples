package examples

import "core:log"
import "core:math/linalg"
import sdl "vendor:sdl3"
import stbi "vendor:stb/image"

textured_model :: proc() {
	draw_spinning_model("taxi.obj")
}

// Loads an OBJ model from assets/models, textures it with colormap.png and renders it spinning around the Y axis.
draw_spinning_model :: proc(model_filename: string) {
	vert_shader := load_shader(ctx.device, "model.vert", 0, 1, 0, 0)
	frag_shader := load_shader(ctx.device, "model.frag", 1, 0, 0, 0)
	assert(vert_shader != nil && frag_shader != nil)

	color_target_descriptions := [1]sdl.GPUColorTargetDescription{{format = sdl.GetGPUSwapchainTextureFormat(ctx.device, ctx.window)}}

	vertex_attributes := [2]sdl.GPUVertexAttribute {
		{location = 0, offset = u32(offset_of(PositionTextureVertex, position)), buffer_slot = 0, format = .FLOAT3},
		{location = 1, offset = u32(offset_of(PositionTextureVertex, uv)), buffer_slot = 0, format = .FLOAT2},
	}

	vertex_buffer_descriptions := [1]sdl.GPUVertexBufferDescription {
		{slot = 0, input_rate = .VERTEX, instance_step_rate = 0, pitch = size_of(PositionTextureVertex)},
	}

	pipeline_create_info := sdl.GPUGraphicsPipelineCreateInfo {
		vertex_input_state = sdl.GPUVertexInputState {
			num_vertex_attributes = u32(len(vertex_attributes)),
			vertex_attributes = raw_data(&vertex_attributes),
			num_vertex_buffers = u32(len(vertex_buffer_descriptions)),
			vertex_buffer_descriptions = raw_data(&vertex_buffer_descriptions),
		},
		depth_stencil_state = sdl.GPUDepthStencilState{enable_depth_test = true, enable_depth_write = true, compare_op = .LESS_OR_EQUAL},
		target_info = sdl.GPUGraphicsPipelineTargetInfo {
			num_color_targets = u32(len(color_target_descriptions)),
			color_target_descriptions = raw_data(&color_target_descriptions),
			has_depth_stencil_target = true,
			depth_stencil_format = DEPTH_TEXTURE_FORMAT,
		},
		primitive_type = .TRIANGLELIST,
		vertex_shader = vert_shader,
		fragment_shader = frag_shader,
		rasterizer_state = sdl.GPURasterizerState{fill_mode = .FILL},
	}

	ctx.graphics_pipeline = sdl.CreateGPUGraphicsPipeline(ctx.device, pipeline_create_info)
	sdl.ReleaseGPUShader(ctx.device, vert_shader)
	sdl.ReleaseGPUShader(ctx.device, frag_shader)
	if ctx.graphics_pipeline == nil {
		log.errorf("unable to create graphics pipeline, error: %s", sdl.GetError())
		return
	}

	ctx.sampler = create_nearest_repeat_sampler()

	model_data := obj_load(model_filename)
	vertices, indices := obj_to_mesh(model_data)
	obj_destroy(model_data)
	defer delete(vertices)
	defer delete(indices)
	if !upload_mesh(vertices, indices) {
		return
	}

	image_size: [2]i32
	// stbi.set_flip_vertically_on_load(1)
	pixels := stbi.load("assets/textures/colormap.png", &image_size.x, &image_size.y, nil, 4)
	if pixels == nil {
		log.errorf("unable to load texture: %s", stbi.failure_reason())
		return
	}
	texture_uploaded := upload_texture(pixels, image_size.x, image_size.y, "colormap")
	stbi.image_free(pixels)
	if !texture_uploaded {
		return
	}

	UBO :: struct {
		mvp: matrix[4, 4]f32,
	}

	ROTATION_SPEED :: 90 // degrees per second
	FOV :: 70 // degrees
	rotation: f32 = 0

	last_tick := sdl.GetTicks()
	for handle_events() {
		curr_tick := sdl.GetTicks()
		delta_time := f32(curr_tick - last_tick) / 1000
		last_tick = curr_tick

		command_buffer := sdl.AcquireGPUCommandBuffer(ctx.device)
		if command_buffer == nil {
			log.errorf("unable to acquire command buffer: %s", sdl.GetError())
			return
		}

		swapchain_texture: ^sdl.GPUTexture
		swapchain_size: [2]u32
		if sdl.WaitAndAcquireGPUSwapchainTexture(command_buffer, ctx.window, &swapchain_texture, &swapchain_size.x, &swapchain_size.y) &&
		   swapchain_texture != nil {
			ensure_depth_texture(swapchain_size.x, swapchain_size.y)

			rotation = linalg.mod(rotation + ROTATION_SPEED * delta_time, 360)
			aspect_ratio := f32(swapchain_size.x) / f32(swapchain_size.y)
			proj_mat := linalg.matrix4_perspective_f32(linalg.to_radians(f32(FOV)), aspect_ratio, 0.01, 100)
			model_mat := linalg.matrix4_translate_f32({0, 0, -5}) * linalg.matrix4_rotate_f32(linalg.to_radians(rotation), {0, 1, 0})
			ubo := UBO {
				mvp = proj_mat * model_mat,
			}

			color_target_info := sdl.GPUColorTargetInfo {
				texture     = swapchain_texture,
				clear_color = sdl.FColor{0.2, 0.2, 0.2, 1},
				load_op     = .CLEAR,
				store_op    = .STORE,
			}

			depth_target_info := sdl.GPUDepthStencilTargetInfo {
				texture     = ctx.depth_texture,
				load_op     = .CLEAR,
				store_op    = .DONT_CARE,
				clear_depth = 1,
			}

			render_pass := sdl.BeginGPURenderPass(command_buffer, &color_target_info, 1, &depth_target_info)
			sdl.BindGPUGraphicsPipeline(render_pass, ctx.graphics_pipeline)
			sdl.PushGPUVertexUniformData(command_buffer, 0, &ubo, size_of(ubo))
			// sdl.SetGPUViewport(render_pass, viewport)
			// sdl.SetGPUScissor(render_pass, scissor_rect)

			vertex_binding := sdl.GPUBufferBinding{buffer = ctx.vertex_buffer}
			sdl.BindGPUVertexBuffers(render_pass, 0, &vertex_binding, 1)
			sdl.BindGPUIndexBuffer(render_pass, sdl.GPUBufferBinding{buffer = ctx.index_buffer}, ._16BIT)
			sampler_binding := sdl.GPUTextureSamplerBinding{texture = ctx.texture, sampler = ctx.sampler}
			sdl.BindGPUFragmentSamplers(render_pass, 0, &sampler_binding, 1)

			sdl.DrawGPUIndexedPrimitives(render_pass, u32(len(indices)), 1, 0, 0, 0)
			sdl.EndGPURenderPass(render_pass)
		}

		if !sdl.SubmitGPUCommandBuffer(command_buffer) {
			log.errorf("unable to submit command buffer: %s", sdl.GetError())
			return
		}
	}
}
