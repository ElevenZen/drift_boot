"""drift_workspace.py - Dynamic Python Workspace Configuration Hook.

For programmatic workspace configuration and fleet management across heterogeneous
machines, Drift supports dynamic Python workspace configuration hooks.

Best Practice:
    drift_workspace.py is the recommended, canonical place to download workspace-wide
    configuration files or secret vaults from remote servers (such as 1Password CLI,
    HashiCorp Vault, Bitwarden, AWS Secrets Manager, or remote HTTP endpoints) and inject
    them dynamically into the workspace environment ([env.default] or [env.secrets]) before package compilation.
"""

from __future__ import annotations

from typing import TYPE_CHECKING, Any, Dict
import urllib.parse

if TYPE_CHECKING:
    from drift.hooks import WorkspaceHookContext


def configure_workspace(context: WorkspaceHookContext) -> Dict[str, Any]:
    """Dynamically transforms workspace settings before variable stitching and package loading.

    Execution Pipeline Order:
        1. Multi-File Discovery & Merging (drift_workspace.toml + drift_workspace.local.toml).
        2. Dynamic Python Hook (this function): Runs BEFORE variable stitching and package loading.
        3. 6-Tier Precedence & DAG Resolution: Evaluates workspace [env.default] & [env.secrets].
        4. Cross-Section Interpolation: Replaces ${VAR} across workspace configuration fields.
        5. Schema Validation: Constructs validated WorkspaceConfig instance.

    Context Attributes (WorkspaceHookContext):
        - context.config: Mutable raw configuration dictionary parsed from TOML.
        - context.drift_root: Path to the workspace root directory (Path).
        - context.discovered_packages: List of package folder names found under src/ (List[str]).
        - context.facts: Auto-detected system facts (drift_os, drift_arch, drift_distro, etc.).
        - context.env: Current active environment variables snapshot (Dict[str, str]).
        - Helper properties: context.os, context.arch, context.distro, context.hostname, context.user.

    Returns:
        The modified configuration dictionary (must be a valid dictionary).
    """
    cfg = context.config
    env_all = cfg.setdefault("env", {})
    env = env_all.setdefault("default", {})

    # 1. Read input proxy variables (from [env.default] table or fallback defaults)
    host = str(env.get("MixedProxyHost", "127.0.0.1")).strip()
    port = str(env.get("MixedProxyPort", "7888")).strip()
    user = str(env.get("MixedProxyUser", "")).strip()
    password = str(env.get("MixedProxyPass", "")).strip()

    # 2. Only generate proxy URLs if both Host and Port are non-empty
    if host and port and port != "0":
        # Build authentication fragment (empty if user/pass are omitted)
        auth = ""
        if user and password:
            user_enc = urllib.parse.quote(user, safe="")
            pass_enc = urllib.parse.quote(password, safe="")
            auth = f"{user_enc}:{pass_enc}@"
        elif user:
            user_enc = urllib.parse.quote(user, safe="")
            auth = f"{user_enc}@"

        # Construct standard proxy URLs
        http_proxy_url = f"http://{auth}{host}:{port}"
        socks_proxy_url = f"socks5h://{auth}{host}:{port}"

        # 3. Inject standard POSIX/Windows proxy variables into [env.default]
        proxy_vars = {
                "http_proxy": http_proxy_url,
                "HTTP_PROXY": http_proxy_url,
                "https_proxy": http_proxy_url,
                "HTTPS_PROXY": http_proxy_url,
                "all_proxy": socks_proxy_url,
                "ALL_PROXY": socks_proxy_url,
                "no_proxy": "localhost,127.0.0.1,::1,.local",
                "NO_PROXY": "localhost,127.0.0.1,::1,.local",
                }

        for var_name, var_value in proxy_vars.items():
            env[var_name] = var_value

    return cfg
