#!/bin/bash
# Builds the vendored Sony protocol library (libmdr, libmdr-bt) and its one
# dependency (fmt) as static libraries, and collects them in build/libmdr/lib.
# CMake downloads fmt (tag 12.1.0) from GitHub. Extra arguments go to the
# CMake configure step: -DFETCHCONTENT_SOURCE_DIR_FMT=<folder> uses a copy of
# fmt that is already on disk and needs no network.
set -euo pipefail

cd "$(dirname "$0")/.."

SRC=vendor/SonyHeadphonesClient
BUILD=build/libmdr/cmake
OUT=build/libmdr/lib

if [ ! -f "$SRC/CMakeLists.txt" ]; then
    echo "error: $SRC is empty. Run: git submodule update --init" >&2
    exit 1
fi

cmake -S "$SRC" -B "$BUILD" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=27.0 \
    -DMDR_BUILD_CLIENT=OFF \
    -DMDR_BUILD_TESTING=OFF \
    -DMDR_BUILD_SHARED=OFF \
    -DMDR_BUILD_CODEGEN=OFF \
    -DMDR_BUILD_WITH_IPO=OFF \
    "$@"

cmake --build "$BUILD" --target mdr mdr-bt --parallel

mkdir -p "$OUT"
for lib in libmdr.a libmdr-bt.a libfmt.a; do
    found=$(find "$BUILD" -name "$lib" -type f | head -n 1)
    if [ -z "$found" ]; then
        echo "error: $lib was not produced by the CMake build" >&2
        exit 1
    fi
    cp "$found" "$OUT/$lib"
done

echo "Static libraries are in $OUT:"
ls "$OUT"
