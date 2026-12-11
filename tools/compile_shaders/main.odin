// Usage: compile_shaders [--force] [dir]
// Compiles the changed .slang shaders in `dir` (default: assets/shaders), or all of them with --force.
package main

import "core:log"
import "core:os"
import "../../src/shaderc"

main :: proc() {
	context.logger = log.create_console_logger(.Info, {.Level, .Terminal_Color})

	dir := "assets/shaders"
	force := false
	for arg in os.args[1:] {
		switch arg {
		case "--force":
			force = true
		case:
			dir = arg
		}
	}

	compiled, ok := shaderc.compile_shaders(dir, force)
	if !ok {
		os.exit(1)
	}
	if len(compiled) == 0 {
		log.info("shaders are up to date")
	}
}
