#!/bin/bash 

declare TargetHomeDir="$drift_package_target_dir"

install_home_manager() {
    if [[ ! -d "$TargetHomeDir" ]] ; then
        echo "INFO: home-manager not found, proceeding to install home-manager." >&2
        nix run home-manager/master -- init
        if [[ $? -ne 0 ]]; then
            echo "ERROR: install home-manager failed." >&2
            exit 1
        fi
        echo "GOOD: home-manager installed successfully." >&2
    else
        echo "INFO: home-manager is already installed, skip home-manager installation." >&2
    fi
}

install_home_manager
nix run home-manager/master -- switch --flake "$TargetHomeDir"

