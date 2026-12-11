package main

import "core:log"
import "core:mem"
import "core:os"
import "core:reflect"
import "examples"
import sdl "vendor:sdl3"

Example :: enum {
	Clear,
	Triangle,
	Quad,
	TexturedQuad,
	UboQuad,
	TexturedModel,
	LitModel,
	Instancing,
	CameraControls,
	Compute,
	TtfRender,
	SnakeGame,
}

main :: proc() {
	context.logger = log.create_console_logger(.Debug when ODIN_DEBUG else .Info)

	tracking_allocator: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracking_allocator, context.allocator)
	context.allocator = mem.tracking_allocator(&tracking_allocator)
	defer report_leaks(&tracking_allocator)

	// Usage: app [example], e.g. `app TexturedModel`
	example_type := Example.TtfRender
	if len(os.args) > 1 {
		ok: bool
		if example_type, ok = reflect.enum_from_name(Example, os.args[1]); !ok {
			log.panicf("unknown example: %q, expected one of: %v", os.args[1], reflect.enum_field_names(Example))
		}
	}

	if !sdl.Init({.VIDEO}) {
		log.panicf("unable to initialize sdl, error: %s", sdl.GetError())
	}
	defer sdl.Quit()

	// Uses the SDL 2D renderer and creates its own window
	if example_type == .TtfRender {
		examples.ttf_render()
		return
	}

	// Debug builds enable the backend's validation layers, which report API misuse
	device := sdl.CreateGPUDevice({.SPIRV, .MSL}, ODIN_DEBUG, nil) // Pass nil for sdl to auto select the correct device type (vulkan, metal)
	if device == nil {
		log.panicf("unable to initialize gpu device, error: %s", sdl.GetError())
	}

	window := sdl.CreateWindow("sdl demo", 1280, 720, {.RESIZABLE, .MAXIMIZED, .HIGH_PIXEL_DENSITY})
	if window == nil {
		log.panicf("unable to initialize window, error: %s", sdl.GetError())
	}

	if !sdl.ClaimWindowForGPUDevice(device, window) {
		log.panicf("unable to claim window for gpu device, error: %s", sdl.GetError())
	}
	log.infof("running %v on %s, press R to reload shaders, Escape to quit", example_type, sdl.GetGPUDeviceDriver(device))

	examples.init(window, device)
	defer examples.destroy()

	switch example_type {
	case .Clear:
		examples.clear_screen()
	case .Triangle:
		examples.basic_triangle()
	case .Quad:
		examples.quad()
	case .TexturedQuad:
		examples.textured_quad()
	case .UboQuad:
		examples.ubo_quad()
	case .TexturedModel:
		examples.textured_model()
	case .LitModel:
		examples.lit_model()
	case .Instancing:
		examples.instancing()
	case .CameraControls:
		examples.camera_controls()
	case .Compute:
		examples.compute()
	case .TtfRender:
		unreachable()
	case .SnakeGame:
	// 	examples.snake_game()
	}
}

report_leaks :: proc(tracking_allocator: ^mem.Tracking_Allocator) {
	if len(tracking_allocator.allocation_map) > 0 {
		log.warnf("Leaked allocation count: %v", len(tracking_allocator.allocation_map))
	}
	for _, entry in tracking_allocator.allocation_map {
		log.warnf("%v: Leaked %v bytes", entry.location, entry.size)
	}
	for entry in tracking_allocator.bad_free_array {
		log.warnf("%v: Bad free of %p", entry.location, entry.memory)
	}
	mem.tracking_allocator_destroy(tracking_allocator)
}
