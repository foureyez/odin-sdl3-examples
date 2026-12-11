package examples

import "core:c"
import "core:log"
import "core:strings"
import sdl "vendor:sdl3"
import stbi "vendor:stb/image"

// Press F12 to save the current frame to screenshot.png. Setting the SCREENSHOT environment variable to a path saves
// frame number SCREENSHOT_FRAME there and exits instead, which is handy for checking examples from scripts.
SCREENSHOT_FRAME :: 60

Screenshot :: struct {
	texture:   ^sdl.GPUTexture,
	swapchain: ^sdl.GPUTexture,
	path:      string,
}

// Swapchain textures can't be read back on every backend (on Metal they are framebuffer only), so the frame is
// rendered to an offscreen texture instead, which `end_frame_with_screenshot` saves and then blits to the swapchain.
begin_screenshot :: proc(frame: ^Frame, path: string) {
	format := sdl.GetGPUSwapchainTextureFormat(ctx.device, ctx.window)
	if format != .B8G8R8A8_UNORM && format != .R8G8B8A8_UNORM {
		log.errorf("unable to save screenshot, unsupported swapchain format: %v", format)
		return
	}
	texture := sdl.CreateGPUTexture(
		ctx.device,
		sdl.GPUTextureCreateInfo {
			type = .D2,
			format = format,
			width = frame.size.x,
			height = frame.size.y,
			layer_count_or_depth = 1,
			num_levels = 1,
			usage = {.COLOR_TARGET, .SAMPLER},
		},
	)
	if texture == nil {
		log.errorf("unable to create screenshot texture, error: %s", sdl.GetError())
		return
	}
	frame.screenshot = {
		texture   = texture,
		swapchain = frame.swapchain_texture,
		path      = path,
	}
	frame.swapchain_texture = texture
}

// Downloads the offscreen texture, presents it and saves it as a PNG. Waits for the GPU to finish the frame.
end_frame_with_screenshot :: proc(frame: Frame) {
	screenshot := frame.screenshot
	defer sdl.ReleaseGPUTexture(ctx.device, screenshot.texture)

	pixel_count := frame.size.x * frame.size.y
	transfer_buffer := sdl.CreateGPUTransferBuffer(ctx.device, sdl.GPUTransferBufferCreateInfo{usage = .DOWNLOAD, size = pixel_count * 4})
	defer sdl.ReleaseGPUTransferBuffer(ctx.device, transfer_buffer)

	copy_pass := sdl.BeginGPUCopyPass(frame.command_buffer)
	sdl.DownloadFromGPUTexture(
		copy_pass,
		sdl.GPUTextureRegion{texture = screenshot.texture, w = frame.size.x, h = frame.size.y, d = 1},
		sdl.GPUTextureTransferInfo{transfer_buffer = transfer_buffer},
	)
	sdl.EndGPUCopyPass(copy_pass)
	sdl.BlitGPUTexture(
		frame.command_buffer,
		sdl.GPUBlitInfo {
			source = {texture = screenshot.texture, w = frame.size.x, h = frame.size.y},
			destination = {texture = screenshot.swapchain, w = frame.size.x, h = frame.size.y},
			load_op = .DONT_CARE,
		},
	)

	fence := sdl.SubmitGPUCommandBufferAndAcquireFence(frame.command_buffer)
	if fence == nil {
		log.panicf("unable to submit command buffer, error: %s", sdl.GetError())
	}
	defer sdl.ReleaseGPUFence(ctx.device, fence)
	if !sdl.WaitForGPUFences(ctx.device, true, &fence, 1) {
		log.errorf("unable to wait for screenshot download, error: %s", sdl.GetError())
		return
	}

	pixels := ([^][4]u8)(sdl.MapGPUTransferBuffer(ctx.device, transfer_buffer, false))[:pixel_count]
	defer sdl.UnmapGPUTransferBuffer(ctx.device, transfer_buffer)
	if sdl.GetGPUSwapchainTextureFormat(ctx.device, ctx.window) == .B8G8R8A8_UNORM {
		for &pixel in pixels {
			pixel = pixel.bgra
		}
	}
	path := strings.clone_to_cstring(screenshot.path, context.temp_allocator)
	if stbi.write_png(path, i32(frame.size.x), i32(frame.size.y), 4, raw_data(pixels), c.ptrdiff_t(frame.size.x * 4)) == 0 {
		log.errorf("unable to write screenshot: %s", path)
		return
	}
	log.infof("saved screenshot: %s", path)
}
