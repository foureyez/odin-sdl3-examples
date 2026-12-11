#!/usr/bin/env bash
# Compiles every assets/shaders/<name>.slang into compiled/<name>.<stage>.{spv,msl,json}, where <stage> is
# vert, frag or comp depending on which of `vertexMain`, `fragmentMain` and `computeMain` the file defines.
# The .json is slang's reflection output, used at runtime to fill in the shader's resource counts.
# Requires `slangc` from https://github.com/shader-slang/slang on PATH.
#
# Resource bindings must follow SDL's conventions (https://wiki.libsdl.org/SDL3/SDL_CreateGPUShader). Declare every
# resource with both `[[vk::binding(index, set)]]` for SPIR-V and `register(<type><index>, space<set>)` for Metal:
#
#   SPIR-V set                vertex  fragment  compute
#   textures, storage buffers 0       2         0 (read-only), 1 (read-write)
#   uniform buffers           1       3         2
#
#   Metal register index: textures t0.., uniform buffers b0.., storage buffers t<uniform buffer count>..,
#   read-write storage textures u0.., counted separately per stage. The space only keeps slang from reporting
#   overlaps between stages and doesn't affect the Metal output.
#
# Vertex shader inputs are matched to the fields of the Odin vertex struct by order.
set -euo pipefail

cd "$(dirname "$0")"
mkdir -p compiled

# Odin matrices are column-major in memory
SLANG_FLAGS=(-matrix-layout-column-major -fvk-use-entrypoint-name -warnings-as-errors all)

for source in *.slang; do
    name="${source%.slang}"
    echo "compiling $source"
    for stage in vertex fragment compute; do
        entry="${stage}Main"
        grep -qw "$entry" "$source" || continue
        out="compiled/$name.${stage:0:4}"
        slangc "$source" "${SLANG_FLAGS[@]}" -entry "$entry" -stage "$stage" -target spirv -o "$out.spv" -reflection-json "$out.json"
        slangc "$source" "${SLANG_FLAGS[@]}" -entry "$entry" -stage "$stage" -target metal -o "$out.msl"
    done
done
