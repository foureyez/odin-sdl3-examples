# Odin SDL3 GPU API Examples

- Based on [https://github.com/TheSpydog/SDL_gpu_examples]("https://github.com/TheSpydog/SDL_gpu_examples")

## Requirements

- [Odin](https://odin-lang.org)
- SDL3 (and SDL3_ttf for the ttf example)
- [`slangc`](https://github.com/shader-slang/slang) to compile shaders

## Usage

```sh
make                              # list all targets and examples
make run EXAMPLE=TexturedModel    # compile shaders, build and run an example
make shaders                      # compile all assets/shaders/*.slang to SPIR-V and MSL
make check                        # type check and vet
```

Each `assets/shaders/<name>.slang` defines a `vertexMain` and `fragmentMain` entry point and is compiled to
`assets/shaders/compiled/<name>.{vert,frag}.{spv,msl}`.
