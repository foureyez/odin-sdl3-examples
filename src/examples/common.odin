package examples

import "core:fmt"
import "core:log"
import "core:mem"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

ctx: SDLContext
viewport := sdl.GPUViewport{0, 0, 640, 480, 0.1, 1.0}
scissor_rect := sdl.Rect{320, 240, 320, 240}

SDLContext :: struct {
	vertex_buffer:      ^sdl.GPUBuffer,
	index_buffer:       ^sdl.GPUBuffer,
	texture:            ^sdl.GPUTexture,
	depth_texture:      ^sdl.GPUTexture,
	depth_texture_size: [2]u32,
	sampler:            ^sdl.GPUSampler,
	window:             ^sdl.Window,
	device:             ^sdl.GPUDevice,
	graphics_pipeline:  ^sdl.GPUGraphicsPipeline,
}

PositionColorVertex :: struct {
	position: [3]f32,
	color:    [4]u8,
}

PositionTextureVertex :: struct {
	position: [3]f32,
	uv:       [2]f32,
}

DEPTH_TEXTURE_FORMAT :: sdl.GPUTextureFormat.D16_UNORM

init :: proc(window: ^sdl.Window, device: ^sdl.GPUDevice) {
	ctx.window = window
	ctx.device = device
}

// Releases every GPU resource held in `ctx`, then the device and the window.
destroy :: proc() {
	if ctx.device != nil {
		sdl.ReleaseGPUGraphicsPipeline(ctx.device, ctx.graphics_pipeline)
		sdl.ReleaseGPUBuffer(ctx.device, ctx.vertex_buffer)
		sdl.ReleaseGPUBuffer(ctx.device, ctx.index_buffer)
		sdl.ReleaseGPUTexture(ctx.device, ctx.texture)
		sdl.ReleaseGPUTexture(ctx.device, ctx.depth_texture)
		sdl.ReleaseGPUSampler(ctx.device, ctx.sampler)
		if ctx.window != nil {
			sdl.ReleaseWindowFromGPUDevice(ctx.device, ctx.window)
		}
		sdl.DestroyGPUDevice(ctx.device)
	}
	if ctx.window != nil {
		sdl.DestroyWindow(ctx.window)
	}
	ctx = {}
}

// Drains the event queue. Returns false once the user has asked to quit.
handle_events :: proc() -> bool {
	event: sdl.Event
	for sdl.PollEvent(&event) {
		if event.type == .QUIT {
			return false
		}
	}
	return true
}

// compile_and_load_shader :: proc(
// 	device: ^sdl.GPUDevice,
// 	shader_filename: string,
// 	sampler_count: u32,
// 	uniform_buffer_count: u32,
// 	storage_buffer_count: u32,
// 	storage_texture_count: u32,
// ) -> ^sdl.GPUShader {
// 	full_path := fmt.tprintf("./assets/shaders/%s", shader_filename)
// 	code, err := os.read_entire_file(full_path, context.temp_allocator)
// 	if err != nil {
// 		log.errorf("unable to open shader file: %s", full_path)
// 		return nil
// 	}
//
// 	stage: shadercross.ShaderStage
// 	switch {
// 	case strings.contains(shader_filename, ".vert"):
// 		stage = .VERTEX
// 	case strings.contains(shader_filename, ".frag"):
// 		stage = .FRAGMENT
// 	case:
// 		return nil
// 	}
//
// 	shader_code := strings.clone_to_cstring(strings.clone_from_bytes(code))
// 	info := &shadercross.HLSLInfo{source = shader_code, entrypoint = "main", shader_stage = stage}
// 	metadata := &shadercross.GraphicsShaderMetadata{}
// 	return shadercross.CompileGraphicsShaderFromHLSL(device, info, metadata)
// }

load_shader :: proc(
	device: ^sdl.GPUDevice,
	shader_filename: string,
	sampler_count: u32,
	uniform_buffer_count: u32,
	storage_buffer_count: u32,
	storage_texture_count: u32,
) -> ^sdl.GPUShader {
	// Entry point names match the ones in the .slang sources, see assets/shaders/compile.sh
	stage: sdl.GPUShaderStage
	entrypoint: cstring
	switch {
	case strings.contains(shader_filename, ".vert"):
		stage, entrypoint = .VERTEX, "vertexMain"
	case strings.contains(shader_filename, ".frag"):
		stage, entrypoint = .FRAGMENT, "fragmentMain"
	case:
		log.errorf("unable to determine shader stage from filename: %s", shader_filename)
		return nil
	}

	extension: string
	format: sdl.GPUShaderFormat

	backend_formats := sdl.GetGPUShaderFormats(device)
	switch {
	case .SPIRV in backend_formats:
		extension, format = "spv", {.SPIRV}
	case .MSL in backend_formats:
		extension, format = "msl", {.MSL}
	case .DXIL in backend_formats:
		extension, format = "dxil", {.DXIL}
	case:
		log.errorf("gpu device does not support any of the compiled shader formats")
		return nil
	}

	full_path := fmt.tprintf("./assets/shaders/compiled/%s.%s", shader_filename, extension)
	code, err := os.read_entire_file(full_path, context.temp_allocator)
	if err != nil {
		log.errorf("unable to open shader file: %s, error: %v", full_path, err)
		return nil
	}

	gpu_shader := sdl.CreateGPUShader(
		device,
		sdl.GPUShaderCreateInfo {
			code = raw_data(code),
			code_size = len(code),
			entrypoint = entrypoint,
			format = format,
			stage = stage,
			num_samplers = sampler_count,
			num_uniform_buffers = uniform_buffer_count,
			num_storage_buffers = storage_buffer_count,
			num_storage_textures = storage_texture_count,
		},
	)
	if gpu_shader == nil {
		log.errorf("unable to create gpu shader, error: %s", sdl.GetError())
	}
	return gpu_shader
}

// Loads a BMP from assets/textures and converts it to 4 channel RGBA. Caller must call `sdl.DestroySurface`.
load_image :: proc(image_filename: string) -> ^sdl.Surface {
	full_path := fmt.ctprintf("assets/textures/%s", image_filename)
	surface := sdl.LoadBMP(full_path)
	if surface == nil {
		log.errorf("unable to load image: %s, error: %s", full_path, sdl.GetError())
		return nil
	}

	// ABGR8888 is stored as R, G, B, A bytes on little-endian, matching `.R8G8B8A8_UNORM`
	if surface.format != .ABGR8888 {
		converted := sdl.ConvertSurface(surface, .ABGR8888)
		sdl.DestroySurface(surface)
		surface = converted
		if surface == nil {
			log.errorf("unable to convert image: %s, error: %s", full_path, sdl.GetError())
		}
	}
	return surface
}

// Creates `ctx.vertex_buffer` and `ctx.index_buffer` and uploads the given data to them.
upload_mesh :: proc(vertices: []$V, indices: []u16) -> bool {
	vertices_size := len(vertices) * size_of(V)
	indices_size := len(indices) * size_of(u16)

	ctx.vertex_buffer = sdl.CreateGPUBuffer(ctx.device, sdl.GPUBufferCreateInfo{usage = {.VERTEX}, size = u32(vertices_size)})
	sdl.SetGPUBufferName(ctx.device, ctx.vertex_buffer, "VertexBuffer")
	ctx.index_buffer = sdl.CreateGPUBuffer(ctx.device, sdl.GPUBufferCreateInfo{usage = {.INDEX}, size = u32(indices_size)})
	sdl.SetGPUBufferName(ctx.device, ctx.index_buffer, "IndexBuffer")

	// Pack the vertices followed by the indices into a single transfer buffer
	transfer_buffer := sdl.CreateGPUTransferBuffer(
		ctx.device,
		sdl.GPUTransferBufferCreateInfo{usage = .UPLOAD, size = u32(vertices_size + indices_size)},
	)
	defer sdl.ReleaseGPUTransferBuffer(ctx.device, transfer_buffer)

	mapped := ([^]byte)(sdl.MapGPUTransferBuffer(ctx.device, transfer_buffer, false))
	mem.copy(mapped, raw_data(vertices), vertices_size)
	mem.copy(&mapped[vertices_size], raw_data(indices), indices_size)
	sdl.UnmapGPUTransferBuffer(ctx.device, transfer_buffer)

	command_buffer := sdl.AcquireGPUCommandBuffer(ctx.device)
	copy_pass := sdl.BeginGPUCopyPass(command_buffer)
	sdl.UploadToGPUBuffer(
		copy_pass,
		sdl.GPUTransferBufferLocation{transfer_buffer = transfer_buffer},
		sdl.GPUBufferRegion{buffer = ctx.vertex_buffer, size = u32(vertices_size)},
		false,
	)
	sdl.UploadToGPUBuffer(
		copy_pass,
		sdl.GPUTransferBufferLocation{transfer_buffer = transfer_buffer, offset = u32(vertices_size)},
		sdl.GPUBufferRegion{buffer = ctx.index_buffer, size = u32(indices_size)},
		false,
	)
	sdl.EndGPUCopyPass(copy_pass)

	if !sdl.SubmitGPUCommandBuffer(command_buffer) {
		log.errorf("unable to upload mesh to gpu, error: %s", sdl.GetError())
		return false
	}
	return true
}

// Creates `ctx.texture` as a 2D RGBA8 texture and uploads the given tightly packed pixels to it.
upload_texture :: proc(pixels: rawptr, width, height: i32, name: cstring) -> bool {
	ctx.texture = sdl.CreateGPUTexture(
		ctx.device,
		sdl.GPUTextureCreateInfo {
			type = .D2,
			format = .R8G8B8A8_UNORM,
			width = u32(width),
			height = u32(height),
			layer_count_or_depth = 1,
			num_levels = 1,
			usage = {.SAMPLER},
		},
	)
	sdl.SetGPUTextureName(ctx.device, ctx.texture, name)

	texture_size := int(width) * int(height) * 4
	transfer_buffer := sdl.CreateGPUTransferBuffer(ctx.device, sdl.GPUTransferBufferCreateInfo{usage = .UPLOAD, size = u32(texture_size)})
	defer sdl.ReleaseGPUTransferBuffer(ctx.device, transfer_buffer)

	mapped := sdl.MapGPUTransferBuffer(ctx.device, transfer_buffer, false)
	mem.copy(mapped, pixels, texture_size)
	sdl.UnmapGPUTransferBuffer(ctx.device, transfer_buffer)

	command_buffer := sdl.AcquireGPUCommandBuffer(ctx.device)
	copy_pass := sdl.BeginGPUCopyPass(command_buffer)
	sdl.UploadToGPUTexture(
		copy_pass,
		sdl.GPUTextureTransferInfo{transfer_buffer = transfer_buffer},
		sdl.GPUTextureRegion{texture = ctx.texture, w = u32(width), h = u32(height), d = 1},
		false,
	)
	sdl.EndGPUCopyPass(copy_pass)

	if !sdl.SubmitGPUCommandBuffer(command_buffer) {
		log.errorf("unable to upload texture to gpu, error: %s", sdl.GetError())
		return false
	}
	return true
}

create_nearest_repeat_sampler :: proc() -> ^sdl.GPUSampler {
	return sdl.CreateGPUSampler(
		ctx.device,
		sdl.GPUSamplerCreateInfo {
			min_filter = .NEAREST,
			mag_filter = .NEAREST,
			mipmap_mode = .NEAREST,
			address_mode_u = .REPEAT,
			address_mode_v = .REPEAT,
			address_mode_w = .REPEAT,
		},
	)
}

// (Re)creates `ctx.depth_texture` if it doesn't match the given size, e.g. after the window was resized.
ensure_depth_texture :: proc(width, height: u32) {
	if ctx.depth_texture != nil && ctx.depth_texture_size == {width, height} {
		return
	}
	sdl.ReleaseGPUTexture(ctx.device, ctx.depth_texture)
	ctx.depth_texture = sdl.CreateGPUTexture(
		ctx.device,
		sdl.GPUTextureCreateInfo {
			type = .D2,
			format = DEPTH_TEXTURE_FORMAT,
			usage = {.DEPTH_STENCIL_TARGET},
			width = width,
			height = height,
			layer_count_or_depth = 1,
			num_levels = 1,
		},
	)
	ctx.depth_texture_size = {width, height}
}
