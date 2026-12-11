package examples

import "base:intrinsics"
import "core:fmt"
import "core:log"
import "core:math"
import "core:os"
import sdl "vendor:sdl3"

ctx: Context

// State shared by all examples. Each example keeps its own resources in local variables; anything created through
// the helpers in this package is registered here and released by `destroy`.
Context :: struct {
	window:            ^sdl.Window,
	device:            ^sdl.GPUDevice,
	resources:         [dynamic]GPUResource,
	pipelines:         [dynamic]^Pipeline,
	compute_pipelines: [dynamic]^ComputePipeline,
	render_targets:    RenderTargets,
	mouse_delta:       [2]f32, // relative mouse motion since the last `handle_events`
	start_ns:          u64,
	last_frame_ns:     u64,
	frame_count:       int,
	screenshot_path:   string, // from the SCREENSHOT environment variable, see screenshot.odin
	take_screenshot:   bool,
	quit_requested:    bool,
}

GPUResource :: union {
	^sdl.GPUBuffer,
	^sdl.GPUTexture,
	^sdl.GPUSampler,
}

init :: proc(window: ^sdl.Window, device: ^sdl.GPUDevice) {
	ctx.window = window
	ctx.device = device
	if _, ok := compile_shaders(); !ok {
		log.error("some shaders failed to compile, examples using them will use their last compiled version if any")
	}
	ctx.start_ns = sdl.GetTicksNS()
	ctx.last_frame_ns = ctx.start_ns
	ctx.screenshot_path = os.get_env("SCREENSHOT", context.allocator)
}

// Releases every GPU resource created through this package, then the device and the window.
destroy :: proc() {
	if ctx.device != nil {
		for pipeline in ctx.pipelines {
			sdl.ReleaseGPUGraphicsPipeline(ctx.device, pipeline.handle)
			free(pipeline)
		}
		for pipeline in ctx.compute_pipelines {
			sdl.ReleaseGPUComputePipeline(ctx.device, pipeline.handle)
			free(pipeline)
		}
		for resource in ctx.resources {
			switch r in resource {
			case ^sdl.GPUBuffer:
				sdl.ReleaseGPUBuffer(ctx.device, r)
			case ^sdl.GPUTexture:
				sdl.ReleaseGPUTexture(ctx.device, r)
			case ^sdl.GPUSampler:
				sdl.ReleaseGPUSampler(ctx.device, r)
			}
		}
		sdl.ReleaseGPUTexture(ctx.device, ctx.render_targets.depth)
		sdl.ReleaseGPUTexture(ctx.device, ctx.render_targets.msaa_color)
		if ctx.window != nil {
			sdl.ReleaseWindowFromGPUDevice(ctx.device, ctx.window)
		}
		sdl.DestroyGPUDevice(ctx.device)
	}
	if ctx.window != nil {
		sdl.DestroyWindow(ctx.window)
	}
	delete(ctx.pipelines)
	delete(ctx.compute_pipelines)
	delete(ctx.resources)
	delete(ctx.screenshot_path)
	ctx = {}
}

// Registers a GPU resource to be released by `destroy`. Panics if creating it failed.
track :: proc(resource: $T, loc := #caller_location) -> T where intrinsics.type_is_variant_of(GPUResource, T) {
	if resource == nil {
		log.panicf("unable to create %v, error: %s", typeid_of(T), sdl.GetError(), location = loc)
	}
	append(&ctx.resources, resource)
	return resource
}

// Returns the path of a file in the assets directory next to the executable, so examples work from any directory.
asset_path :: proc(path: string) -> string {
	return fmt.tprintf("%sassets/%s", sdl.GetBasePath(), path)
}

asset_cpath :: proc(path: string) -> cstring {
	return fmt.ctprintf("%sassets/%s", sdl.GetBasePath(), path)
}

// Drains the event queue. Returns false once the user has asked to quit (closing the window or pressing Escape).
// Pressing R recompiles the shaders and rebuilds every pipeline, F12 saves a screenshot.
handle_events :: proc() -> bool {
	if ctx.quit_requested {
		return false
	}
	ctx.mouse_delta = {}
	event: sdl.Event
	for sdl.PollEvent(&event) {
		#partial switch event.type {
		case .QUIT:
			return false
		case .KEY_DOWN:
			#partial switch event.key.scancode {
			case .ESCAPE:
				return false
			case .R:
				if !event.key.repeat {
					reload_shaders()
				}
			case .F12:
				ctx.take_screenshot = true
			}
		case .MOUSE_MOTION:
			ctx.mouse_delta += {event.motion.xrel, event.motion.yrel}
		}
	}
	return true
}

key_down :: proc(scancode: sdl.Scancode) -> bool {
	return sdl.GetKeyboardState(nil)[scancode]
}

Frame :: struct {
	command_buffer:    ^sdl.GPUCommandBuffer,
	swapchain_texture: ^sdl.GPUTexture, // texture to render to, an offscreen copy when taking a screenshot
	screenshot:        Screenshot,
	size:              [2]u32, // swapchain size in pixels
	delta_time:        f32, // seconds since the previous frame
	time:              f32, // seconds since `init`
}

// Acquires a command buffer and the swapchain texture for this frame. Returns false when there is nothing to draw
// to (e.g. the window is minimized), in which case the command buffer has already been submitted.
begin_frame :: proc() -> (frame: Frame, ok: bool) {
	now := sdl.GetTicksNS()
	frame.delta_time = f32(now - ctx.last_frame_ns) / 1e9
	frame.time = f32(now - ctx.start_ns) / 1e9
	ctx.last_frame_ns = now

	frame.command_buffer = sdl.AcquireGPUCommandBuffer(ctx.device)
	if frame.command_buffer == nil {
		log.panicf("unable to acquire command buffer, error: %s", sdl.GetError())
	}
	if !sdl.WaitAndAcquireGPUSwapchainTexture(frame.command_buffer, ctx.window, &frame.swapchain_texture, &frame.size.x, &frame.size.y) {
		log.panicf("unable to acquire swapchain texture, error: %s", sdl.GetError())
	}
	if frame.swapchain_texture == nil {
		submit(frame.command_buffer)
		return frame, false
	}

	ctx.frame_count += 1
	switch {
	case ctx.screenshot_path != "" && ctx.frame_count == SCREENSHOT_FRAME:
		begin_screenshot(&frame, ctx.screenshot_path)
		ctx.quit_requested = true
	case ctx.take_screenshot:
		ctx.take_screenshot = false
		begin_screenshot(&frame, "screenshot.png")
	}
	return frame, true
}

end_frame :: proc(frame: Frame) {
	if frame.screenshot.texture != nil {
		end_frame_with_screenshot(frame)
	} else {
		submit(frame.command_buffer)
	}
}

submit :: proc(command_buffer: ^sdl.GPUCommandBuffer, loc := #caller_location) {
	if !sdl.SubmitGPUCommandBuffer(command_buffer) {
		log.panicf("unable to submit command buffer, error: %s", sdl.GetError(), location = loc)
	}
}

aspect_ratio :: proc(frame: Frame) -> f32 {
	return f32(frame.size.x) / f32(frame.size.y)
}

// Right-handed perspective projection (camera looks down -Z) with a 70 degree vertical field of view, mapping depth
// to SDL GPU's 0..1 range. `linalg.matrix4_perspective` targets OpenGL's -1..1 range instead.
perspective :: proc(frame: Frame) -> matrix[4, 4]f32 {
	FOV :: 70 // degrees
	NEAR :: 0.1
	FAR :: 1000
	f := 1 / math.tan(math.to_radians(f32(FOV)) / 2)
	return matrix[4, 4]f32{
		f / aspect_ratio(frame), 0, 0, 0,
		0, f, 0, 0,
		0, 0, FAR / (NEAR - FAR), NEAR * FAR / (NEAR - FAR),
		0, 0, -1, 0,
	}
}

DEPTH_FORMAT :: sdl.GPUTextureFormat.D16_UNORM

// Depth and MSAA textures matching the swapchain, recreated by `begin_render_pass` when the window is resized.
RenderTargets :: struct {
	depth:        ^sdl.GPUTexture,
	msaa_color:   ^sdl.GPUTexture,
	size:         [2]u32,
	sample_count: sdl.GPUSampleCount,
}

// Begins a render pass that clears and draws to the swapchain. With `depth` it also clears and attaches a depth
// buffer, and with a `sample_count` above 1 it renders to a multisampled texture that is resolved to the swapchain.
// Pipelines used in the pass must be created with the same `depth_test` and `sample_count`.
begin_render_pass :: proc(frame: Frame, clear_color: sdl.FColor, depth := false, sample_count := sdl.GPUSampleCount._1) -> ^sdl.GPURenderPass {
	color_target := sdl.GPUColorTargetInfo {
		texture     = frame.swapchain_texture,
		clear_color = clear_color,
		load_op     = .CLEAR,
		store_op    = .STORE,
	}
	if sample_count != ._1 {
		ensure_render_targets(frame.size, sample_count)
		color_target.texture = ctx.render_targets.msaa_color
		color_target.resolve_texture = frame.swapchain_texture
		color_target.store_op = .RESOLVE
	}

	if !depth {
		return sdl.BeginGPURenderPass(frame.command_buffer, &color_target, 1, nil)
	}
	ensure_render_targets(frame.size, sample_count)
	depth_target := sdl.GPUDepthStencilTargetInfo {
		texture     = ctx.render_targets.depth,
		clear_depth = 1,
		load_op     = .CLEAR,
		store_op    = .DONT_CARE,
	}
	return sdl.BeginGPURenderPass(frame.command_buffer, &color_target, 1, &depth_target)
}

@(private = "file")
ensure_render_targets :: proc(size: [2]u32, sample_count: sdl.GPUSampleCount) {
	targets := &ctx.render_targets
	if targets.depth != nil && targets.size == size && targets.sample_count == sample_count {
		return
	}
	sdl.ReleaseGPUTexture(ctx.device, targets.depth)
	sdl.ReleaseGPUTexture(ctx.device, targets.msaa_color)
	targets^ = {
		size         = size,
		sample_count = sample_count,
	}

	info := sdl.GPUTextureCreateInfo {
		type                 = .D2,
		width                = size.x,
		height               = size.y,
		layer_count_or_depth = 1,
		num_levels           = 1,
		sample_count         = sample_count,
	}
	info.format, info.usage = DEPTH_FORMAT, {.DEPTH_STENCIL_TARGET}
	targets.depth = sdl.CreateGPUTexture(ctx.device, info)
	if sample_count != ._1 {
		info.format, info.usage = sdl.GetGPUSwapchainTextureFormat(ctx.device, ctx.window), {.COLOR_TARGET}
		targets.msaa_color = sdl.CreateGPUTexture(ctx.device, info)
	}
}
