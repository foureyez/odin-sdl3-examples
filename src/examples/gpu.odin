package examples

import "core:log"
import "core:math"
import "core:mem"
import sdl "vendor:sdl3"
import stbi "vendor:stb/image"

// Creates a GPU buffer and uploads `data` to it through a transfer buffer.
create_buffer :: proc(usage: sdl.GPUBufferUsageFlags, data: []$T, name: cstring) -> ^sdl.GPUBuffer {
	size := u32(len(data) * size_of(T))
	buffer := track(sdl.CreateGPUBuffer(ctx.device, sdl.GPUBufferCreateInfo{usage = usage, size = size}))
	sdl.SetGPUBufferName(ctx.device, buffer, name)

	transfer_buffer := sdl.CreateGPUTransferBuffer(ctx.device, sdl.GPUTransferBufferCreateInfo{usage = .UPLOAD, size = size})
	defer sdl.ReleaseGPUTransferBuffer(ctx.device, transfer_buffer)
	mem.copy(sdl.MapGPUTransferBuffer(ctx.device, transfer_buffer, false), raw_data(data), int(size))
	sdl.UnmapGPUTransferBuffer(ctx.device, transfer_buffer)

	command_buffer := sdl.AcquireGPUCommandBuffer(ctx.device)
	copy_pass := sdl.BeginGPUCopyPass(command_buffer)
	sdl.UploadToGPUBuffer(
		copy_pass,
		sdl.GPUTransferBufferLocation{transfer_buffer = transfer_buffer},
		sdl.GPUBufferRegion{buffer = buffer, size = size},
		false,
	)
	sdl.EndGPUCopyPass(copy_pass)
	submit(command_buffer)
	return buffer
}

Mesh :: struct {
	vertex_buffer: ^sdl.GPUBuffer,
	index_buffer:  ^sdl.GPUBuffer,
	index_count:   u32,
	index_size:    sdl.GPUIndexElementSize,
}

create_mesh :: proc(vertices: []$V, indices: []$I) -> Mesh where I == u16 || I == u32 {
	return {
		vertex_buffer = create_buffer({.VERTEX}, vertices, "VertexBuffer"),
		index_buffer = create_buffer({.INDEX}, indices, "IndexBuffer"),
		index_count = u32(len(indices)),
		index_size = ._16BIT when I == u16 else ._32BIT,
	}
}

draw_mesh :: proc(render_pass: ^sdl.GPURenderPass, mesh: Mesh, instance_count: u32 = 1) {
	vertex_binding := sdl.GPUBufferBinding {
		buffer = mesh.vertex_buffer,
	}
	sdl.BindGPUVertexBuffers(render_pass, 0, &vertex_binding, 1)
	sdl.BindGPUIndexBuffer(render_pass, sdl.GPUBufferBinding{buffer = mesh.index_buffer}, mesh.index_size)
	sdl.DrawGPUIndexedPrimitives(render_pass, mesh.index_count, instance_count, 0, 0, 0)
}

// Loads an image from the assets directory (e.g. "textures/colormap.png") as RGBA8 and uploads it to a texture,
// optionally with a full mip chain.
load_texture :: proc(asset: string, mipmaps := false) -> ^sdl.GPUTexture {
	path := asset_cpath(asset)
	size: [2]i32
	pixels := stbi.load(path, &size.x, &size.y, nil, 4)
	if pixels == nil {
		log.panicf("unable to load texture: %s, error: %s", path, stbi.failure_reason())
	}
	defer stbi.image_free(pixels)

	info := sdl.GPUTextureCreateInfo {
		type                 = .D2,
		format               = .R8G8B8A8_UNORM,
		width                = u32(size.x),
		height               = u32(size.y),
		layer_count_or_depth = 1,
		num_levels           = 1,
		usage                = {.SAMPLER},
	}
	if mipmaps {
		info.num_levels = u32(math.log2(f32(max(size.x, size.y)))) + 1
		info.usage += {.COLOR_TARGET} // required by GenerateMipmapsForGPUTexture
	}
	texture := track(sdl.CreateGPUTexture(ctx.device, info))
	sdl.SetGPUTextureName(ctx.device, texture, path)

	pixels_size := u32(size.x * size.y * 4)
	transfer_buffer := sdl.CreateGPUTransferBuffer(ctx.device, sdl.GPUTransferBufferCreateInfo{usage = .UPLOAD, size = pixels_size})
	defer sdl.ReleaseGPUTransferBuffer(ctx.device, transfer_buffer)
	mem.copy(sdl.MapGPUTransferBuffer(ctx.device, transfer_buffer, false), pixels, int(pixels_size))
	sdl.UnmapGPUTransferBuffer(ctx.device, transfer_buffer)

	command_buffer := sdl.AcquireGPUCommandBuffer(ctx.device)
	copy_pass := sdl.BeginGPUCopyPass(command_buffer)
	sdl.UploadToGPUTexture(
		copy_pass,
		sdl.GPUTextureTransferInfo{transfer_buffer = transfer_buffer},
		sdl.GPUTextureRegion{texture = texture, w = info.width, h = info.height, d = 1},
		false,
	)
	sdl.EndGPUCopyPass(copy_pass)
	if mipmaps {
		sdl.GenerateMipmapsForGPUTexture(command_buffer, texture)
	}
	submit(command_buffer)
	return texture
}

create_sampler :: proc(filter: sdl.GPUFilter, mipmap_mode: sdl.GPUSamplerMipmapMode = .NEAREST) -> ^sdl.GPUSampler {
	return track(
		sdl.CreateGPUSampler(
			ctx.device,
			sdl.GPUSamplerCreateInfo {
				min_filter = filter,
				mag_filter = filter,
				mipmap_mode = mipmap_mode,
				address_mode_u = .REPEAT,
				address_mode_v = .REPEAT,
				address_mode_w = .REPEAT,
				max_lod = 1000, // don't clamp, the default of 0 would only ever sample the first mip level
			},
		),
	)
}

bind_fragment_texture :: proc(render_pass: ^sdl.GPURenderPass, texture: ^sdl.GPUTexture, sampler: ^sdl.GPUSampler) {
	binding := sdl.GPUTextureSamplerBinding {
		texture = texture,
		sampler = sampler,
	}
	sdl.BindGPUFragmentSamplers(render_pass, 0, &binding, 1)
}
