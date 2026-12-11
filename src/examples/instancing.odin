package examples

import "core:math"
import "core:math/linalg"
import sdl "vendor:sdl3"

// Draws a grid of spinning cars with a single instanced draw call per model. Per-instance positions are read from a
// storage buffer in the vertex shader. The camera slowly orbits the grid.
instancing :: proc() {
	scene := create_car_grid(sample_count = ._1)

	ORBIT_SPEED :: 0.15 // radians per second
	ORBIT_RADIUS :: 30
	for handle_events() {
		frame := begin_frame() or_continue
		angle := frame.time * ORBIT_SPEED
		eye := [3]f32{math.cos(angle) * ORBIT_RADIUS, 12, math.sin(angle) * ORBIT_RADIUS}
		view := linalg.matrix4_look_at_f32(eye, {0, 0, 0}, {0, 1, 0})
		draw_car_grid(scene, frame, perspective(frame) * view)
		end_frame(frame)
	}
}

// Matches `Instance` in instanced.slang
@(private = "file")
Instance :: struct {
	offset_phase: [4]f32, // xyz: world position, w: rotation phase in radians
}

CarGrid :: struct {
	pipeline:       ^Pipeline,
	meshes:         [2]Mesh,
	instances:      [2]^sdl.GPUBuffer,
	instance_count: u32,
	texture:        ^sdl.GPUTexture,
	sampler:        ^sdl.GPUSampler,
	sample_count:   sdl.GPUSampleCount,
}

// Creates the resources for a GRID_SIZE x GRID_SIZE grid alternating between taxis and ambulances.
create_car_grid :: proc(sample_count: sdl.GPUSampleCount) -> (scene: CarGrid) {
	GRID_SIZE :: 16
	SPACING :: 4

	scene.sample_count = sample_count
	scene.pipeline = create_pipeline(
		{shader = "instanced", vertex_type = MeshVertex, depth_test = true, cull_mode = .BACK, sample_count = sample_count},
	)
	scene.meshes = {load_mesh("taxi.obj"), load_mesh("ambulance.obj")}
	// Mipmaps with linear filtering avoid shimmering on distant cars
	scene.texture = load_texture("textures/colormap.png", mipmaps = true)
	scene.sampler = create_sampler(.LINEAR, .LINEAR)

	// One instance buffer per model, each holding every other cell of the grid
	instances: [2][dynamic]Instance
	defer for list in instances {
		delete(list)
	}
	for x in 0 ..< GRID_SIZE {
		for z in 0 ..< GRID_SIZE {
			position := ([2]f32{f32(x), f32(z)} - (GRID_SIZE - 1) / 2.0) * SPACING
			phase := f32(x * 7 + z * 13) // arbitrary, so cars don't all face the same way
			append(&instances[(x + z) % 2], Instance{offset_phase = {position.x, 0, position.y, phase}})
		}
	}
	for list, i in instances {
		scene.instances[i] = create_buffer({.GRAPHICS_STORAGE_READ}, list[:], "InstanceBuffer")
	}
	scene.instance_count = GRID_SIZE * GRID_SIZE / 2
	return scene
}

draw_car_grid :: proc(scene: CarGrid, frame: Frame, view_proj: matrix[4, 4]f32) {
	// Matches `Camera` in instanced.slang
	Camera :: struct {
		view_proj: matrix[4, 4]f32,
		time:      [4]f32,
	}
	camera := Camera {
		view_proj = view_proj,
		time      = {frame.time, 0, 0, 0},
	}
	light := SUN

	render_pass := begin_render_pass(frame, sdl.FColor{0.45, 0.6, 0.8, 1}, depth = true, sample_count = scene.sample_count)
	sdl.BindGPUGraphicsPipeline(render_pass, scene.pipeline.handle)
	sdl.PushGPUVertexUniformData(frame.command_buffer, 0, &camera, size_of(camera))
	sdl.PushGPUFragmentUniformData(frame.command_buffer, 0, &light, size_of(light))
	bind_fragment_texture(render_pass, scene.texture, scene.sampler)
	for mesh, i in scene.meshes {
		instance_buffer := scene.instances[i]
		sdl.BindGPUVertexStorageBuffers(render_pass, 0, &instance_buffer, 1)
		draw_mesh(render_pass, mesh, scene.instance_count)
	}
	sdl.EndGPURenderPass(render_pass)
}
