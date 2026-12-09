#!/usr/bin/env python3
"""Manage active MCP plugins in `_agents/plugins.json`.

Allows initialization and stack-addition skills (`kickoff-new-project`,
`add-client-flutter`, `add-backend-firebase`, `add-backend-cloud-run`) to
selectively enable or disable bundled MCP servers while keeping dormant stack
plugins deactivated (`include_only: ["^$"]`) when none are needed.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import sys

DISABLED_SENTINEL = "^$"
MCP_PLUGINS_REL_PATH = "_agents/mcp_plugins"


def resolve_repo_root(start_path: Path) -> Path:
    """Locate the repository root containing `_agents/plugins.json`.

    Args:
        start_path: Directory or script path from which to search upward.

    Returns:
        Resolved path to the workspace root directory.

    Raises:
        FileNotFoundError: If `_agents/plugins.json` cannot be found in any
            ancestor directory or the current working directory.
    """
    candidates = [Path.cwd().resolve(), start_path.resolve()]
    for base in candidates:
        current = base if base.is_dir() else base.parent
        for directory in (current, *current.parents):
            if (directory / "_agents" / "plugins.json").is_file():
                return directory

    raise FileNotFoundError(
        "Could not locate `_agents/plugins.json` from current directory or script path."
    )


def discover_available_plugins(repo_root: Path) -> list[str]:
    """Return sorted directory names of bundled MCP plugins under `_agents/mcp_plugins`."""
    plugins_dir = repo_root / MCP_PLUGINS_REL_PATH
    if not plugins_dir.is_dir():
        return []

    return sorted(
        entry.name
        for entry in plugins_dir.iterdir()
        if entry.is_dir() and not entry.name.startswith(".")
    )


def load_plugins_config(plugins_json_path: Path) -> dict[str, object]:
    """Read and validate `_agents/plugins.json`."""
    if not plugins_json_path.is_file():
        return {
            "entries": [
                {
                    "path": MCP_PLUGINS_REL_PATH,
                    "include_only": [DISABLED_SENTINEL],
                }
            ]
        }

    raw_text = plugins_json_path.read_text(encoding="utf-8")
    data = json.loads(raw_text)
    if not isinstance(data, dict):
        raise ValueError(f"Expected JSON object in {plugins_json_path}.")
    return data


def extract_active_plugins(config: dict[str, object]) -> list[str]:
    """Extract currently enabled plugin names from the `_agents/mcp_plugins` entry."""
    entries = config.get("entries")
    if not isinstance(entries, list):
        return []

    for entry in entries:
        if not isinstance(entry, dict):
            continue
        if entry.get("path") != MCP_PLUGINS_REL_PATH:
            continue
        include_only = entry.get("include_only")
        if not isinstance(include_only, list):
            return []
        return sorted(
            str(item)
            for item in include_only
            if isinstance(item, str) and item and item != DISABLED_SENTINEL
        )

    return []


def update_active_plugins(
    config: dict[str, object],
    *,
    enable: list[str],
    disable: list[str],
) -> tuple[dict[str, object], list[str]]:
    """Apply enable/disable mutations and return updated config + active list."""
    active_set = set(extract_active_plugins(config))
    active_set.update(enable)
    active_set.difference_update(disable)

    sorted_active = sorted(active_set)
    include_only_value = sorted_active if sorted_active else [DISABLED_SENTINEL]

    entries = config.get("entries")
    if not isinstance(entries, list):
        entries = []
        config["entries"] = entries

    updated_existing = False
    for entry in entries:
        if isinstance(entry, dict) and entry.get("path") == MCP_PLUGINS_REL_PATH:
            entry["include_only"] = include_only_value
            updated_existing = True
            break

    if not updated_existing:
        entries.append(
            {
                "path": MCP_PLUGINS_REL_PATH,
                "include_only": include_only_value,
            }
        )

    return config, sorted_active


def validate_requested_names(
    requested: list[str],
    available: list[str],
) -> list[str]:
    """Return any requested plugin names that do not exist in `_agents/mcp_plugins`."""
    if not available:
        return []
    available_set = set(available)
    return sorted({name for name in requested if name not in available_set})


def build_parser() -> argparse.ArgumentParser:
    """Construct the CLI argument parser."""
    parser = argparse.ArgumentParser(
        description="Enable, disable, or list active MCP plugins in _agents/plugins.json."
    )
    parser.add_argument(
        "--enable",
        nargs="+",
        default=[],
        metavar="PLUGIN",
        help="One or more MCP plugin names to enable (e.g., dart-mcp firebase-mcp).",
    )
    parser.add_argument(
        "--disable",
        nargs="+",
        default=[],
        metavar="PLUGIN",
        help="One or more MCP plugin names to disable (or 'all' to disable every plugin).",
    )
    parser.add_argument(
        "--list",
        action="store_true",
        dest="list_plugins",
        help="List available and currently enabled MCP plugins without modifying files.",
    )
    parser.add_argument(
        "--plugins-file",
        type=Path,
        default=None,
        help="Optional explicit path to plugins.json (defaults to _agents/plugins.json).",
    )
    return parser


def print_status(available: list[str], active: list[str]) -> None:
    """Print human-readable status of bundled and enabled MCP plugins."""
    active_set = set(active)
    print("MCP Plugin Status (_agents/plugins.json):")
    if not available:
        if not active:
            print("  (no bundled plugins discovered; none enabled)")
            return
        for name in active:
            print(f"  [ENABLED]  {name}")
        return

    for name in available:
        marker = "[ENABLED] " if name in active_set else "[dormant] "
        print(f"  {marker} {name}")


def main(argv: list[str] | None = None) -> int:
    """CLI entrypoint returning POSIX exit code."""
    parser = build_parser()
    args = parser.parse_args(argv)

    if not args.enable and not args.disable and not args.list_plugins:
        parser.print_help()
        return 1

    try:
        if args.plugins_file is not None:
            plugins_json_path = args.plugins_file.resolve()
            repo_root = plugins_json_path.parent.parent
        else:
            repo_root = resolve_repo_root(Path(__file__))
            plugins_json_path = repo_root / "_agents" / "plugins.json"

        available = discover_available_plugins(repo_root)
        config = load_plugins_config(plugins_json_path)
    except (OSError, ValueError, json.JSONDecodeError) as exc:
        print(f"Error loading plugin configuration: {exc}", file=sys.stderr)
        return 1

    disable_targets: list[str] = list(args.disable)
    if "all" in disable_targets:
        disable_targets = list(set(available) | set(extract_active_plugins(config)))

    unknown = validate_requested_names(
        [*args.enable, *(name for name in args.disable if name != "all")],
        available,
    )
    if unknown:
        known_display = ", ".join(available) if available else "(none)"
        print(
            f"Error: Unknown MCP plugin(s): {', '.join(unknown)}. "
            f"Available plugins: {known_display}",
            file=sys.stderr,
        )
        return 1

    if args.enable or disable_targets:
        config, active = update_active_plugins(
            config,
            enable=args.enable,
            disable=disable_targets,
        )
        plugins_json_path.parent.mkdir(parents=True, exist_ok=True)
        plugins_json_path.write_text(
            json.dumps(config, indent=2) + "\n",
            encoding="utf-8",
        )
    else:
        active = extract_active_plugins(config)

    print_status(available, active)
    return 0


if __name__ == "__main__":
    sys.exit(main())
