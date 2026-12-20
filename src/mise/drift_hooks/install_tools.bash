#!/usr/bin/env bash
set -euo pipefail

# 1. Install Mise if not already present (zero root required)
if ! command -v mise >/dev/null 2>&1; then
    curl https://mise.run | sh
fi

# 2. Download and activate all declared CLI binary
~/.local/bin/mise install --yes

# 3. Clean up any unused binary
mise prune --yes
mise reshim

