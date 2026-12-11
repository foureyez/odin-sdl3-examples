APP         := app
APP_DEBUG   := app_debug
APP_RELEASE := app_release
SHADERC     := compile_shaders
EXAMPLE     ?= UboQuad

ODIN_SOURCES := $(wildcard src/*.odin src/*/*.odin)

.DEFAULT_GOAL := help
.PHONY: help build debug release run run-debug run-release shaders check examples clean

help: ## Show this help
	@echo "Usage: make <target> [EXAMPLE=<name>]"
	@echo
	@awk 'BEGIN {FS = ":.*## "} /^[a-z-]+:.*## / {printf "  %-14s %s\n", $$1, $$2}' $(MAKEFILE_LIST)
	@echo
	@echo "Examples (default: $(EXAMPLE)):"
	@$(MAKE) --no-print-directory examples | sed 's/^/  /'

build: $(APP) ## Build the app

debug: $(APP_DEBUG) ## Build the app with debug info

release: $(APP_RELEASE) ## Build the app with aggressive optimizations

run: $(APP) ## Run an example, e.g. make run EXAMPLE=TexturedModel
	./$(APP) $(EXAMPLE)

run-debug: $(APP_DEBUG) ## Run an example from the debug build
	./$(APP_DEBUG) $(EXAMPLE)

run-release: $(APP_RELEASE) ## Run an example from the release build
	./$(APP_RELEASE) $(EXAMPLE)

shaders: $(SHADERC) ## Compile changed .slang shaders (the app also does this on startup and when pressing R)
	./$(SHADERC)

check: ## Type check and vet the Odin code
	odin check src -vet -strict-style
	odin check tools/compile_shaders -vet -strict-style

examples: ## List the available examples
	@sed -n '/^Example :: enum {/,/^}/{s/[[:space:]]*\([A-Za-z]*\),/\1/p;}' src/main.odin

clean: ## Remove build artifacts and compiled shaders
	rm -rf $(APP) $(APP_DEBUG) $(APP_RELEASE) $(SHADERC) *.dSYM assets/shaders/compiled

$(APP): $(ODIN_SOURCES)
	odin build src -out:$@

$(APP_DEBUG): $(ODIN_SOURCES)
	odin build src -debug -out:$@

$(APP_RELEASE): $(ODIN_SOURCES)
	odin build src -o:aggressive -out:$@

$(SHADERC): tools/compile_shaders/main.odin src/shaderc/shaderc.odin
	odin build tools/compile_shaders -out:$@
