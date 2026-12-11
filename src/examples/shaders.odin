package examples

import "core:encoding/json"
import "core:fmt"
import "core:log"
import "core:os"
import "core:reflect"
import "core:slice"
import "core:strings"
import sdl "vendor:sdl3"
import "../shaderc"

// Compiles the shaders in assets/shaders that changed since they were last compiled. Returns the names of the
// recompiled shaders, allocated with the temp allocator.
compile_shaders :: proc() -> (compiled: []string, ok: bool) {
	return shaderc.compile_shaders(asset_path("shaders"))
}

// The resource counts SDL needs to create a shader, read from slang's reflection output.
ShaderResources :: struct {
	samplers:                   u32,
	storage_textures:           u32,
	storage_buffers:            u32,
	uniform_buffers:            u32,
	readwrite_storage_textures: u32,
	readwrite_storage_buffers:  u32,
	threadgroup_size:           [3]u32,
}

CompiledShader :: struct {
	code:       []byte,
	format:     sdl.GPUShaderFormat,
	entrypoint: cstring,
	resources:  ShaderResources,
}

// Reads one stage of assets/shaders/<name>.slang compiled for the device's backend, allocated with the temp allocator.
read_compiled_shader :: proc(name: string, stage: shaderc.Stage) -> (shader: CompiledShader, ok: bool) {
	extension: string
	backend_formats := sdl.GetGPUShaderFormats(ctx.device)
	switch {
	case .SPIRV in backend_formats:
		extension, shader.format = "spv", {.SPIRV}
	case .MSL in backend_formats:
		extension, shader.format = "msl", {.MSL}
	case:
		log.errorf("gpu device does not support any of the compiled shader formats: %v", backend_formats)
		return
	}

	base_path := shaderc.output_path(asset_path("shaders"), name, stage)
	code_path := fmt.tprintf("%s.%s", base_path, extension)
	err: os.Error
	if shader.code, err = os.read_entire_file(code_path, context.temp_allocator); err != nil {
		log.errorf("unable to read shader: %s, error: %v", code_path, err)
		return
	}
	shader.entrypoint = strings.clone_to_cstring(shaderc.STAGE_INFO[stage].entrypoint, context.temp_allocator)
	shader.resources = read_shader_resources(fmt.tprintf("%s.json", base_path)) or_return
	return shader, true
}

@(private = "file")
read_shader_resources :: proc(reflection_path: string) -> (resources: ShaderResources, ok: bool) {
	data, err := os.read_entire_file(reflection_path, context.temp_allocator)
	if err != nil {
		log.errorf("unable to read shader reflection: %s, error: %v", reflection_path, err)
		return
	}

	Binding :: struct {
		used: int,
	}
	Reflection :: struct {
		parameters:   []struct {
			name: string,
			type: struct {
				kind:       string,
				base_shape: string `json:"baseShape"`,
				access:     string,
			},
		},
		entry_points: []struct {
			threadgroup_size: [3]u32 `json:"threadGroupSize"`,
			bindings:         []struct {
				name:     string,
				binding:  Binding,
				bindings: []Binding,
			},
		} `json:"entryPoints"`,
	}
	reflection: Reflection
	if json_err := json.unmarshal(data, &reflection, allocator = context.temp_allocator); json_err != nil || len(reflection.entry_points) != 1 {
		log.errorf("unable to parse shader reflection: %s, error: %v", reflection_path, json_err)
		return
	}

	entry_point := reflection.entry_points[0]
	resources.threadgroup_size = entry_point.threadgroup_size
	for binding in entry_point.bindings {
		used := binding.binding.used != 0
		for b in binding.bindings {
			used ||= b.used != 0
		}
		if !used {
			continue
		}

		for param in reflection.parameters {
			if param.name != binding.name {
				continue
			}
			read_write := param.type.access == "readWrite" || param.type.access == "write"
			switch {
			case param.type.kind == "constantBuffer":
				resources.uniform_buffers += 1
			case param.type.kind != "resource":
				log.warnf("%s: unsupported shader parameter: %s (%s)", reflection_path, param.name, param.type.kind)
			case param.type.base_shape == "structuredBuffer" || param.type.base_shape == "byteAddressBuffer":
				if read_write {
					resources.readwrite_storage_buffers += 1
				} else {
					resources.storage_buffers += 1
				}
			case read_write:
				resources.readwrite_storage_textures += 1
			case:
				resources.samplers += 1
			}
		}
	}
	return resources, true
}

load_shader :: proc(name: string, stage: shaderc.Stage) -> ^sdl.GPUShader {
	assert(stage != .Compute, "use create_compute_pipeline for compute shaders")
	compiled, ok := read_compiled_shader(name, stage)
	if !ok {
		return nil
	}
	shader := sdl.CreateGPUShader(
		ctx.device,
		sdl.GPUShaderCreateInfo {
			code = raw_data(compiled.code),
			code_size = len(compiled.code),
			entrypoint = compiled.entrypoint,
			format = compiled.format,
			stage = .VERTEX if stage == .Vertex else .FRAGMENT,
			num_samplers = compiled.resources.samplers,
			num_storage_textures = compiled.resources.storage_textures,
			num_storage_buffers = compiled.resources.storage_buffers,
			num_uniform_buffers = compiled.resources.uniform_buffers,
		},
	)
	if shader == nil {
		log.errorf("unable to create %v shader: %s, error: %s", stage, name, sdl.GetError())
	}
	return shader
}

PipelineDesc :: struct {
	shader:       string, // assets/shaders/<shader>.slang, which must define `vertexMain` and `fragmentMain`
	// Vertex struct whose fields map, in order, to the vertex shader inputs. nil when not using a vertex buffer.
	vertex_type:  typeid,
	depth_test:   bool,
	sample_count: sdl.GPUSampleCount,
	cull_mode:    sdl.GPUCullMode,
}

Pipeline :: struct {
	desc:   PipelineDesc,
	handle: ^sdl.GPUGraphicsPipeline,
}

// Creates a graphics pipeline that renders to the swapchain. It is rebuilt when shaders are reloaded with R.
create_pipeline :: proc(desc: PipelineDesc) -> ^Pipeline {
	handle := build_graphics_pipeline(desc)
	if handle == nil {
		log.panicf("unable to create graphics pipeline for shader: %s", desc.shader)
	}
	pipeline := new_clone(Pipeline{desc = desc, handle = handle})
	append(&ctx.pipelines, pipeline)
	return pipeline
}

@(private = "file")
build_graphics_pipeline :: proc(desc: PipelineDesc) -> ^sdl.GPUGraphicsPipeline {
	vert_shader := load_shader(desc.shader, .Vertex)
	defer sdl.ReleaseGPUShader(ctx.device, vert_shader)
	frag_shader := load_shader(desc.shader, .Fragment)
	defer sdl.ReleaseGPUShader(ctx.device, frag_shader)
	if vert_shader == nil || frag_shader == nil {
		return nil
	}

	color_target := sdl.GPUColorTargetDescription {
		format = sdl.GetGPUSwapchainTextureFormat(ctx.device, ctx.window),
	}
	info := sdl.GPUGraphicsPipelineCreateInfo {
		vertex_shader = vert_shader,
		fragment_shader = frag_shader,
		primitive_type = .TRIANGLELIST,
		rasterizer_state = {fill_mode = .FILL, cull_mode = desc.cull_mode, front_face = .COUNTER_CLOCKWISE},
		multisample_state = {sample_count = desc.sample_count},
		target_info = {color_target_descriptions = &color_target, num_color_targets = 1},
	}

	vertex_buffer: sdl.GPUVertexBufferDescription
	if desc.vertex_type != nil {
		attributes := vertex_attributes(desc.vertex_type)
		vertex_buffer = {
			slot       = 0,
			pitch      = u32(type_info_of(desc.vertex_type).size),
			input_rate = .VERTEX,
		}
		info.vertex_input_state = {
			vertex_buffer_descriptions = &vertex_buffer,
			num_vertex_buffers         = 1,
			vertex_attributes          = raw_data(attributes),
			num_vertex_attributes      = u32(len(attributes)),
		}
	}

	if desc.depth_test {
		info.depth_stencil_state = {enable_depth_test = true, enable_depth_write = true, compare_op = .LESS_OR_EQUAL}
		info.target_info.has_depth_stencil_target = true
		info.target_info.depth_stencil_format = DEPTH_FORMAT
	}

	pipeline := sdl.CreateGPUGraphicsPipeline(ctx.device, info)
	if pipeline == nil {
		log.errorf("unable to create graphics pipeline for shader: %s, error: %s", desc.shader, sdl.GetError())
	}
	return pipeline
}

// Derives one vertex attribute per struct field, with locations in field order.
@(private = "file")
vertex_attributes :: proc(vertex_type: typeid) -> []sdl.GPUVertexAttribute {
	fields := reflect.struct_fields_zipped(vertex_type)
	attributes := make([]sdl.GPUVertexAttribute, len(fields), context.temp_allocator)
	for field, i in fields {
		format: sdl.GPUVertexElementFormat
		switch field.type.id {
		case [2]f32:
			format = .FLOAT2
		case [3]f32:
			format = .FLOAT3
		case [4]f32:
			format = .FLOAT4
		case [4]u8:
			format = .UBYTE4_NORM
		case:
			log.panicf("unsupported vertex field type: %v.%s: %v", vertex_type, field.name, field.type.id)
		}
		attributes[i] = {location = u32(i), buffer_slot = 0, format = format, offset = u32(field.offset)}
	}
	return attributes
}

ComputePipeline :: struct {
	shader:           string,
	handle:           ^sdl.GPUComputePipeline,
	threadgroup_size: [3]u32,
}

// Creates a compute pipeline from assets/shaders/<shader>.slang, which must define `computeMain`. It is rebuilt when
// shaders are reloaded with R.
create_compute_pipeline :: proc(shader: string) -> ^ComputePipeline {
	pipeline := new_clone(ComputePipeline{shader = shader})
	if !build_compute_pipeline(pipeline) {
		log.panicf("unable to create compute pipeline for shader: %s", shader)
	}
	append(&ctx.compute_pipelines, pipeline)
	return pipeline
}

@(private = "file")
build_compute_pipeline :: proc(pipeline: ^ComputePipeline) -> bool {
	compiled := read_compiled_shader(pipeline.shader, .Compute) or_return
	resources := compiled.resources
	handle := sdl.CreateGPUComputePipeline(
		ctx.device,
		sdl.GPUComputePipelineCreateInfo {
			code = raw_data(compiled.code),
			code_size = len(compiled.code),
			entrypoint = compiled.entrypoint,
			format = compiled.format,
			num_samplers = resources.samplers,
			num_readonly_storage_textures = resources.storage_textures,
			num_readonly_storage_buffers = resources.storage_buffers,
			num_readwrite_storage_textures = resources.readwrite_storage_textures,
			num_readwrite_storage_buffers = resources.readwrite_storage_buffers,
			num_uniform_buffers = resources.uniform_buffers,
			threadcount_x = resources.threadgroup_size.x,
			threadcount_y = resources.threadgroup_size.y,
			threadcount_z = resources.threadgroup_size.z,
		},
	)
	if handle == nil {
		log.errorf("unable to create compute pipeline for shader: %s, error: %s", pipeline.shader, sdl.GetError())
		return false
	}
	sdl.ReleaseGPUComputePipeline(ctx.device, pipeline.handle)
	pipeline.handle = handle
	pipeline.threadgroup_size = resources.threadgroup_size
	return true
}

// Recompiles the shaders that changed on disk and rebuilds the pipelines using them. Pipelines whose shaders fail to
// compile or load keep their previous version.
reload_shaders :: proc() {
	compiled, ok := compile_shaders()
	if !ok {
		log.error("some shaders failed to compile, their pipelines keep the previous version")
	}
	if len(compiled) == 0 {
		log.info("no shader changes to reload")
		return
	}

	for pipeline in ctx.pipelines {
		if !slice.contains(compiled, pipeline.desc.shader) {
			continue
		}
		if handle := build_graphics_pipeline(pipeline.desc); handle != nil {
			sdl.ReleaseGPUGraphicsPipeline(ctx.device, pipeline.handle)
			pipeline.handle = handle
			log.infof("reloaded %s", pipeline.desc.shader)
		}
	}
	for pipeline in ctx.compute_pipelines {
		if slice.contains(compiled, pipeline.shader) && build_compute_pipeline(pipeline) {
			log.infof("reloaded %s", pipeline.shader)
		}
	}
}
