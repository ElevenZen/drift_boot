#!/usr/bin/env bash

# This script is used to build gRPC, Abseil, and Protobuf from source code.

set -euo pipefail

GRPC_VERSION="v1.85.0"

MakeJobs=$(($(nproc) - 4))
if [ "$MakeJobs" -lt 1 ]; then
    MakeJobs=1
fi

GrpcSrcDir="$drift_package_source_dir/src/grpc"
GrpcOutputDir="$drift_package_source_dir/output/grpc"
AbseilOutputDir="$drift_package_source_dir/output/abseil"
ProtobufOutputDir="$drift_package_source_dir/output/protobuf"

check_git_repo() {
    local dir="$1"
    if [[ ! -d "$dir" ]]; then
        return 2
    fi
    if [[ ! -d "$dir/.git" ]]; then
        return 1
    fi
    # check if inside a git work tree
    if ! git -C "$dir" rev-parse --is-inside-work-tree &>/dev/null; then
        return 1
    fi
    # check git integrity
    if ! git -C "$dir" fsck --no-dangling --connectivity-only &>/dev/null; then
        return 1
    fi
    return 0
}

check_abseil_compiled() {
    local quiet_flag="${1:-0}"
    if [[ ! -f "$AbseilOutputDir/lib64/libabsl_base.a" ]]; then
        [[ "$quiet_flag" -eq 0 ]] && echo "INFO: abseil static library not found in $AbseilOutputDir/lib64." >&2
        return 1
    fi
    # use pkg-config to check if abseil can be loaded
    export PKG_CONFIG_PATH="$AbseilOutputDir/lib64/pkgconfig:$PKG_CONFIG_PATH"
    if ! pkg-config --exists absl_base; then
        [[ "$quiet_flag" -eq 0 ]] && echo "INFO: pkg-config cannot find absl_base in $AbseilOutputDir/lib64/pkgconfig." >&2
        return 1
    fi
    return 0
}

check_protobuf_compiled() {
    local quiet_flag="${1:-0}"
    if [[ ! -f "$ProtobufOutputDir/lib64/libprotobuf.a" ]]; then
        [[ "$quiet_flag" -eq 0 ]] && echo "INFO: protobuf static library not found in $ProtobufOutputDir/lib64." >&2
        return 1
    fi
    # use pkg-config to check if protobuf can be loaded
    export PKG_CONFIG_PATH="$ProtobufOutputDir/lib64/pkgconfig:$PKG_CONFIG_PATH"
    if ! pkg-config --exists protobuf; then
        [[ "$quiet_flag" -eq 0 ]] && echo "INFO: pkg-config cannot find protobuf in $ProtobufOutputDir/lib64/pkgconfig." >&2
        return 1
    fi
    return 0
}

check_grpc_compiled() {
    local quiet_flag="${1:-0}"
    if [[ ! -f "$GrpcOutputDir/lib64/libgrpc++.a" ]]; then
        [[ "$quiet_flag" -eq 0 ]] && echo "INFO: grpc++ static library not found in $GrpcOutputDir/lib64." >&2
        return 1
    fi
    # use pkg-config to check if grpc can be loaded
    export PKG_CONFIG_PATH="$GrpcOutputDir/lib64/pkgconfig:$PKG_CONFIG_PATH"
    if ! pkg-config --exists grpc++; then
        [[ "$quiet_flag" -eq 0 ]] && echo "INFO: pkg-config cannot find grpc++ in $GrpcOutputDir/lib64/pkgconfig." >&2
        return 1
    fi
    return 0
}

download_grpc() {
    if check_git_repo "$GrpcSrcDir"; then
        echo "INFO: grpc source directory already exists and is a valid git repository, skip download." >&2
        return 0
    fi
    if [[ -d "$GrpcSrcDir" ]]; then
        echo "INFO: grpc source directory exists but is not a valid git repository, remove it first." >&2
        rm -rf "$GrpcSrcDir" || exit 1
    fi
    echo "INFO: downloading grpc source code into $GrpcSrcDir ..." >&2
    mkdir -p "$GrpcSrcDir" || {
        echo "ERROR: create grpc source directory failed." >&2
        exit 1
    }
    git clone --recurse-submodules -b "${GRPC_VERSION}" --depth 1 --shallow-submodules https://github.com/grpc/grpc "$GrpcSrcDir" || {
        echo "ERROR: download grpc source code failed." >&2
        exit 1
    }
    if check_git_repo "$GrpcSrcDir"; then
        echo "INFO: grpc source code downloaded successfully." >&2
    else
        echo "ERROR: grpc source code download failed, invalid git repository." >&2
        exit 1
    fi
}

build_abseil() {
    pushd "$GrpcSrcDir/third_party/abseil-cpp"
    mkdir -p build && pushd build
    cmake .. \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_CXX_STANDARD=17 \
        -DBUILD_SHARED_LIBS=OFF \
        -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
        -DCMAKE_INSTALL_PREFIX="$AbseilOutputDir" \
        -DCMAKE_INSTALL_LIBDIR=lib64 \
        -DABSL_PROPAGATE_CXX_STD=ON

    cmake --build . -j"${MakeJobs}"
    cmake --install .
    popd
    popd
}

build_protobuf() {
    pushd "$GrpcSrcDir/third_party/protobuf"
    mkdir -p build && pushd build
    cmake .. \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_CXX_STANDARD=17 \
        -DBUILD_SHARED_LIBS=OFF \
        -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
        -DCMAKE_INSTALL_PREFIX="$ProtobufOutputDir" \
        -DCMAKE_INSTALL_LIBDIR=lib64 \
        -DCMAKE_PREFIX_PATH="$AbseilOutputDir" \
        -Dprotobuf_ABSL_PROVIDER=package \
        -Dprotobuf_BUILD_SHARED_LIBS=OFF \
        -Dprotobuf_BUILD_TESTS=OFF

    cmake --build . -j"${MakeJobs}"
    cmake --install .
    popd
    popd
}

build_grpc() {
    # 在 grpc 根目录下修复 BoringSSL 校验脚本的工作目录问题
    local bssl_cmake="$GrpcSrcDir/third_party/boringssl-with-bazel/CMakeLists.txt"
    grep -qF 'WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR} COMMENT "Verifying symbol prefixing"' "$bssl_cmake" || \
        sed -i 's/COMMENT "Verifying symbol prefixing"/WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR} &/' "$bssl_cmake"

    pushd "$GrpcSrcDir/cmake"
    mkdir -p build && pushd build
    cmake ../.. \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_CXX_STANDARD=17 \
        -DBUILD_SHARED_LIBS=OFF \
        -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
        -DBORINGSSL_PREFIX="${BORINGSSL_CUSTOM_PREFIX}" \
        -DgRPC_SSL_PROVIDER=module \
        -DgRPC_ABSL_PROVIDER=package \
        -DgRPC_PROTOBUF_PROVIDER=package \
        -DCMAKE_PREFIX_PATH="$AbseilOutputDir;$ProtobufOutputDir" \
        -DCMAKE_INSTALL_PREFIX="$GrpcOutputDir" \
        -DCMAKE_INSTALL_LIBDIR=lib64

    cmake --build . -j"${MakeJobs}"
    cmake --install .
    popd
    popd
}

entrypoint() {
    if [[ -z "$drift_package_source_dir" ]]; then
        echo "ERROR: drift_package_source_dir is not set." >&2
        exit 1
    fi
    if check_abseil_compiled && check_protobuf_compiled && check_grpc_compiled; then
        echo "INFO: abseil, protobuf and grpc are already compiled, skip build." >&2
        return 0
    fi
    download_grpc
    if ! check_abseil_compiled; then
        echo "INFO: abseil not compiled, proceeding to build abseil." >&2
        build_abseil
    else
        echo "INFO: abseil already compiled, skip build." >&2
    fi
    if ! check_protobuf_compiled; then
        echo "INFO: protobuf not compiled, proceeding to build protobuf." >&2
        build_protobuf
    else
        echo "INFO: protobuf already compiled, skip build." >&2
    fi
    if ! check_grpc_compiled; then
        echo "INFO: grpc not compiled, proceeding to build grpc." >&2
        build_grpc
    else
        echo "INFO: grpc already compiled, skip build." >&2
    fi
}

entrypoint

