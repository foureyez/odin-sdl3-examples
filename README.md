# Odin SDL3 GPU API Examples

Small, self-contained examples of the [SDL3 GPU API](https://wiki.libsdl.org/SDL3/CategoryGPU) written in
[Odin](https://odin-lang.org), with shaders written in [Slang](https://shader-slang.org).

Based on [TheSpydog/SDL_gpu_examples](https://github.com/TheSpydog/SDL_gpu_examples).

## Examples

| Name             | Source                                                    | Shows                                                               |
| ---------------- | --------------------------------------------------------- | ------------------------------------------------------------------- |
| `Clear`          | [clear_screen.odin](src/examples/clear_screen.odin)       | Acquiring the swapchain and clearing it to a colour                 |
| `Triangle`       | [basic_triangle.odin](src/examples/basic_triangle.odin)   | A graphics pipeline drawing a triangle with no vertex buffer        |
| `Quad`           | [quad.odin](src/examples/quad.odin)                       | Vertex and index buffers with per-vertex colours                    |
| `TexturedQuad`   | [textured_quad.odin](src/examples/textured_quad.odin)     | Uploading an image to a texture and sampling it                     |
| `UboQuad`        | [ubo_quad.odin](src/examples/ubo_quad.odin)               | Pushing a model-view-projection matrix as uniform data              |
| `TexturedModel`  | [textured_model.odin](src/examples/textured_model.odin)   | Loading an OBJ model and PNG texture, with a depth buffer           |
| `LitModel`       | [lit_model.odin](src/examples/lit_model.odin)             | Directional lighting from mesh normals and a fragment uniform       |
| `Instancing`     | [instancing.odin](src/examples/instancing.odin)           | Instanced draws reading per-instance data from a storage buffer     |
| `CameraControls` | [camera_controls.odin](src/examples/camera_controls.odin) | A first person fly camera, rendered with 4x MSAA                    |
| `Compute`        | [compute.odin](src/examples/compute.odin)                 | A compute shader writing to a storage texture blitted to the screen |
| `TtfRender`      | [ttf_render.odin](src/examples/ttf_render.odin)           | Text rendering with SDL_ttf and the SDL 2D renderer                 |

Shared helpers (pipelines, buffers, textures, frames) are in [common.odin](src/examples/common.odin),
[gpu.odin](src/examples/gpu.odin) and [shaders.odin](src/examples/shaders.odin).

## Controls

| Key                         | Action                                                                 |
| --------------------------- | ---------------------------------------------------------------------- |
| `R`                         | Recompile the shaders and rebuild every pipeline, without restarting   |
| `F12`                       | Save the current frame to `screenshot.png`                             |
| `Escape`                    | Quit                                                                   |
| `WASD`, `Space`, `L Shift`  | Move the camera (`CameraControls`)                                     |
| Hold right mouse button     | Look around (`CameraControls`)                                         |

## Requirements

- [Odin](https://odin-lang.org) (tested with `dev-2026-12`)
- [SDL3](https://github.com/libsdl-org/SDL) and [SDL3_ttf](https://github.com/libsdl-org/SDL_ttf) installed as system
  libraries (the `examples` package imports `vendor:sdl3/ttf`, so it is needed to link)
- [`slangc`](https://github.com/shader-slang/slang) on `PATH` to compile shaders

## Usage

```sh
make                              # list all targets and examples
make run                          # build and run the default example (UboQuad)
make run EXAMPLE=TexturedModel    # ... or pick one by name
make run-debug EXAMPLE=Quad       # same, using a debug build
make shaders                      # compile changed shaders without running the app
make check                        # type check and vet
make clean                        # remove build artifacts and compiled shaders
```

The built binary takes the example name as its only argument, e.g. `./app TexturedQuad`. Debug builds enable the GPU
backend's validation layer.

Shaders are compiled by [shaderc.odin](src/shaderc/shaderc.odin), which runs `slangc` on every
`assets/shaders/*.slang` whose compiled output is missing or older than the source. The app does this on startup
and again when you press `R`, so editing a shader and pressing `R` reloads just that shader. The compiled output is
not committed. `./compile_shaders --force` recompiles everything.

Setting `SCREENSHOT=<path>` saves frame 60 to that path and exits, e.g.
`SCREENSHOT=out.png ./app_debug LitModel`, which is useful for checking an example without watching it.

## License

[GPL-3.0](LICENSE). The bundled [Inter](https://github.com/rsms/inter) font is licensed under the
[SIL Open Font License](assets/fonts/OFL.txt).
