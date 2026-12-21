#!/bin/bash

# download vcpkg into package source directory vcpkg/src
# bootstrap vcpkg in vcpkg/src

set -euo pipefail
VcpkgSrcDir="$drift_package_source_dir/src/vcpkg"
VcpkgBin="$drift_package_source_dir/output/vcpkg"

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

check_vcpkg_bootstrap() {
    if [[ ! -x "$VcpkgBin" ]]; then
        return 1
    fi
    return 0
}

download_vcpkg() {
    if check_git_repo "$VcpkgSrcDir"; then
        echo "INFO: vcpkg source directory already exists and is a valid git repository, skip download." >&2
        return 0
    fi
    if [[ -d "$VcpkgSrcDir" ]]; then
        echo "INFO: vcpkg source directory exists but is not a valid git repository, remove it first." >&2
        rm -rf "$VcpkgSrcDir" || exit 1
    fi
    echo "INFO: downloading vcpkg source code into $VcpkgSrcDir ..." >&2
    mkdir -p "$VcpkgSrcDir" || {
        echo "ERROR: create vcpkg source directory failed." >&2
        exit 1
    }
    git clone https://github.com/microsoft/vcpkg.git "$VcpkgSrcDir" || {
        echo "ERROR: download vcpkg source code failed." >&2
        exit 1
    }
}

bootstrap_vcpkg() {
    if [[ ! -x "$VcpkgBin" ]]; then
        echo "INFO: bootstrapping vcpkg in $VcpkgSrcDir ..." >&2
        pushd "$VcpkgSrcDir" >/dev/null || exit 1
        # let it overwrite the existing vcpkg binary if it exists, since we want to ensure it's bootstrapped correctly
        ./bootstrap-vcpkg.sh || {
            echo "ERROR: bootstrap vcpkg failed." >&2
            exit 1
        }
        mkdir -p "$(dirname "$VcpkgBin")" || {
            echo "ERROR: create directory for bootstrapped vcpkg failed." >&2
            exit 1
        }
        cp "$VcpkgSrcDir/vcpkg" "$VcpkgBin" || {
            echo "ERROR: copy bootstrapped vcpkg to $drift_package_source_dir failed." >&2
            exit 1
        }
        popd >/dev/null || exit 1
    else
        echo "INFO: vcpkg already bootstrapped, skip bootstrap." >&2
    fi
}

entrypoint() {
    if [[ -z "$drift_package_source_dir" ]]; then
        echo "ERROR: drift_package_source_dir is not set." >&2
        exit 1
    fi
    if check_vcpkg_bootstrap; then
        echo "INFO: vcpkg already bootstrapped, skip download and bootstrap." >&2
        exit 0
    fi
    download_vcpkg
    bootstrap_vcpkg
    if ! check_vcpkg_bootstrap; then
        echo "ERROR: vcpkg bootstrap failed, vcpkg binary not found at $VcpkgBin." >&2
        exit 1
    fi
}

entrypoint
