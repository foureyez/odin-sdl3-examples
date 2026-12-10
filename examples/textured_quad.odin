package examples

import "core:log"
import sdl "vendor:sdl3"

textured_quad :: proc() {
	vert_shader := load_shader(ctx.device, "texturedquad.vert", 0, 0, 0, 0)
	frag_shader := load_shader(ctx.device, "texturedquad.frag", 1, 0, 0, 0)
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
		target_info = sdl.GPUGraphicsPipelineTargetInfo {
			num_color_targets = u32(len(color_target_descriptions)),
			color_target_descriptions = raw_data(&color_target_descriptions),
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

	vertices := []PositionTextureVertex {
		{position = {-0.5, 0.5, 0}, uv = {0, 0}},
		{position = {0.5, 0.5, 0}, uv = {1, 0}},
		{position = {0.5, -0.5, 0}, uv = {1, 1}},
		{position = {-0.5, -0.5, 0}, uv = {0, 1}},
	}
	indices := []u16{0, 1, 2, 0, 2, 3}
	if !upload_mesh(vertices, indices) {
		return
	}

	image := load_image("ravioli.bmp")
	if image == nil {
		return
	}
	texture_uploaded := upload_texture(image.pixels, image.w, image.h, "RavioliTex")
	sdl.DestroySurface(image)
	if !texture_uploaded {
		return
	}

	for handle_events() {
		command_buffer := sdl.AcquireGPUCommandBuffer(ctx.device)
		if command_buffer == nil {
			log.errorf("unable to acquire command buffer: %s", sdl.GetError())
			return
		}

		swapchain_texture: ^sdl.GPUTexture
		if sdl.WaitAndAcquireGPUSwapchainTexture(command_buffer, ctx.window, &swapchain_texture, nil, nil) && swapchain_texture != nil {
			color_target_info := sdl.GPUColorTargetInfo {
				texture     = swapchain_texture,
				clear_color = sdl.FColor{0.2, 0.2, 0.2, 1},
				load_op     = .CLEAR,
				store_op    = .STORE,
			}

			render_pass := sdl.BeginGPURenderPass(command_buffer, &color_target_info, 1, nil)
			sdl.BindGPUGraphicsPipeline(render_pass, ctx.graphics_pipeline)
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
