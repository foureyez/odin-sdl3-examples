// Compiles the .slang shaders with `slangc` (https://github.com/shader-slang/slang), which must be on PATH.
//
// Every <dir>/<name>.slang is compiled to <dir>/compiled/<name>.<stage>.{spv,msl,json}, where <stage> is vert, frag
// or comp depending on which of `vertexMain`, `fragmentMain` and `computeMain` the file defines. The .json is
// slang's reflection output, used at runtime to fill in each shader's resource counts. Shaders whose outputs are
// newer than their source are skipped.
//
// Resource bindings must follow SDL's conventions (https://wiki.libsdl.org/SDL3/SDL_CreateGPUShader). Declare every
// resource with both `[[vk::binding(index, set)]]` for SPIR-V and `register(<type><index>, space<set>)` for Metal:
//
//   SPIR-V set                vertex  fragment  compute
//   textures, storage buffers 0       2         0 (read-only), 1 (read-write)
//   uniform buffers           1       3         2
//
//   Metal register index: textures t0.., uniform buffers b0.., storage buffers t<uniform buffer count>..,
//   read-write storage textures u0.., counted separately per stage. The space only keeps slang from reporting
//   overlaps between stages and doesn't affect the Metal output.
//
// Vertex shader inputs are matched to the fields of the Odin vertex struct by order.
package shaderc

import "core:fmt"
import "core:log"
import "core:os"
import "core:strings"
import "core:time"

Stage :: enum {
	Vertex,
	Fragment,
	Compute,
}

STAGE_INFO := [Stage]struct {
	suffix:     string, // used in compiled file names
	entrypoint: string,
	slang_name: string,
} {
	.Vertex   = {"vert", "vertexMain", "vertex"},
	.Fragment = {"frag", "fragmentMain", "fragment"},
	.Compute  = {"comp", "computeMain", "compute"},
}

// Odin matrices are column-major in memory
@(private = "file")
SLANG_FLAGS :: []string{"-matrix-layout-column-major", "-fvk-use-entrypoint-name", "-warnings-as-errors", "all"}

// Returns the path of a compiled output without its extension, e.g. <dir>/compiled/model.vert
output_path :: proc(dir, name: string, stage: Stage, allocator := context.temp_allocator) -> string {
	return fmt.aprintf("%s/compiled/%s.%s", dir, name, STAGE_INFO[stage].suffix, allocator = allocator)
}

// Compiles every .slang file in `dir` whose outputs are missing or older than the source, or all of them with
// `force`. Returns the names (without extension) of the shaders that were compiled, and false if any failed.
compile_shaders :: proc(dir: string, force := false, allocator := context.temp_allocator) -> (compiled: []string, ok: bool) {
	entries, err := os.read_all_directory_by_path(dir, context.temp_allocator)
	if err != nil {
		log.errorf("unable to read shader directory: %s, error: %v", dir, err)
		return nil, false
	}
	_ = os.make_directory(fmt.tprintf("%s/compiled", dir)) // fails harmlessly if it already exists

	compiled_names := make([dynamic]string, allocator)
	ok = true
	for entry in entries {
		if os.ext(entry.name) != ".slang" {
			continue
		}
		name := os.stem(entry.name)
		stages := stages_in_source(entry.fullpath) or_continue
		if !force && is_up_to_date(dir, name, stages, entry.modification_time) {
			continue
		}

		log.infof("compiling %s", entry.name)
		if compile_shader(dir, name, entry.fullpath, stages) {
			append(&compiled_names, strings.clone(name, allocator))
		} else {
			ok = false
		}
	}
	return compiled_names[:], ok
}

@(private = "file")
stages_in_source :: proc(path: string) -> (stages: bit_set[Stage], ok: bool) {
	source, err := os.read_entire_file(path, context.temp_allocator)
	if err != nil {
		log.errorf("unable to read shader: %s, error: %v", path, err)
		return {}, false
	}
	for info, stage in STAGE_INFO {
		if strings.contains(string(source), info.entrypoint) {
			stages += {stage}
		}
	}
	if stages == {} {
		log.warnf("%s defines none of vertexMain, fragmentMain or computeMain, skipping", path)
		return {}, false
	}
	return stages, true
}

// slangc doesn't rewrite text outputs (like .msl) whose content didn't change, so their modification times can't
// be compared against the source. A stamp file written after each successful compile is used instead.
@(private = "file")
stamp_path :: proc(dir, name: string) -> string {
	return fmt.tprintf("%s/compiled/%s.stamp", dir, name)
}

@(private = "file")
is_up_to_date :: proc(dir, name: string, stages: bit_set[Stage], source_time: time.Time) -> bool {
	stamp_time, err := os.modification_time_by_path(stamp_path(dir, name))
	if err != nil || time.diff(source_time, stamp_time) < 0 {
		return false
	}
	for stage in stages {
		for extension in ([]string{"spv", "msl", "json"}) {
			if !os.exists(fmt.tprintf("%s.%s", output_path(dir, name, stage), extension)) {
				return false
			}
		}
	}
	return true
}

@(private = "file")
compile_shader :: proc(dir, name, source_path: string, stages: bit_set[Stage]) -> bool {
	_ = os.remove(stamp_path(dir, name))
	for stage in stages {
		out := output_path(dir, name, stage)
		info := STAGE_INFO[stage]
		common := []string{"slangc", source_path, "-entry", info.entrypoint, "-stage", info.slang_name}
		targets := [][]string {
			{"-target", "spirv", "-o", fmt.tprintf("%s.spv", out), "-reflection-json", fmt.tprintf("%s.json", out)},
			{"-target", "metal", "-o", fmt.tprintf("%s.msl", out)},
		}
		for target in targets {
			command := make([dynamic]string, context.temp_allocator)
			append(&command, ..common)
			append(&command, ..SLANG_FLAGS)
			append(&command, ..target)
			if !run(command[:]) {
				return false
			}
		}
	}
	if err := os.write_entire_file(stamp_path(dir, name), []byte{}); err != nil {
		log.warnf("unable to write %s, error: %v", stamp_path(dir, name), err)
	}
	return true
}

@(private = "file")
run :: proc(command: []string) -> bool {
	state, _, stderr, err := os.process_exec({command = command}, context.temp_allocator)
	if err != nil {
		log.errorf("unable to run %s, error: %v (is it installed and on PATH?)", command[0], err)
		return false
	}
	if !state.success || state.exit_code != 0 {
		log.errorf("%s failed:\n%s", strings.join(command, " ", context.temp_allocator), stderr)
		return false
	}
	return true
}
