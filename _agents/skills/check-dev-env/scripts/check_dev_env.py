#!/usr/bin/env python3
"""Cross-platform environment doctor for selective stack verification.

Checks CLI presence, version output, and optional authentication state only for
the technology stacks explicitly requested on the command line.
"""

from __future__ import annotations

import argparse
from dataclasses import asdict, dataclass
import json
import platform
import shutil
import subprocess
import sys


@dataclass(frozen=True)
class ToolSpec:
    """Specification for a single developer CLI binary check."""

    key: str
    binary: str
    version_args: tuple[str, ...]
    display_name: str
    install_hint_mac: str
    install_hint_other: str


@dataclass(frozen=True)
class CheckResult:
    """Outcome of checking a single CLI binary or authentication session."""

    name: str
    category: str
    required: bool
    passed: bool
    detail: str
    hint: str = ""


TOOL_REGISTRY: dict[str, ToolSpec] = {
    "flutter": ToolSpec(
        key="flutter",
        binary="flutter",
        version_args=("--version",),
        display_name="Flutter SDK",
        install_hint_mac="brew install --cask flutter  (or see https://docs.flutter.dev/get-started/install)",
        install_hint_other="Install Flutter SDK from https://docs.flutter.dev/get-started/install and add `flutter/bin` to PATH.",
    ),
    "dart": ToolSpec(
        key="dart",
        binary="dart",
        version_args=("--version",),
        display_name="Dart SDK",
        install_hint_mac="Included with Flutter (`brew install --cask flutter`) or `brew tap dart-lang/dart && brew install dart`.",
        install_hint_other="Install Flutter or Dart SDK from https://dart.dev/get-dart.",
    ),
    "node": ToolSpec(
        key="node",
        binary="node",
        version_args=("--version",),
        display_name="Node.js (LTS 20+)",
        install_hint_mac="brew install node  (or install via nvm / fnm)",
        install_hint_other="Install Node.js LTS (20+) from https://nodejs.org/",
    ),
    "npm": ToolSpec(
        key="npm",
        binary="npm",
        version_args=("--version",),
        display_name="npm",
        install_hint_mac="Bundled with Node.js (`brew install node`).",
        install_hint_other="Bundled with Node.js LTS from https://nodejs.org/",
    ),
    "firebase": ToolSpec(
        key="firebase",
        binary="firebase",
        version_args=("--version",),
        display_name="Firebase CLI",
        install_hint_mac="npm install -g firebase-tools",
        install_hint_other="npm install -g firebase-tools",
    ),
    "java": ToolSpec(
        key="java",
        binary="java",
        version_args=("-version",),
        display_name="Java Runtime (JDK 11+, 21+ recommended for Firebase Emulators)",
        install_hint_mac="brew install openjdk@21 && sudo ln -sfn $(brew --prefix openjdk@21)/libexec/openjdk.jdk /Library/Java/JavaVirtualMachines/openjdk-21.jdk",
        install_hint_other="Install OpenJDK 21+ from https://adoptium.net/ (required by Firestore/Storage Local Emulators).",
    ),
    "gcloud": ToolSpec(
        key="gcloud",
        binary="gcloud",
        version_args=("--version",),
        display_name="Google Cloud SDK (gcloud)",
        install_hint_mac="brew install --cask google-cloud-sdk",
        install_hint_other="Install Google Cloud CLI from https://cloud.google.com/sdk/docs/install",
    ),
    "python3": ToolSpec(
        key="python3",
        binary="python3",
        version_args=("--version",),
        display_name="Python 3 (3.11+)",
        install_hint_mac="brew install python@3.12",
        install_hint_other="Install Python 3.11+ from https://www.python.org/downloads/",
    ),
    "uv": ToolSpec(
        key="uv",
        binary="uv",
        version_args=("--version",),
        display_name="uv (Python package & env manager)",
        install_hint_mac="brew install uv  (or `curl -LsSf https://astral.sh/uv/install.sh | sh`)",
        install_hint_other="Install uv from https://docs.astral.sh/uv/getting-started/installation/",
    ),
    "go": ToolSpec(
        key="go",
        binary="go",
        version_args=("version",),
        display_name="Go Toolchain (1.22+)",
        install_hint_mac="brew install go",
        install_hint_other="Install Go 1.22+ from https://go.dev/dl/",
    ),
    "agents-cli": ToolSpec(
        key="agents-cli",
        binary="agents-cli",
        version_args=("--version",),
        display_name="Google ADK CLI (agents-cli)",
        install_hint_mac="See https://google.github.io/agents-cli/guide/getting-started/ (or `uv tool install agent-starter-pack`)",
        install_hint_other="See https://google.github.io/agents-cli/guide/getting-started/ (or `uv tool install agent-starter-pack`)",
    ),
    "gh": ToolSpec(
        key="gh",
        binary="gh",
        version_args=("--version",),
        display_name="GitHub CLI (gh)",
        install_hint_mac="brew install gh",
        install_hint_other="Install GitHub CLI from https://cli.github.com/",
    ),
}

STACK_TO_TOOLS: dict[str, tuple[str, ...]] = {
    "flutter": ("flutter", "dart"),
    "react": ("node", "npm"),
    "firebase": ("node", "firebase", "java"),
    "cloud_run": ("gcloud",),
    "python": ("python3", "uv"),
    "go": ("go",),
    "adk": ("python3", "uv", "agents-cli"),
    "github": ("gh",),
}


def platform_install_hint(spec: ToolSpec) -> str:
    """Select the OS-appropriate installation hint for a tool."""
    if platform.system() == "Darwin":
        return spec.install_hint_mac
    return spec.install_hint_other


def resolve_binary(binary_name: str) -> str | None:
    """Locate an executable on PATH, falling back to `python` on Windows for `python3`."""
    resolved = shutil.which(binary_name)
    if resolved is not None:
        return resolved
    if binary_name == "python3" and platform.system() == "Windows":
        return shutil.which("python")
    return None


def run_probe(command: list[str], timeout_seconds: float = 8.0) -> tuple[int, str]:
    """Execute a short diagnostic subprocess safely and return `(returncode, first_line)`."""
    try:
        completed = subprocess.run(
            command,
            capture_output=True,
            text=True,
            timeout=timeout_seconds,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        return 1, str(exc)

    combined = (completed.stdout or "").strip() or (completed.stderr or "").strip()
    first_line = combined.splitlines()[0].strip() if combined else "(no output)"
    return completed.returncode, first_line


def check_tool(spec: ToolSpec) -> CheckResult:
    """Verify binary presence and capture its version string."""
    executable = resolve_binary(spec.binary)
    if executable is None:
        return CheckResult(
            name=spec.display_name,
            category="cli",
            required=True,
            passed=False,
            detail=f"`{spec.binary}` not found in PATH",
            hint=platform_install_hint(spec),
        )

    code, first_line = run_probe([executable, *spec.version_args])
    if code != 0:
        return CheckResult(
            name=spec.display_name,
            category="cli",
            required=True,
            passed=False,
            detail=f"`{spec.binary}` exited with status {code}: {first_line}",
            hint=platform_install_hint(spec),
        )

    return CheckResult(
        name=spec.display_name,
        category="cli",
        required=True,
        passed=True,
        detail=first_line,
    )


def check_gcloud_auth(*, strict: bool) -> CheckResult:
    """Check whether an active `gcloud` account is authenticated."""
    executable = resolve_binary("gcloud")
    if executable is None:
        return CheckResult(
            name="Google Cloud Auth",
            category="auth",
            required=strict,
            passed=False,
            detail="Skipped (`gcloud` missing)",
            hint="Install `gcloud`, then run `gcloud auth login && gcloud auth application-default login`.",
        )

    code, account = run_probe(
        [executable, "auth", "list", "--filter=status:ACTIVE", "--format=value(account)"]
    )
    if code == 0 and account and account != "(no output)":
        return CheckResult(
            name="Google Cloud Auth",
            category="auth",
            required=strict,
            passed=True,
            detail=f"Active account: {account}",
        )

    return CheckResult(
        name="Google Cloud Auth",
        category="auth",
        required=strict,
        passed=False,
        detail="No active gcloud account detected",
        hint="Run `gcloud auth login && gcloud auth application-default login` before live cloud operations.",
    )


def check_firebase_auth(*, strict: bool) -> CheckResult:
    """Check whether Firebase CLI has a logged-in user session."""
    executable = resolve_binary("firebase")
    if executable is None:
        return CheckResult(
            name="Firebase CLI Auth",
            category="auth",
            required=strict,
            passed=False,
            detail="Skipped (`firebase` missing)",
            hint="Install `firebase-tools`, then run `firebase login` when connecting a live project.",
        )

    code, output = run_probe([executable, "login:list"])
    is_logged_in = code == 0 and "No authorized accounts" not in output
    if is_logged_in:
        return CheckResult(
            name="Firebase CLI Auth",
            category="auth",
            required=strict,
            passed=True,
            detail=output,
        )

    return CheckResult(
        name="Firebase CLI Auth",
        category="auth",
        required=strict,
        passed=False,
        detail="Not logged into Firebase CLI (fine for Local Emulator Suite)",
        hint="Run `firebase login` (or `firebase login --no-localhost`) when ready to link a cloud project.",
    )


def check_github_auth(*, strict: bool) -> CheckResult:
    """Check whether GitHub CLI (`gh`) has an active session."""
    executable = resolve_binary("gh")
    if executable is None:
        return CheckResult(
            name="GitHub CLI Auth",
            category="auth",
            required=strict,
            passed=False,
            detail="Skipped (`gh` missing)",
            hint="Install `gh`, then run `gh auth login`.",
        )

    code, output = run_probe([executable, "auth", "status"])
    if code == 0:
        return CheckResult(
            name="GitHub CLI Auth",
            category="auth",
            required=strict,
            passed=True,
            detail=output,
        )

    return CheckResult(
        name="GitHub CLI Auth",
        category="auth",
        required=strict,
        passed=False,
        detail="Not authenticated with `gh`",
        hint="Run `gh auth login` before creating PRs or configuring GitHub Actions secrets/variables.",
    )


def collect_requested_tool_keys(selected_stacks: list[str]) -> list[str]:
    """Deduplicate tool keys across requested stacks while preserving order."""
    ordered: list[str] = []
    seen: set[str] = set()
    for stack in selected_stacks:
        for tool_key in STACK_TO_TOOLS.get(stack, ()):
            if tool_key not in seen:
                seen.add(tool_key)
                ordered.append(tool_key)
    return ordered


def build_parser() -> argparse.ArgumentParser:
    """Create the CLI argument parser for stack selection."""
    parser = argparse.ArgumentParser(
        description="Verify local developer CLIs and optional cloud auth for selected stacks."
    )
    parser.add_argument("--flutter", action="store_true", help="Check Flutter and Dart SDKs.")
    parser.add_argument("--react", action="store_true", help="Check Node.js and npm.")
    parser.add_argument(
        "--firebase",
        action="store_true",
        help="Check Firebase CLI, Node.js, and Java (for Local Emulator Suite).",
    )
    parser.add_argument("--cloud-run", action="store_true", help="Check Google Cloud CLI (`gcloud`).")
    parser.add_argument("--python", action="store_true", help="Check Python 3 and `uv`.")
    parser.add_argument("--go", action="store_true", help="Check Go toolchain.")
    parser.add_argument(
        "--adk",
        action="store_true",
        help="Check Python 3, `uv`, and `agents-cli` for Google ADK agents.",
    )
    parser.add_argument("--github", action="store_true", help="Check GitHub CLI (`gh`).")
    parser.add_argument(
        "--check-auth",
        action="store_true",
        help="Require active cloud/GitHub authentication for selected stacks.",
    )
    parser.add_argument(
        "--json",
        action="store_true",
        dest="output_json",
        help="Emit machine-readable JSON output.",
    )
    return parser


def format_human_report(results: list[CheckResult]) -> str:
    """Format diagnostic checks into a concise terminal report."""
    lines = ["Environment Diagnostic Report:"]
    for item in results:
        if item.passed:
            badge = "[OK]  "
        elif item.required:
            badge = "[MISS]"
        else:
            badge = "[WARN]"

        lines.append(f"  {badge} {item.name}: {item.detail}")
        if not item.passed and item.hint:
            lines.append(f"         -> Fix: {item.hint}")

    blocking_failures = [r for r in results if not r.passed and r.required]
    warnings = [r for r in results if not r.passed and not r.required]

    if blocking_failures:
        lines.append(
            f"\nResult: FAIL ({len(blocking_failures)} required check(s) missing)."
        )
    elif warnings:
        lines.append(
            f"\nResult: PASS WITH WARNINGS ({len(warnings)} optional auth check(s) inactive; local/emulator dev ready)."
        )
    else:
        lines.append("\nResult: PASS (all requested checks green).")

    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    """Run requested stack diagnostics and return exit status (0 pass, 1 fail)."""
    parser = build_parser()
    args = parser.parse_args(argv)

    selected_stacks = [
        name
        for name in ("flutter", "react", "firebase", "cloud_run", "python", "go", "adk", "github")
        if getattr(args, name)
    ]

    if not selected_stacks:
        parser.print_help()
        print(
            "\nError: Specify at least one stack flag (e.g., --flutter, --react, --firebase).",
            file=sys.stderr,
        )
        return 1

    tool_keys = collect_requested_tool_keys(selected_stacks)
    results: list[CheckResult] = [check_tool(TOOL_REGISTRY[key]) for key in tool_keys]

    if "firebase" in selected_stacks:
        results.append(check_firebase_auth(strict=args.check_auth))
    if "cloud_run" in selected_stacks or ("adk" in selected_stacks and args.check_auth):
        results.append(check_gcloud_auth(strict=args.check_auth))
    if "github" in selected_stacks:
        results.append(check_github_auth(strict=args.check_auth))

    has_blocking_failure = any(not item.passed and item.required for item in results)

    if args.output_json:
        payload = {
            "selected_stacks": selected_stacks,
            "passed": not has_blocking_failure,
            "checks": [asdict(item) for item in results],
        }
        print(json.dumps(payload, indent=2))
    else:
        print(format_human_report(results))

    return 1 if has_blocking_failure else 0


if __name__ == "__main__":
    sys.exit(main())
