package examples

import "core:log"
import sdl "vendor:sdl3"

// Generates an animated plasma pattern in a compute shader, writing to a storage texture that is then blitted to
// the swapchain.
compute :: proc() {
	pipeline := create_compute_pipeline("plasma")

	OUTPUT_FORMAT :: sdl.GPUTextureFormat.R8G8B8A8_UNORM
	if !sdl.GPUTextureSupportsFormat(ctx.device, OUTPUT_FORMAT, .D2, {.SAMPLER, .COMPUTE_STORAGE_WRITE}) {
		log.panicf("gpu does not support %v as a compute storage texture", OUTPUT_FORMAT)
	}
	output: ^sdl.GPUTexture
	output_size: [2]u32
	defer sdl.ReleaseGPUTexture(ctx.device, output)

	// Matches `Params` in plasma.slang
	Params :: struct {
		time_size: [4]f32,
	}

	for handle_events() {
		frame := begin_frame() or_continue

		if output == nil || output_size != frame.size {
			sdl.ReleaseGPUTexture(ctx.device, output)
			output_size = frame.size
			output = sdl.CreateGPUTexture(
				ctx.device,
				sdl.GPUTextureCreateInfo {
					type = .D2,
					format = OUTPUT_FORMAT,
					width = output_size.x,
					height = output_size.y,
					layer_count_or_depth = 1,
					num_levels = 1,
					usage = {.SAMPLER, .COMPUTE_STORAGE_WRITE}, // SAMPLER is required to blit from it
				},
			)
		}

		params := Params {
			time_size = {frame.time, 0, f32(output_size.x), f32(output_size.y)},
		}
		storage_binding := sdl.GPUStorageTextureReadWriteBinding {
			texture = output,
			cycle   = true,
		}
		compute_pass := sdl.BeginGPUComputePass(frame.command_buffer, &storage_binding, 1, nil, 0)
		sdl.BindGPUComputePipeline(compute_pass, pipeline.handle)
		sdl.PushGPUComputeUniformData(frame.command_buffer, 0, &params, size_of(params))
		group_size := pipeline.threadgroup_size
		sdl.DispatchGPUCompute(compute_pass, (output_size.x + group_size.x - 1) / group_size.x, (output_size.y + group_size.y - 1) / group_size.y, 1)
		sdl.EndGPUComputePass(compute_pass)

		sdl.BlitGPUTexture(
			frame.command_buffer,
			sdl.GPUBlitInfo {
				source = {texture = output, w = output_size.x, h = output_size.y},
				destination = {texture = frame.swapchain_texture, w = frame.size.x, h = frame.size.y},
				load_op = .DONT_CARE,
				filter = .NEAREST,
			},
		)
		end_frame(frame)
	}
}
