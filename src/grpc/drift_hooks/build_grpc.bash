#!/usr/bin/env bash

# This script is used to build gRPC, Abseil, and Protobuf from source code.

set -euo pipefail

if [[ -z "${drift_package_source_dir:-}" ]]; then
    echo "ERROR: drift_package_source_dir is not set." >&2
    exit 1
fi
drift_package_source_dir="$(realpath "$drift_package_source_dir")"

GRPC_VERSION=${GRPC_VERSION:-v1.85.0}
BORINGSSL_CUSTOM_PREFIX=${BORINGSSL_CUSTOM_PREFIX:-}
CLEAN_BUILD=${CLEAN_BUILD:-0}
echo "CONFIG: GRPC_VERSION=${GRPC_VERSION}" >&2
echo "CONFIG: BORINGSSL_CUSTOM_PREFIX=${BORINGSSL_CUSTOM_PREFIX}" >&2
echo "CONFIG: CLEAN_BUILD=${CLEAN_BUILD}" >&2

MakeJobs=$(($(nproc) - 4))
if [ "$MakeJobs" -lt 1 ]; then
    MakeJobs=1
fi

GrpcSrcDir="$drift_package_source_dir/src/grpc"
GrpcOutputDir="$drift_package_source_dir/output/grpc-static"
AbseilOutputDir="$drift_package_source_dir/output/abseil-static"
ProtobufOutputDir="$drift_package_source_dir/output/protobuf-static"
Re2OutputDir="$drift_package_source_dir/output/re2-static"

check_git_repo() {
    local dir="$1"
    if [[ ! -d "$dir" ]]; then
        return 2
    fi
    if [[ ! -d "$dir/.git" ]]; then
        return 1
    fi
    if ! git -C "$dir" rev-parse --is-inside-work-tree &>/dev/null; then
        return 1
    fi
    if ! git -C "$dir" fsck --no-dangling --connectivity-only &>/dev/null; then
        return 1
    fi
    return 0
}

check_abseil_compiled() {
    if [[ ! -f "$AbseilOutputDir/lib/libabsl_base.a" ]]; then
        echo "INFO: abseil static library not found in $AbseilOutputDir/lib." >&2
        return 1
    fi
    if [[ ! -f "$AbseilOutputDir/lib/cmake/absl/abslConfig.cmake" ]]; then
        echo "INFO: abseil cmake config file not found in $AbseilOutputDir/lib/cmake/absl." >&2
        return 1
    fi
    if [[ ! -f "$AbseilOutputDir/lib/pkgconfig/absl_base.pc" ]]; then
        echo "INFO: abseil pkg-config file not found in $AbseilOutputDir/lib/pkgconfig." >&2
        return 1
    fi
    export PKG_CONFIG_PATH="$AbseilOutputDir/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
    if ! pkg-config --exists absl_base; then
        pkg-config --libs absl_base
        echo "INFO: pkg-config cannot load absl_base in $AbseilOutputDir/lib/pkgconfig." >&2
        return 1
    fi
    return 0
}

check_re2_compiled() {
    if [[ ! -f "$Re2OutputDir/lib/libre2.a" ]]; then
        echo "INFO: re2 static library not found in $Re2OutputDir/lib." >&2
        return 1
    fi
    if [[ ! -f "$Re2OutputDir/lib/cmake/re2/re2Config.cmake" ]]; then
        echo "INFO: re2 cmake config file not found in $Re2OutputDir/lib/cmake/re2." >&2
        return 1
    fi
    if [[ ! -f "$Re2OutputDir/lib/pkgconfig/re2.pc" ]]; then
        echo "INFO: re2 pkg-config file not found in $Re2OutputDir/lib/pkgconfig." >&2
        return 1
    fi
    export PKG_CONFIG_PATH="$Re2OutputDir/lib/pkgconfig:$AbseilOutputDir/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
    if ! pkg-config --exists re2; then
        echo "INFO: pkg-config cannot find re2 in $Re2OutputDir/lib/pkgconfig." >&2
        return 1
    fi
    return 0
}

check_protobuf_compiled() {
    if [[ ! -f "$ProtobufOutputDir/lib/libprotobuf.a" ]]; then
        echo "INFO: protobuf static library not found in $ProtobufOutputDir/lib." >&2
        return 1
    fi
    if [[ ! -f "$ProtobufOutputDir/lib/cmake/protobuf/protobuf-config.cmake" ]]; then
        echo "INFO: protobuf cmake config file not found in $ProtobufOutputDir/lib/cmake/protobuf." >&2
        return 1
    fi
    if [[ ! -f "$ProtobufOutputDir/lib/pkgconfig/protobuf.pc" ]]; then
        echo "INFO: protobuf pkg-config file not found in $ProtobufOutputDir/lib/pkgconfig." >&2
        return 1
    fi
    export PKG_CONFIG_PATH="$ProtobufOutputDir/lib/pkgconfig:$AbseilOutputDir/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
    if ! pkg-config --exists protobuf; then
        pkg-config --libs protobuf
        echo "INFO: pkg-config cannot load protobuf in $ProtobufOutputDir/lib/pkgconfig." >&2
        return 1
    fi
    return 0
}

check_grpc_compiled() {
    local ssl_symbol="${BORINGSSL_CUSTOM_PREFIX:+${BORINGSSL_CUSTOM_PREFIX}_}SSL_new"
    echo "INFO: checking grpc static library for symbol $ssl_symbol ..." >&2
    echo "INFO: checking grpc static library in $GrpcOutputDir/lib/ ..." >&2

    # don't use 'grep -q' after pipe here, because it will produce pipefail error.
    if [[ ! -f "$GrpcOutputDir/lib/libssl.a" ]]; then
        echo "INFO: grpc ssl static library not found in $GrpcOutputDir/lib." >&2
        return 1
    elif ! nm -g "$GrpcOutputDir/lib/libssl.a" | grep "T $ssl_symbol" >/dev/null; then
        echo "INFO: grpc ssl static library is not the expected BoringSSL version." >&2
        return 1
    fi

    if [[ ! -f "$GrpcOutputDir/lib/libgrpc.a" ]]; then
        echo "INFO: grpc static library not found in $GrpcOutputDir/lib." >&2
        return 1
    elif ! nm -g "$GrpcOutputDir/lib/libgrpc.a" | grep "U $ssl_symbol" >/dev/null; then
        echo "INFO: grpc static library is not requiring the expected BoringSSL version." >&2
        return 1
    else
        echo "GOOD: grpc static library is requiring the expected BoringSSL version." >&2
    fi

    echo "INFO: checking grpc++ pkg-config file in $GrpcOutputDir/lib/pkgconfig ..." >&2
    if [[ ! -f "$GrpcOutputDir/lib/pkgconfig/grpc++.pc" ]]; then
        echo "INFO: grpc++ pkg-config file not found in $GrpcOutputDir/lib/pkgconfig." >&2
        return 1
    fi
    export PKG_CONFIG_PATH="$GrpcOutputDir/lib/pkgconfig:$ProtobufOutputDir/lib/pkgconfig:$Re2OutputDir/lib/pkgconfig:$AbseilOutputDir/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
    if ! pkg-config --exists grpc++; then
        pkg-config --libs grpc++
        echo "INFO: pkg-config cannot load grpc++ in $GrpcOutputDir/lib/pkgconfig." >&2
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
    [[ $CLEAN_BUILD -eq 1 ]] && rm -rf build
    mkdir -p build && pushd build
    cmake .. \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_CXX_STANDARD=17 \
        -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
        -DCMAKE_INSTALL_PREFIX="$AbseilOutputDir" \
        -DCMAKE_INSTALL_LIBDIR=lib \
        -DBUILD_SHARED_LIBS=OFF \
        -DABSL_PROPAGATE_CXX_STD=ON

    cmake --build . -j"${MakeJobs}"

    rm -rf "$AbseilOutputDir" || {
        echo "ERROR: remove existing abseil output directory failed." >&2
        exit 1
    }
    cmake --install .
    popd
    popd
}

build_re2() {
    pushd "$GrpcSrcDir/third_party/re2"
    if [[ "${CLEAN_BUILD:-0}" == "1" ]]; then
        rm -rf build
    fi
    mkdir -p build && pushd build
    cmake .. \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_CXX_STANDARD=17 \
        -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
        -DCMAKE_INSTALL_PREFIX="$Re2OutputDir" \
        -DCMAKE_INSTALL_LIBDIR=lib \
        -DCMAKE_PREFIX_PATH="$AbseilOutputDir" \
        -DBUILD_SHARED_LIBS=OFF \
        -DRE2_BUILD_TESTING=OFF

    cmake --build . -j"${MakeJobs}"

    rm -rf "$Re2OutputDir" || {
        echo "ERROR: remove existing re2 output directory failed." >&2
        exit 1
    }
    cmake --install .

    popd

    # 仅安装 re2.pc（不触发二次编译，不改动源码目录里的 Makefile）
    make common-install \
        prefix="$Re2OutputDir" \
        includedir="$Re2OutputDir/include" \
        libdir="$Re2OutputDir/lib"

    popd
}

build_protobuf() {
    pushd "$GrpcSrcDir/third_party/protobuf"
    [[ $CLEAN_BUILD -eq 1 ]] && rm -rf build
    mkdir -p build && pushd build
    cmake .. \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_CXX_STANDARD=17 \
        -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
        -DCMAKE_INSTALL_PREFIX="$ProtobufOutputDir" \
        -DCMAKE_INSTALL_LIBDIR=lib \
        -DCMAKE_PREFIX_PATH="$AbseilOutputDir" \
        -DBUILD_SHARED_LIBS=OFF \
        -Dprotobuf_LOCAL_DEPENDENCIES_ONLY=ON \
        -Dprotobuf_BUILD_SHARED_LIBS=OFF \
        -Dprotobuf_BUILD_TESTS=OFF

    cmake --build . -j"${MakeJobs}"

    rm -rf "$ProtobufOutputDir" || {
        echo "ERROR: remove existing protobuf output directory failed." >&2
        exit 1
    }
    cmake --install .
    popd
    popd
}

build_grpc() {
    # 在 grpc 根目录下修复 BoringSSL 校验脚本的工作目录问题
    local bssl_cmake="$GrpcSrcDir/third_party/boringssl-with-bazel/CMakeLists.txt"
    grep -qF 'WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR} COMMENT "Verifying symbol prefixing"' "$bssl_cmake" || \
        sed -i 's/COMMENT "Verifying symbol prefixing"/WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR} &/' "$bssl_cmake"

    local extra_cmake_args=()
    if [[ -n "${BORINGSSL_CUSTOM_PREFIX}" ]]; then
        extra_cmake_args+=(
            "-DBORINGSSL_PREFIX=${BORINGSSL_CUSTOM_PREFIX}"
            "-DCMAKE_C_FLAGS=-DBORINGSSL_PREFIX=${BORINGSSL_CUSTOM_PREFIX}"
            "-DCMAKE_CXX_FLAGS=-DBORINGSSL_PREFIX=${BORINGSSL_CUSTOM_PREFIX}"
        )
    fi

    pushd "$GrpcSrcDir/cmake"
    [[ $CLEAN_BUILD -eq 1 ]] && rm -rf build
    mkdir -p build && pushd build

    cmake ../.. \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_CXX_STANDARD=17 \
        -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
        -DCMAKE_PREFIX_PATH="$AbseilOutputDir;$ProtobufOutputDir:$Re2OutputDir" \
        -DCMAKE_INSTALL_PREFIX="$GrpcOutputDir" \
        -DCMAKE_INSTALL_LIBDIR=lib \
        -DBUILD_SHARED_LIBS=OFF \
        -DgRPC_RE2_PROVIDER=package \
        -DgRPC_SSL_PROVIDER=module \
        -DgRPC_ZLIB_PROVIDER=package \
        -DgRPC_CARES_PROVIDER=package \
        -DgRPC_ABSL_PROVIDER=package \
        -DgRPC_PROTOBUF_PROVIDER=package \
        -DgRPC_INSTALL_LIBDIR=lib \
        -DgRPC_INSTALL_CMAKEDIR=lib/cmake/grpc \
        -Dabsl_DIR="$AbseilOutputDir/lib/cmake/absl" \
        -Dre2_DIR="$Re2OutputDir/lib/cmake/re2" \
        -DProtobuf_DIR="$ProtobufOutputDir/lib/cmake/protobuf" \
        -Dutf8_range_DIR="$ProtobufOutputDir/lib/cmake/utf8_range" \
        "${extra_cmake_args[@]+"${extra_cmake_args[@]}"}"

    cmake --build . -j"${MakeJobs}"

    rm -rf "$GrpcOutputDir" || {
        echo "ERROR: remove existing grpc output directory failed." >&2
        exit 1
    }
    cmake --install .

    # 仅在自定义前缀的 module 模式下，把 grpc.pc 中硬编码的 openssl 替换为 BoringSSL 静态库绝对路径
    if [[ -n "${BORINGSSL_CUSTOM_PREFIX}" ]]; then
        echo "INFO: modifying grpc.pc and grpc++.pc to use BoringSSL static libraries ..." >&2
        for pc_file in "$GrpcOutputDir/lib/pkgconfig/grpc.pc" "$GrpcOutputDir/lib/pkgconfig/grpc++.pc"; do
            if [[ -f "$pc_file" ]] && grep -qE '^Requires\.private:.*\bopenssl\b' "$pc_file"; then
                sed -i '/^Requires\.private:/s/[[:space:]]*\bopenssl\b//g' "$pc_file"
                if grep -q '^Libs\.private:' "$pc_file"; then
                    sed -i 's|^Libs\.private:.*|& ${libdir}/libssl.a ${libdir}/libcrypto.a|' "$pc_file"
                else
                    echo 'Libs.private: ${libdir}/libssl.a ${libdir}/libcrypto.a' >> "$pc_file"
                fi
            fi
        done
    else
        echo "INFO: no BORINGSSL_CUSTOM_PREFIX set, skip modifying grpc.pc and grpc++.pc." >&2
    fi

    popd
    popd
}

entrypoint() {
    echo "INFO: checking if abseil, protobuf and grpc has been compiled and can be used..." >&2

    if [[ $CLEAN_BUILD -eq 1 ]]; then
        echo "INFO: CLEAN_BUILD is set to 1, forcing rebuild of abseil, protobuf and grpc." >&2
        local abseil_status=1
        local re2_status=1
        local protobuf_status=1
        local grpc_status=1
        rm -rf "$AbseilOutputDir" "$ProtobufOutputDir" "$GrpcOutputDir"
    else
        set +e
        check_abseil_compiled; local abseil_status=$?
        check_re2_compiled; local re2_status=$?
        check_protobuf_compiled; local protobuf_status=$?
        check_grpc_compiled; local grpc_status=$?
        set -e
    fi

    if [[ $abseil_status -eq 0 ]] && [[ $protobuf_status -eq 0 ]] && [[ $grpc_status -eq 0 ]]; then
        echo "INFO: abseil, protobuf and grpc are already compiled, skip build." >&2
        return 0
    fi

    download_grpc
    if [[ $abseil_status -ne 0 ]]; then
        echo "INFO: abseil not compiled, proceeding to build abseil." >&2
        build_abseil
    else
        echo "INFO: abseil already compiled, skip build." >&2
    fi
    if [[ $re2_status -ne 0 ]]; then
        echo "INFO: re2 not compiled, proceeding to build re2." >&2
        build_re2
    else
        echo "INFO: re2 already compiled, skip build." >&2
    fi
    if [[ $protobuf_status -ne 0 ]]; then
        echo "INFO: protobuf not compiled, proceeding to build protobuf." >&2
        build_protobuf
    else
        echo "INFO: protobuf already compiled, skip build." >&2
    fi
    if [[ $grpc_status -ne 0 ]]; then
        echo "INFO: grpc not compiled, proceeding to build grpc." >&2
        build_grpc
    else
        echo "INFO: grpc already compiled, skip build." >&2
    fi

    echo "INFO: checking if abseil, protobuf and grpc has been correctly compiled..." >&2
    if check_abseil_compiled && check_protobuf_compiled && check_grpc_compiled; then
        echo "GOOD: abseil, protobuf and grpc compiled successfully." >&2
    else
        echo "ERROR: abseil, protobuf or grpc compilation failed." >&2
        exit 1
    fi
}

entrypoint
