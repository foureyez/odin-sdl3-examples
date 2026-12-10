# Odin SDL3 GPU API Examples

Small, self-contained examples of the [SDL3 GPU API](https://wiki.libsdl.org/SDL3/CategoryGPU) written in
[Odin](https://odin-lang.org), with shaders written in [Slang](https://shader-slang.org).

Based on [TheSpydog/SDL_gpu_examples](https://github.com/TheSpydog/SDL_gpu_examples).

## Examples

| Name             | Source                                                       | Shows                                                         |
| ---------------- | ------------------------------------------------------------ | ------------------------------------------------------------- |
| `Clear`          | [clear_screen.odin](examples/clear_screen.odin)               | Acquiring the swapchain and clearing it to a colour           |
| `Triangle`       | [basic_triangle.odin](examples/basic_triangle.odin)           | A graphics pipeline drawing a triangle with no vertex buffer  |
| `Quad`           | [quad.odin](examples/quad.odin)                               | Uploading vertex and index buffers through a transfer buffer  |
| `TexturedQuad`   | [textured_quad.odin](examples/textured_quad.odin)             | Uploading a BMP to a texture and sampling it                  |
| `UboQuad`        | [ubo_quad.odin](examples/ubo_quad.odin)                       | Pushing a model-view-projection matrix as uniform data        |
| `TexturedModel`  | [textured_model.odin](examples/textured_model.odin)           | Loading an OBJ model and PNG texture, with a depth buffer     |
| `CameraControls` | [camera_controls.odin](examples/camera_controls.odin)         | Work in progress, currently the same as `TexturedModel`       |

## Requirements

- [Odin](https://odin-lang.org) (tested with `dev-2026-12`)
- [SDL3](https://github.com/libsdl-org/SDL) and [SDL3_ttf](https://github.com/libsdl-org/SDL_ttf) installed as system
  libraries (the `examples` package imports `vendor:sdl3/ttf`, so it is needed to link)
- [`slangc`](https://github.com/shader-slang/slang) on `PATH` to compile shaders

## Usage

```sh
make                              # list all targets and examples
make run                          # compile shaders, build and run the default example (UboQuad)
make run EXAMPLE=TexturedModel    # ... or pick one by name
make run-debug EXAMPLE=Quad       # same, using a debug build
make shaders                      # compile all shaders
make check                        # type check and vet
make clean                        # remove build artifacts and compiled shaders
```

The built binary takes the example name as its only argument, e.g. `./app TexturedQuad`. Compiled shaders are not
committed, so run `make shaders` first if you launch the binary directly.

## License

[GPL-3.0](LICENSE)
