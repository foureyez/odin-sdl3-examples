#!/usr/bin/env bash
# Compiles every assets/shaders/<name>.slang into compiled/<name>.{vert,frag}.{spv,msl}.
# Each .slang file must define a `vertexMain` and a `fragmentMain` entry point.
# Requires `slangc` from https://github.com/shader-slang/slang on PATH.
set -euo pipefail

cd "$(dirname "$0")"
mkdir -p compiled

# Odin matrices are column-major in memory
SLANG_FLAGS=(-matrix-layout-column-major -fvk-use-entrypoint-name -warnings-as-errors all)

for source in *.slang; do
    name="${source%.slang}"
    echo "compiling $source"
    for stage in vertex fragment; do
        entry="${stage}Main"
        out="compiled/$name.${stage:0:4}"
        slangc "$source" "${SLANG_FLAGS[@]}" -entry "$entry" -stage "$stage" -target spirv -o "$out.spv"
        slangc "$source" "${SLANG_FLAGS[@]}" -entry "$entry" -stage "$stage" -target metal -o "$out.msl"
    done
done
