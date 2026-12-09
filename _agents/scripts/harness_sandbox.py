#!/usr/bin/env python3
"""Local `scratch/` sandbox manager and polyglot stack smoke-test runner for `harness`.

Provides an isolated, gitignored dogfooding environment inside `scratch/<name>/` so
changes to `_agents/` rules, skills, linter templates, and hooks can be tested end-to-end
against real toolchains (`flutter`, `dart`, `npm`, `firebase`, `uv`, `go`) without
polluting the zero-code `harness` root.

Note: `kickoff-new-project` removes this script alongside `TEMPLATE_PLAN.md` when a
cloned repository is initialized into a real application project.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
from typing import Callable

SCRIPT_PATH = Path(__file__).resolve()
REPO_ROOT = SCRIPT_PATH.parents[2]
SCRATCH_ROOT = REPO_ROOT / "scratch"

_SANDBOX_NAME_PATTERN: re.Pattern[str] = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$")
_COPY_EXCLUDED_NAMES: frozenset[str] = frozenset(
    {
        ".git",
        ".swarm",
        ".DS_Store",
        "__pycache__",
        ".pytest_cache",
        ".ruff_cache",
        "scratch",
    }
)
_COPY_EXCLUDED_SUFFIXES: frozenset[str] = frozenset({".pyc", ".pyo"})


class SandboxError(RuntimeError):
    """Raised when sandbox validation, scaffolding, or subprocess execution fails."""


@dataclass(frozen=True)
class SmokeOptions:
    """Selected stack targets for an automated `smoke` verification run."""

    name: str
    include_dart: bool
    include_firebase: bool
    include_react: bool
    include_python: bool
    include_go: bool


def resolve_sandbox_dir(name: str, *, scratch_root: Path = SCRATCH_ROOT) -> Path:
    """Validate `<name>` and return its path strictly jailed inside `scratch_root`.

    Args:
        name: Requested sandbox directory slug.
        scratch_root: Root `scratch/` directory (defaults to `<repo>/scratch`).

    Returns:
        Resolved child directory path under `scratch_root`.

    Raises:
        SandboxError: If `name` contains path separators, traversal tokens, or escapes
            `scratch_root`.
    """
    cleaned = name.strip()
    if not _SANDBOX_NAME_PATTERN.match(cleaned) or cleaned in {".", ".."}:
        raise SandboxError(
            f"Invalid sandbox name {name!r}. Use 1-64 alphanumeric, '.', '_', or '-' characters."
        )

    resolved_root = scratch_root.resolve()
    candidate = (resolved_root / cleaned).resolve()
    if candidate.parent != resolved_root:
        raise SandboxError(f"Sandbox path {candidate} escapes {resolved_root}.")
    return candidate


def remove_tree_safely(target: Path, *, scratch_root: Path = SCRATCH_ROOT) -> None:
    """Delete a validated sandbox directory tree inside `scratch_root` without shell `rm -rf`.

    Args:
        target: Sandbox path to delete.
        scratch_root: Root `scratch/` directory enforcing path containment.

    Raises:
        SandboxError: If `target` is not a direct child of `scratch_root`.
    """
    resolved_root = scratch_root.resolve()
    resolved_target = target.resolve()
    if resolved_target.parent != resolved_root:
        raise SandboxError(f"Refusing to delete path outside {resolved_root}: {resolved_target}")
    if not resolved_target.exists():
        return

    def _clear_readonly(func: Callable[[str], object], path: str, _exc: object) -> None:
        # Git packfiles inside `.git/objects/pack/` are marked read-only (0444); restore
        # owner write permission before retrying `shutil.rmtree` removal.
        os.chmod(path, stat.S_IRUSR | stat.S_IWUSR | stat.S_IXUSR)
        func(path)

    shutil.rmtree(resolved_target, onexc=_clear_readonly)


def run_checked(
    command: list[str],
    *,
    cwd: Path,
    stream_output: bool = False,
) -> subprocess.CompletedProcess[str]:
    """Run a subprocess in `cwd`, raising `SandboxError` on non-zero exit.

    Args:
        command: Command token list.
        cwd: Working directory for execution.
        stream_output: When True, inherit stdout/stderr so live progress streams to terminal.

    Returns:
        Completed subprocess result.
    """
    binary = command[0]
    if shutil.which(binary) is None and not Path(binary).is_file():
        raise SandboxError(f"Required executable {binary!r} not found on PATH.")

    completed = subprocess.run(
        command,
        cwd=str(cwd),
        capture_output=not stream_output,
        text=True,
        check=False,
    )
    if completed.returncode != 0:
        details = ""
        if not stream_output:
            combined = f"{completed.stdout}\n{completed.stderr}".strip()
            tail = "\n".join(combined.splitlines()[-25:])
            details = f"\n{tail}" if tail else ""
        raise SandboxError(
            f"Command failed (exit {completed.returncode}) in {cwd.name}: "
            f"{' '.join(command)}{details}"
        )
    return completed


def copy_working_tree_to_sandbox(
    sandbox_dir: Path,
    *,
    repo_root: Path = REPO_ROOT,
) -> None:
    """Copy the live `harness` working tree into `sandbox_dir` while excluding caches/git."""

    def _ignore(_dirpath: str, names: list[str]) -> set[str]:
        ignored: set[str] = set()
        for entry in names:
            if entry in _COPY_EXCLUDED_NAMES:
                ignored.add(entry)
                continue
            if Path(entry).suffix in _COPY_EXCLUDED_SUFFIXES:
                ignored.add(entry)
        return ignored

    shutil.copytree(repo_root, sandbox_dir, ignore=_ignore)


def init_git_repository(sandbox_dir: Path, commit_message: str) -> None:
    """Initialize an isolated `main` git repository inside `sandbox_dir`."""
    run_checked(["git", "init", "-b", "main"], cwd=sandbox_dir)
    run_checked(["git", "config", "user.name", "Harness Sandbox"], cwd=sandbox_dir)
    run_checked(["git", "config", "user.email", "sandbox@harness.local"], cwd=sandbox_dir)
    run_checked(["git", "add", "."], cwd=sandbox_dir)
    run_checked(["git", "commit", "-m", commit_message], cwd=sandbox_dir)


def create_sandbox_clone(
    name: str,
    *,
    force: bool,
    repo_root: Path = REPO_ROOT,
    scratch_root: Path = SCRATCH_ROOT,
) -> Path:
    """Create a fresh git-initialized clone of the live `harness` working tree in `scratch/`.

    Args:
        name: Sandbox slug under `scratch/`.
        force: Overwrite `scratch/<name>/` if it already exists.
        repo_root: Source `harness` repository root.
        scratch_root: Destination `scratch/` root directory.

    Returns:
        Path to the initialized sandbox directory.
    """
    scratch_root.mkdir(parents=True, exist_ok=True)
    sandbox_dir = resolve_sandbox_dir(name, scratch_root=scratch_root)
    if sandbox_dir.exists():
        if not force:
            raise SandboxError(
                f"Sandbox 'scratch/{name}' already exists. Pass --force to recreate it "
                f"or run 'python3 _agents/scripts/harness_sandbox.py clean {name}'."
            )
        remove_tree_safely(sandbox_dir, scratch_root=scratch_root)

    copy_working_tree_to_sandbox(sandbox_dir, repo_root=repo_root)
    init_git_repository(sandbox_dir, "Initialize sandbox from harness")
    return sandbox_dir


def simulate_post_kickoff_cleanup(sandbox_dir: Path, project_slug: str) -> None:
    """Transition `sandbox_dir` into post-`kickoff-new-project` state for realistic verification."""
    docs_dir = sandbox_dir / "docs"
    docs_dir.mkdir(parents=True, exist_ok=True)

    (docs_dir / "PROGRESS.md").write_text(
        f"# Project Progress Ledger — `{project_slug}`\n\n"
        "## Active Milestone\n"
        "- [x] Milestone 0: Initialize workspace from `harness` and verify baseline stack.\n",
        encoding="utf-8",
    )
    (sandbox_dir / "AGENTS.md").write_text(
        f"# Workspace Agent Contract (`{project_slug}`)\n\n"
        "Initialized sandbox workspace generated by `harness_sandbox.py`.\n\n"
        "## Verification\n"
        "- Strict gate: `python3 _agents/skills/verify-codebase/scripts/verify_workspace.py "
        "--mode strict`\n",
        encoding="utf-8",
    )

    # Remove base-harness-only files just as `kickoff-new-project` does in real app clones.
    for rel_cleanup in ("TEMPLATE_PLAN.md", "_agents/scripts/harness_sandbox.py"):
        cleanup_path = sandbox_dir / rel_cleanup
        if cleanup_path.is_file():
            cleanup_path.unlink()


def _run_with_offline_fallback(
    online_cmd: list[str],
    *,
    offline_flag_index: int,
    cwd: Path,
) -> None:
    """Attempt a Flutter/Dart CLI command with `--offline` first, falling back to network."""
    offline_cmd = [
        *online_cmd[:offline_flag_index],
        "--offline",
        *online_cmd[offline_flag_index:],
    ]
    attempt = subprocess.run(
        offline_cmd,
        cwd=str(cwd),
        capture_output=True,
        text=True,
        check=False,
    )
    if attempt.returncode == 0:
        return
    run_checked(online_cmd, cwd=cwd)


def _scaffold_shared_models(sandbox_dir: Path) -> None:
    """Scaffold `packages/shared_models` using Dart 3.13+/3.14+ primary constructors and `checks`."""
    pkg_dir = sandbox_dir / "packages" / "shared_models"
    (pkg_dir / "lib").mkdir(parents=True, exist_ok=True)
    (pkg_dir / "test").mkdir(parents=True, exist_ok=True)

    dart_lints = (
        sandbox_dir
        / "_agents/skills/add-backend-cloud-run/resources/dart_analysis_options.yaml"
    )
    shutil.copyfile(dart_lints, pkg_dir / "analysis_options.yaml")

    (pkg_dir / "pubspec.yaml").write_text(
        "name: shared_models\n"
        "description: Pure-Dart DTOs shared between Flutter client and Dart Cloud Run API.\n"
        "version: 0.1.0\n"
        "publish_to: none\n"
        "resolution: workspace\n\n"
        "environment:\n"
        "  sdk: ^3.13.0\n\n"
        "dev_dependencies:\n"
        "  checks: ^0.4.0\n"
        "  lints: ^6.1.0\n"
        "  test: ^1.25.0\n",
        encoding="utf-8",
    )

    (pkg_dir / "lib" / "shared_models.dart").write_text(
        "/// Shared wire DTOs for habits and service health checks.\n"
        "library;\n\n"
        "/// Immutable wire representation of a user habit.\n"
        "final class const HabitDto({\n"
        "  /// Stable unique identifier.\n"
        "  required final String id,\n\n"
        "  /// Human-readable habit label.\n"
        "  required final String title,\n\n"
        "  /// Whether the habit has been completed today.\n"
        "  final bool isCompleted = false,\n"
        "}) {\n"
        "  /// Creates a [HabitDto].\n"
        "  this;\n\n"
        "  /// Parses and validates a [HabitDto] from decoded JSON.\n"
        "  factory HabitDto.fromJson(Map<String, Object?> json) {\n"
        "    return switch (json) {\n"
        "      {\n"
        "        'id': final String id,\n"
        "        'title': final String title,\n"
        "        'isCompleted': final bool isCompleted,\n"
        "      } =>\n"
        "        HabitDto(id: id, title: title, isCompleted: isCompleted),\n"
        "      {'id': final String id, 'title': final String title} => HabitDto(\n"
        "        id: id,\n"
        "        title: title,\n"
        "      ),\n"
        "      _ => throw FormatException('Invalid HabitDto payload: $json'),\n"
        "    };\n"
        "  }\n\n"
        "  /// Serializes this DTO to a JSON-encodable map.\n"
        "  Map<String, Object?> toJson() => <String, Object?>{\n"
        "    'id': id,\n"
        "    'title': title,\n"
        "    'isCompleted': isCompleted,\n"
        "  };\n\n"
        "  /// Returns a copy with selected fields updated.\n"
        "  HabitDto copyWith({String? title, bool? isCompleted}) {\n"
        "    return HabitDto(\n"
        "      id: id,\n"
        "      title: title ?? this.title,\n"
        "      isCompleted: isCompleted ?? this.isCompleted,\n"
        "    );\n"
        "  }\n"
        "}\n\n"
        "/// Health endpoint payload returned by `GET /healthz`.\n"
        "final class const HealthStatusDto({\n"
        "  /// Service readiness label (for example, `'ok'`).\n"
        "  required final String status,\n\n"
        "  /// Total number of tracked habits in the store.\n"
        "  required final int habitCount,\n"
        "}) {\n"
        "  /// Creates a [HealthStatusDto].\n"
        "  this;\n\n"
        "  /// Parses a [HealthStatusDto] from decoded JSON.\n"
        "  factory HealthStatusDto.fromJson(Map<String, Object?> json) {\n"
        "    return switch (json) {\n"
        "      {'status': final String status, 'habitCount': final int habitCount} =>\n"
        "        HealthStatusDto(status: status, habitCount: habitCount),\n"
        "      _ => throw FormatException('Invalid HealthStatusDto payload: $json'),\n"
        "    };\n"
        "  }\n\n"
        "  /// Serializes this health status to a JSON-encodable map.\n"
        "  Map<String, Object?> toJson() => <String, Object?>{\n"
        "    'status': status,\n"
        "    'habitCount': habitCount,\n"
        "  };\n"
        "}\n",
        encoding="utf-8",
    )

    (pkg_dir / "test" / "shared_models_test.dart").write_text(
        "import 'package:checks/checks.dart';\n"
        "import 'package:shared_models/shared_models.dart';\n"
        "import 'package:test/scaffolding.dart';\n\n"
        "void main() {\n"
        "  group('HabitDto', () {\n"
        "    test('round-trips JSON and supports copyWith', () {\n"
        "      const original = HabitDto(id: 'h-1', title: 'Read 20 pages');\n"
        "      final toggled = original.copyWith(isCompleted: true);\n"
        "      final roundTripped = HabitDto.fromJson(toggled.toJson());\n\n"
        "      check(roundTripped.id).equals('h-1');\n"
        "      check(roundTripped.title).equals('Read 20 pages');\n"
        "      check(roundTripped.isCompleted).isTrue;\n"
        "    });\n\n"
        "    test('throws FormatException when required keys are missing', () {\n"
        "      check(\n"
        "        () => HabitDto.fromJson(const <String, Object?>{'id': 'only-id'}),\n"
        "      ).throws<FormatException>();\n"
        "    });\n"
        "  });\n"
        "}\n",
        encoding="utf-8",
    )


def _scaffold_dart_service(sandbox_dir: Path) -> None:
    """Scaffold `services/api` (`shelf` + `shared_models` + `Fake*` + `package:checks`)."""
    svc_dir = sandbox_dir / "services" / "api"
    (svc_dir / "bin").mkdir(parents=True, exist_ok=True)
    (svc_dir / "lib").mkdir(parents=True, exist_ok=True)
    (svc_dir / "test").mkdir(parents=True, exist_ok=True)

    dart_lints = (
        sandbox_dir
        / "_agents/skills/add-backend-cloud-run/resources/dart_analysis_options.yaml"
    )
    shutil.copyfile(dart_lints, svc_dir / "analysis_options.yaml")

    (svc_dir / "pubspec.yaml").write_text(
        "name: api_service\n"
        "description: Stateless Dart Cloud Run API consuming shared_models.\n"
        "version: 0.1.0\n"
        "publish_to: none\n"
        "resolution: workspace\n\n"
        "environment:\n"
        "  sdk: ^3.13.0\n\n"
        "dependencies:\n"
        "  shared_models: any\n"
        "  shelf: ^1.4.0\n"
        "  shelf_router: ^1.1.0\n\n"
        "dev_dependencies:\n"
        "  checks: ^0.4.0\n"
        "  lints: ^6.1.0\n"
        "  test: ^1.25.0\n",
        encoding="utf-8",
    )

    (svc_dir / "lib" / "habit_api.dart").write_text(
        "import 'dart:convert';\n\n"
        "import 'package:shared_models/shared_models.dart';\n"
        "import 'package:shelf/shelf.dart';\n"
        "import 'package:shelf_router/shelf_router.dart';\n\n"
        "/// Storage boundary for habits served by the HTTP API.\n"
        "abstract interface class HabitStore {\n"
        "  /// Returns all persisted habits in display order.\n"
        "  List<HabitDto> listHabits();\n"
        "}\n\n"
        "/// Deterministic in-memory [HabitStore] used for local runs and unit tests.\n"
        "final class FakeHabitStore implements HabitStore {\n"
        "  /// Creates a [FakeHabitStore] seeded with [initialHabits].\n"
        "  FakeHabitStore({List<HabitDto>? initialHabits})\n"
        "    : _habits = List<HabitDto>.of(\n"
        "        initialHabits ??\n"
        "            const <HabitDto>[\n"
        "              HabitDto(id: 'habit-1', title: 'Morning walk'),\n"
        "            ],\n"
        "      );\n\n"
        "  final List<HabitDto> _habits;\n\n"
        "  @override\n"
        "  List<HabitDto> listHabits() => List<HabitDto>.unmodifiable(_habits);\n"
        "}\n\n"
        "/// Builds the `shelf` HTTP [Handler] exposing `/healthz` and `/v1/habits`.\n"
        "Handler buildApiHandler(HabitStore store) {\n"
        "  final router = Router()\n"
        "    ..get('/healthz', (Request _) {\n"
        "      final payload = HealthStatusDto(\n"
        "        status: 'ok',\n"
        "        habitCount: store.listHabits().length,\n"
        "      );\n"
        "      return Response.ok(\n"
        "        jsonEncode(payload.toJson()),\n"
        "        headers: const <String, String>{'content-type': 'application/json'},\n"
        "      );\n"
        "    })\n"
        "    ..get('/v1/habits', (Request _) {\n"
        "      final items = store\n"
        "          .listHabits()\n"
        "          .map((HabitDto h) => h.toJson())\n"
        "          .toList();\n"
        "      return Response.ok(\n"
        "        jsonEncode(<String, Object?>{'items': items}),\n"
        "        headers: const <String, String>{'content-type': 'application/json'},\n"
        "      );\n"
        "    });\n"
        "  return const Pipeline().addHandler(router.call);\n"
        "}\n",
        encoding="utf-8",
    )

    (svc_dir / "bin" / "server.dart").write_text(
        "import 'dart:io';\n\n"
        "import 'package:api_service/habit_api.dart';\n"
        "import 'package:shelf/shelf_io.dart' as shelf_io;\n\n"
        "/// Starts the stateless Cloud Run HTTP server on `$PORT` (default `8080`).\n"
        "Future<void> main() async {\n"
        "  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 8080;\n"
        "  final server = await shelf_io.serve(\n"
        "    buildApiHandler(FakeHabitStore()),\n"
        "    InternetAddress.anyIPv4,\n"
        "    port,\n"
        "  );\n"
        "  stdout.writeln('Listening on port ${server.port}');\n"
        "}\n",
        encoding="utf-8",
    )

    (svc_dir / "test" / "habit_api_test.dart").write_text(
        "import 'dart:convert';\n\n"
        "import 'package:api_service/habit_api.dart';\n"
        "import 'package:checks/checks.dart';\n"
        "import 'package:shared_models/shared_models.dart';\n"
        "import 'package:shelf/shelf.dart';\n"
        "import 'package:test/scaffolding.dart';\n\n"
        "void main() {\n"
        "  test('GET /healthz and GET /v1/habits return typed shared_models JSON', () async {\n"
        "    final handler = buildApiHandler(\n"
        "      FakeHabitStore(\n"
        "        initialHabits: const <HabitDto>[\n"
        "          HabitDto(id: 'h-1', title: 'Stretch', isCompleted: true),\n"
        "        ],\n"
        "      ),\n"
        "    );\n\n"
        "    final healthRes = await handler(\n"
        "      Request('GET', Uri.parse('http://localhost/healthz')),\n"
        "    );\n"
        "    check(healthRes.statusCode).equals(200);\n"
        "    final healthJson =\n"
        "        jsonDecode(await healthRes.readAsString()) as Map<String, Object?>;\n"
        "    final health = HealthStatusDto.fromJson(healthJson);\n"
        "    check(health.status).equals('ok');\n"
        "    check(health.habitCount).equals(1);\n\n"
        "    final habitsRes = await handler(\n"
        "      Request('GET', Uri.parse('http://localhost/v1/habits')),\n"
        "    );\n"
        "    check(habitsRes.statusCode).equals(200);\n"
        "    final habitsBody =\n"
        "        jsonDecode(await habitsRes.readAsString()) as Map<String, Object?>;\n"
        "    final rawItems = habitsBody['items']! as List<Object?>;\n"
        "    check(rawItems).length.equals(1);\n"
        "  });\n"
        "}\n",
        encoding="utf-8",
    )


def _scaffold_flutter_app(sandbox_dir: Path) -> None:
    """Scaffold `apps/mobile` following the harness MVVM + `pumpScreenMatrix` + workbench slice."""
    apps_dir = sandbox_dir / "apps"
    apps_dir.mkdir(parents=True, exist_ok=True)

    _run_with_offline_fallback(
        [
            "flutter",
            "create",
            "--no-pub",
            "--org",
            "com.example",
            "--project-name",
            "smoke_mobile",
            "--platforms",
            "android,ios,web,macos",
            "apps/mobile",
        ],
        offline_flag_index=2,
        cwd=sandbox_dir,
    )

    app_dir = apps_dir / "mobile"
    flutter_res = sandbox_dir / "_agents/skills/add-client-flutter/resources"
    shutil.copyfile(flutter_res / "analysis_options.yaml", app_dir / "analysis_options.yaml")

    (app_dir / "config").mkdir(parents=True, exist_ok=True)
    shutil.copyfile(
        flutter_res / "config_dev.example.json",
        app_dir / "config" / "dev.example.json",
    )

    (app_dir / "test" / "helpers").mkdir(parents=True, exist_ok=True)
    shutil.copyfile(
        flutter_res / "screen_matrix_harness.dart",
        app_dir / "test" / "helpers" / "screen_matrix_harness.dart",
    )
    shutil.copyfile(
        flutter_res / "screenshot_harness.dart",
        app_dir / "test" / "helpers" / "screenshot_harness.dart",
    )

    # Copy the canonical design-system workbench template so strict smoke checks
    # verify its compilation, analyzer cleanliness, and BuildContext theme scoping.
    workbench_dir = app_dir / "lib" / "ui" / "core" / "workbench"
    workbench_dir.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(
        sandbox_dir
        / "_agents/skills/design-system-workbench/resources/flutter_design_workbench.dart",
        workbench_dir / "design_system_workbench_screen.dart",
    )

    (app_dir / "pubspec.yaml").write_text(
        "name: smoke_mobile\n"
        "description: Smoke-test Flutter MVVM client linked via Dart Pub Workspace.\n"
        "publish_to: none\n"
        "version: 0.1.0+1\n"
        "resolution: workspace\n\n"
        "environment:\n"
        "  sdk: ^3.13.0\n\n"
        "dependencies:\n"
        "  flutter:\n"
        "    sdk: flutter\n"
        "  material_ui: ^1.11.1\n"
        "  shared_models: any\n\n"
        "dev_dependencies:\n"
        "  checks: ^0.4.0\n"
        "  flutter_lints: ^6.0.0\n"
        "  flutter_test:\n"
        "    sdk: flutter\n\n"
        "flutter:\n"
        "  uses-material-design: true\n",
        encoding="utf-8",
    )

    _write_flutter_mvvm_sources(app_dir)


def _write_flutter_mvvm_sources(app_dir: Path) -> None:
    """Write MVVM `Result`, `Command`, `FakeHabitRepository`, `ViewModel`, View, and tests."""
    utils_dir = app_dir / "lib" / "utils"
    repo_dir = app_dir / "lib" / "data" / "repositories"
    vm_dir = app_dir / "lib" / "ui" / "habits" / "view_models"
    widgets_dir = app_dir / "lib" / "ui" / "habits" / "widgets"
    for folder in (utils_dir, repo_dir, vm_dir, widgets_dir):
        folder.mkdir(parents=True, exist_ok=True)

    (utils_dir / "result.dart").write_text(
        "/// Typed outcome union representing either [Ok] or [Failure].\n"
        "sealed class Result<T> {\n"
        "  /// Base const constructor for [Result] subtypes.\n"
        "  const Result();\n"
        "}\n\n"
        "/// Successful [Result] wrapping [value].\n"
        "final class const Ok<T>(\n"
        "  /// Resolved payload value.\n"
        "  final T value,\n"
        ") extends Result<T> {\n"
        "  /// Creates an [Ok] outcome carrying [value].\n"
        "  this;\n"
        "}\n\n"
        "/// Failed [Result] wrapping [error].\n"
        "final class const Failure<T>(\n"
        "  /// Failure reason returned by the operation.\n"
        "  final Object error,\n"
        ") extends Result<T> {\n"
        "  /// Creates a [Failure] outcome carrying [error].\n"
        "  this;\n"
        "}\n",
        encoding="utf-8",
    )

    (utils_dir / "command.dart").write_text(
        "import 'package:flutter/foundation.dart';\n\n"
        "import 'result.dart';\n\n"
        "/// Observable async action wrapper preventing duplicate concurrent executions.\n"
        "final class Command0<T> extends ChangeNotifier {\n"
        "  /// Creates a zero-argument command backed by [_action].\n"
        "  Command0(this._action);\n\n"
        "  final Future<Result<T>> Function() _action;\n"
        "  bool _running = false;\n"
        "  Result<T>? _result;\n\n"
        "  /// Whether [_action] is currently in flight.\n"
        "  bool get running => _running;\n\n"
        "  /// Most recent execution outcome, or `null` before first completion.\n"
        "  Result<T>? get result => _result;\n\n"
        "  /// Executes [_action] unless already running.\n"
        "  Future<void> execute() async {\n"
        "    if (_running) {\n"
        "      return;\n"
        "    }\n"
        "    _running = true;\n"
        "    notifyListeners();\n"
        "    try {\n"
        "      _result = await _action();\n"
        "    } finally {\n"
        "      _running = false;\n"
        "      notifyListeners();\n"
        "    }\n"
        "  }\n"
        "}\n",
        encoding="utf-8",
    )

    (repo_dir / "habit_repository.dart").write_text(
        "import 'package:shared_models/shared_models.dart';\n\n"
        "import '../../utils/result.dart';\n\n"
        "/// Domain repository contract for reading and toggling daily habits.\n"
        "abstract interface class HabitRepository {\n"
        "  /// Loads the user's ordered habit list.\n"
        "  Future<Result<List<HabitDto>>> fetchHabits();\n\n"
        "  /// Flips completion state for [id] and returns the updated list.\n"
        "  Future<Result<List<HabitDto>>> toggleHabit(String id);\n"
        "}\n\n"
        "/// Stateful in-memory [HabitRepository] for local runs and deterministic tests.\n"
        "final class FakeHabitRepository implements HabitRepository {\n"
        "  /// Creates a [FakeHabitRepository] with optional seed habits.\n"
        "  FakeHabitRepository({List<HabitDto>? initialHabits})\n"
        "    : _items = List<HabitDto>.of(\n"
        "        initialHabits ??\n"
        "            const <HabitDto>[\n"
        "              HabitDto(id: 'h-1', title: 'Drink water'),\n"
        "              HabitDto(id: 'h-2', title: 'Review architecture specs'),\n"
        "            ],\n"
        "      );\n\n"
        "  final List<HabitDto> _items;\n\n"
        "  @override\n"
        "  Future<Result<List<HabitDto>>> fetchHabits() async {\n"
        "    return Ok<List<HabitDto>>(List<HabitDto>.unmodifiable(_items));\n"
        "  }\n\n"
        "  @override\n"
        "  Future<Result<List<HabitDto>>> toggleHabit(String id) async {\n"
        "    final index = _items.indexWhere((HabitDto h) => h.id == id);\n"
        "    if (index == -1) {\n"
        "      return Failure<List<HabitDto>>(StateError('Unknown habit id: $id'));\n"
        "    }\n"
        "    final current = _items[index];\n"
        "    _items[index] = current.copyWith(isCompleted: !current.isCompleted);\n"
        "    return Ok<List<HabitDto>>(List<HabitDto>.unmodifiable(_items));\n"
        "  }\n"
        "}\n",
        encoding="utf-8",
    )

    (vm_dir / "habits_view_model.dart").write_text(
        "import 'package:flutter/foundation.dart';\n"
        "import 'package:shared_models/shared_models.dart';\n\n"
        "import '../../../../data/repositories/habit_repository.dart';\n"
        "import '../../../../utils/command.dart';\n"
        "import '../../../../utils/result.dart';\n\n"
        "/// UI state union rendered by `HabitsScreen`.\n"
        "sealed class HabitsUiState {\n"
        "  /// Base const constructor for [HabitsUiState].\n"
        "  const HabitsUiState();\n"
        "}\n\n"
        "/// Initial loading state while habits are fetched.\n"
        "final class const HabitsLoading() extends HabitsUiState {\n"
        "  /// Creates a [HabitsLoading] state.\n"
        "  this;\n"
        "}\n\n"
        "/// Populated state displaying [habits].\n"
        "final class const HabitsLoaded(\n"
        "  /// Ordered habit list displayed by the screen.\n"
        "  final List<HabitDto> habits,\n"
        ") extends HabitsUiState {\n"
        "  /// Creates a [HabitsLoaded] state.\n"
        "  this;\n"
        "}\n\n"
        "/// Error state surfacing a human-readable [message].\n"
        "final class const HabitsError(\n"
        "  /// Human-readable error message.\n"
        "  final String message,\n"
        ") extends HabitsUiState {\n"
        "  /// Creates a [HabitsError] state.\n"
        "  this;\n"
        "}\n\n"
        "/// Presentation controller coordinating habit loading and completion toggles.\n"
        "final class HabitsViewModel extends ChangeNotifier {\n"
        "  /// Creates a [HabitsViewModel] wired to [repository].\n"
        "  HabitsViewModel({required this.repository}) {\n"
        "    loadCommand = Command0<List<HabitDto>>(_load);\n"
        "  }\n\n"
        "  /// Repository supplying habit reads and completion toggles.\n"
        "  final HabitRepository repository;\n"
        "  HabitsUiState _state = const HabitsLoading();\n\n"
        "  /// Command driving initial and manual reload requests.\n"
        "  late final Command0<List<HabitDto>> loadCommand;\n\n"
        "  /// Current screen state observed by the view.\n"
        "  HabitsUiState get state => _state;\n\n"
        "  Future<Result<List<HabitDto>>> _load() async {\n"
        "    final outcome = await repository.fetchHabits();\n"
        "    _applyResult(outcome);\n"
        "    return outcome;\n"
        "  }\n\n"
        "  /// Toggles completion status for the habit matching [id].\n"
        "  Future<void> toggle(String id) async {\n"
        "    final outcome = await repository.toggleHabit(id);\n"
        "    _applyResult(outcome);\n"
        "  }\n\n"
        "  void _applyResult(Result<List<HabitDto>> outcome) {\n"
        "    _state = switch (outcome) {\n"
        "      Ok<List<HabitDto>>(:final value) => HabitsLoaded(value),\n"
        "      Failure<List<HabitDto>>(:final error) => HabitsError(error.toString()),\n"
        "    };\n"
        "    notifyListeners();\n"
        "  }\n"
        "}\n",
        encoding="utf-8",
    )

    (widgets_dir / "habits_screen.dart").write_text(
        "import 'package:material_ui/material_ui.dart';\n"
        "import 'package:shared_models/shared_models.dart';\n\n"
        "import '../view_models/habits_view_model.dart';\n\n"
        "/// Primary habits checklist screen observing [HabitsViewModel].\n"
        "final class const HabitsScreen({\n"
        "  super.key,\n"
        "  /// ViewModel supplying state and user action commands.\n"
        "  required final HabitsViewModel viewModel,\n"
        "}) extends StatelessWidget {\n"
        "  /// Creates a [HabitsScreen].\n"
        "  this;\n\n"
        "  @override\n"
        "  Widget build(BuildContext context) {\n"
        "    return Scaffold(\n"
        "      appBar: AppBar(title: const Text('Daily Habits')),\n"
        "      body: SafeArea(\n"
        "        child: ListenableBuilder(\n"
        "          listenable: viewModel,\n"
        "          builder: (BuildContext context, Widget? _) {\n"
        "            return switch (viewModel.state) {\n"
        "              HabitsLoading() => const Center(\n"
        "                child: CircularProgressIndicator(),\n"
        "              ),\n"
        "              HabitsError(:final message) => Center(\n"
        "                child: Padding(\n"
        "                  padding: const EdgeInsets.all(16),\n"
        "                  child: Text(message, textAlign: TextAlign.center),\n"
        "                ),\n"
        "              ),\n"
        "              HabitsLoaded(:final habits) => _HabitListView(\n"
        "                habits: habits,\n"
        "                onToggle: viewModel.toggle,\n"
        "              ),\n"
        "            };\n"
        "          },\n"
        "        ),\n"
        "      ),\n"
        "    );\n"
        "  }\n"
        "}\n\n"
        "final class const _HabitListView({\n"
        "  required final List<HabitDto> habits,\n"
        "  required final ValueChanged<String> onToggle,\n"
        "}) extends StatelessWidget {\n"
        "  @override\n"
        "  Widget build(BuildContext context) {\n"
        "    if (habits.isEmpty) {\n"
        "      return const Center(child: Text('No habits scheduled yet.'));\n"
        "    }\n"
        "    return ListView.builder(\n"
        "      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),\n"
        "      itemCount: habits.length,\n"
        "      itemBuilder: (BuildContext context, int index) {\n"
        "        final habit = habits[index];\n"
        "        return _HabitRow(\n"
        "          habit: habit,\n"
        "          onChanged: () => onToggle(habit.id),\n"
        "        );\n"
        "      },\n"
        "    );\n"
        "  }\n"
        "}\n\n"
        "final class const _HabitRow({\n"
        "  required final HabitDto habit,\n"
        "  required final VoidCallback onChanged,\n"
        "}) extends StatelessWidget {\n"
        "  @override\n"
        "  Widget build(BuildContext context) {\n"
        "    return Card(\n"
        "      child: CheckboxListTile(\n"
        "        value: habit.isCompleted,\n"
        "        onChanged: (bool? _) => onChanged(),\n"
        "        title: Text(habit.title),\n"
        "      ),\n"
        "    );\n"
        "  }\n"
        "}\n",
        encoding="utf-8",
    )

    (app_dir / "lib" / "main.dart").write_text(
        "import 'dart:async';\n\n"
        "import 'package:material_ui/material_ui.dart';\n\n"
        "import 'data/repositories/habit_repository.dart';\n"
        "import 'ui/habits/view_models/habits_view_model.dart';\n"
        "import 'ui/habits/widgets/habits_screen.dart';\n\n"
        "/// Launches the local-first `SmokeApp` with explicit constructor DI.\n"
        "void main() {\n"
        "  final viewModel = HabitsViewModel(repository: FakeHabitRepository());\n"
        "  unawaited(viewModel.loadCommand.execute());\n"
        "  runApp(SmokeApp(viewModel: viewModel));\n"
        "}\n\n"
        "/// Root Material 3 application shell.\n"
        "final class const SmokeApp({\n"
        "  super.key,\n"
        "  /// Root habits view model injected from `main()` or widget tests.\n"
        "  required final HabitsViewModel viewModel,\n"
        "  /// Active theme mode override used by multi-viewport matrix tests.\n"
        "  final ThemeMode themeMode = ThemeMode.system,\n"
        "}) extends StatelessWidget {\n"
        "  /// Creates a [SmokeApp].\n"
        "  this;\n\n"
        "  @override\n"
        "  Widget build(BuildContext context) {\n"
        "    return MaterialApp(\n"
        "      title: 'Harness Smoke App',\n"
        "      themeMode: themeMode,\n"
        "      theme: ThemeData(\n"
        "        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),\n"
        "      ),\n"
        "      darkTheme: ThemeData(\n"
        "        colorScheme: ColorScheme.fromSeed(\n"
        "          seedColor: Colors.teal,\n"
        "          brightness: Brightness.dark,\n"
        "        ),\n"
        "      ),\n"
        "      home: HabitsScreen(viewModel: viewModel),\n"
        "    );\n"
        "  }\n"
        "}\n",
        encoding="utf-8",
    )

    (app_dir / "test" / "widget_test.dart").write_text(
        "import 'package:checks/checks.dart';\n"
        "import 'package:flutter_test/flutter_test.dart';\n"
        "import 'package:material_ui/material_ui.dart';\n"
        "import 'package:shared_models/shared_models.dart';\n"
        "import 'package:smoke_mobile/data/repositories/habit_repository.dart';\n"
        "import 'package:smoke_mobile/main.dart';\n"
        "import 'package:smoke_mobile/ui/core/workbench/design_system_workbench_screen.dart';\n"
        "import 'package:smoke_mobile/ui/habits/view_models/habits_view_model.dart';\n\n"
        "import 'helpers/screen_matrix_harness.dart';\n\n"
        "const List<DesignThemePreset> _kSmokePresets = <DesignThemePreset>[\n"
        "  DesignThemePreset(\n"
        "    id: 'sharp-test',\n"
        "    name: 'Sharp Test',\n"
        "    tagline: 'Verifies const workbench, preview context, and matrix layout.',\n"
        "    lightScheme: ColorScheme.light(),\n"
        "    darkScheme: ColorScheme.dark(),\n"
        "    tokens: AppDesignTokens(\n"
        "      radiusSm: 2,\n"
        "      radiusMd: 4,\n"
        "      radiusLg: 8,\n"
        "      borderWidth: 1.5,\n"
        "      cardElevation: 0,\n"
        "      spacingUnit: 8,\n"
        "      motionFast: Duration(milliseconds: 120),\n"
        "      motionStandard: Duration(milliseconds: 200),\n"
        "    ),\n"
        "  ),\n"
        "];\n\n"
        "double? _observedRadius;\n"
        "Color? _observedInputBorderColor;\n"
        "Color? _expectedOutlineColor;\n\n"
        "Widget _buildSmokeCatalog({\n"
        "  required BuildContext context,\n"
        "  required DesignThemePreset activePreset,\n"
        "  required WorkbenchComponentState simulatedState,\n"
        "}) {\n"
        "  final theme = Theme.of(context);\n"
        "  _observedRadius = AppDesignTokens.of(context).radiusMd;\n"
        "  _expectedOutlineColor = theme.colorScheme.outline;\n"
        "  final enabledBorder = theme.inputDecorationTheme.enabledBorder;\n"
        "  if (enabledBorder is OutlineInputBorder) {\n"
        "    _observedInputBorderColor = enabledBorder.borderSide.color;\n"
        "  }\n"
        "  return Column(\n"
        "    crossAxisAlignment: CrossAxisAlignment.stretch,\n"
        "    children: <Widget>[\n"
        "      Text('${activePreset.name} (${simulatedState.label})'),\n"
        "      const SizedBox(height: 8),\n"
        "      const TextField(\n"
        "        decoration: InputDecoration(labelText: 'Preview field'),\n"
        "      ),\n"
        "    ],\n"
        "  );\n"
        "}\n\n"
        "void main() {\n"
        "  testWidgets('renders across kStandardScreenMatrix without overflow', (\n"
        "    WidgetTester tester,\n"
        "  ) async {\n"
        "    final repository = FakeHabitRepository(\n"
        "      initialHabits: const <HabitDto>[\n"
        "        HabitDto(id: 'h-1', title: 'Drink water'),\n"
        "        HabitDto(id: 'h-2', title: 'Write unit tests', isCompleted: true),\n"
        "      ],\n"
        "    );\n"
        "    final viewModel = HabitsViewModel(repository: repository);\n"
        "    await viewModel.loadCommand.execute();\n\n"
        "    await pumpScreenMatrix(\n"
        "      tester,\n"
        "      (ThemeMode mode) => SmokeApp(viewModel: viewModel, themeMode: mode),\n"
        "    );\n\n"
        "    check(viewModel.state)\n"
        "        .isA<HabitsLoaded>()\n"
        "        .has('habits.length', (HabitsLoaded s) => s.habits.length)\n"
        "        .equals(2);\n"
        "  });\n\n"
        "  testWidgets('toggling a habit updates HabitsViewModel state', (\n"
        "    WidgetTester tester,\n"
        "  ) async {\n"
        "    final viewModel = HabitsViewModel(\n"
        "      repository: FakeHabitRepository(\n"
        "        initialHabits: const <HabitDto>[\n"
        "          HabitDto(id: 'h-1', title: 'Morning walk'),\n"
        "        ],\n"
        "      ),\n"
        "    );\n"
        "    await viewModel.loadCommand.execute();\n\n"
        "    await tester.pumpWidget(SmokeApp(viewModel: viewModel));\n"
        "    await tester.tap(find.byType(CheckboxListTile));\n"
        "    await tester.pump();\n\n"
        "    final loaded = viewModel.state as HabitsLoaded;\n"
        "    check(loaded.habits.single.isCompleted).isTrue;\n"
        "  });\n\n"
        "  testWidgets(\n"
        "    'const DesignSystemWorkbenchScreen passes preview Theme and matrix',\n"
        "    (WidgetTester tester) async {\n"
        "      _observedRadius = null;\n"
        "      _observedInputBorderColor = null;\n"
        "      _expectedOutlineColor = null;\n\n"
        "      const workbench = DesignSystemWorkbenchScreen(\n"
        "        presets: _kSmokePresets,\n"
        "        catalogBuilder: _buildSmokeCatalog,\n"
        "      );\n\n"
        "      await pumpScreenMatrix(\n"
        "        tester,\n"
        "        (ThemeMode mode) => MaterialApp(themeMode: mode, home: workbench),\n"
        "      );\n\n"
        "      check(_observedRadius).equals(4);\n"
        "      check(_observedInputBorderColor).equals(_expectedOutlineColor);\n"
        "    },\n"
        "  );\n"
        "}\n",
        encoding="utf-8",
    )


def scaffold_dart_pub_workspace(sandbox_dir: Path) -> None:
    """Scaffold the linked Dart/Flutter Pub Workspace (`apps/mobile`, `shared_models`, `api`)."""
    _scaffold_shared_models(sandbox_dir)
    _scaffold_dart_service(sandbox_dir)
    _scaffold_flutter_app(sandbox_dir)

    (sandbox_dir / "pubspec.yaml").write_text(
        "name: smoke_workspace\n"
        "publish_to: none\n\n"
        "environment:\n"
        "  sdk: ^3.13.0\n\n"
        "workspace:\n"
        "  - apps/mobile\n"
        "  - packages/shared_models\n"
        "  - services/api\n",
        encoding="utf-8",
    )

    _run_with_offline_fallback(
        ["flutter", "pub", "get"],
        offline_flag_index=3,
        cwd=sandbox_dir,
    )
    run_checked(
        ["dart", "format", "apps/mobile", "packages/shared_models", "services/api"],
        cwd=sandbox_dir,
    )


def scaffold_firebase_stack(sandbox_dir: Path) -> None:
    """Scaffold `firebase/` rules, emulator config, and `@firebase/rules-unit-testing` kit."""
    fb_res = sandbox_dir / "_agents/skills/add-backend-firebase/resources"
    fb_dir = sandbox_dir / "firebase"
    (fb_dir / "tests").mkdir(parents=True, exist_ok=True)
    (fb_dir / "seed").mkdir(parents=True, exist_ok=True)

    shutil.copyfile(fb_res / "firebase.json", sandbox_dir / "firebase.json")
    shutil.copyfile(fb_res / "firebaserc.example", sandbox_dir / ".firebaserc")
    shutil.copyfile(fb_res / "firestore.rules", fb_dir / "firestore.rules")
    shutil.copyfile(fb_res / "storage.rules", fb_dir / "storage.rules")
    shutil.copyfile(fb_res / "firestore.indexes.json", fb_dir / "firestore.indexes.json")
    shutil.copyfile(fb_res / "firebase_package.json", fb_dir / "package.json")
    shutil.copyfile(
        fb_res / "firestore.rules.test.mjs",
        fb_dir / "tests" / "firestore.rules.test.mjs",
    )
    shutil.copyfile(
        fb_res / "seed_emulator.mjs",
        fb_dir / "seed" / "seed_emulator.mjs",
    )

    run_checked(["npm", "--prefix", "firebase", "install", "--no-audit", "--no-fund"], cwd=sandbox_dir)


def scaffold_python_service(sandbox_dir: Path) -> None:
    """Scaffold `services/py_api` (`FastAPI` + `uv` + `ruff` + `pyright` + `pytest`)."""
    py_dir = sandbox_dir / "services" / "py_api"
    pkg_dir = py_dir / "src" / "api_service"
    tests_dir = py_dir / "tests"
    pkg_dir.mkdir(parents=True, exist_ok=True)
    tests_dir.mkdir(parents=True, exist_ok=True)

    pyproject_src = (
        sandbox_dir / "_agents/skills/add-backend-cloud-run/resources/python_pyproject.toml"
    )
    shutil.copyfile(pyproject_src, py_dir / "pyproject.toml")
    (py_dir / "README.md").write_text("# Python Cloud Run Smoke Service\n", encoding="utf-8")
    (pkg_dir / "__init__.py").write_text("", encoding="utf-8")

    (pkg_dir / "main.py").write_text(
        '"""Stateless FastAPI Cloud Run smoke service."""\n\n'
        "from __future__ import annotations\n\n"
        "from fastapi import FastAPI\n"
        "from pydantic import BaseModel\n\n"
        "app = FastAPI(title=\"Smoke Python API\")\n\n\n"
        "class HealthResponse(BaseModel):\n"
        '    """Typed `/healthz` readiness payload."""\n\n'
        "    status: str\n\n\n"
        '@app.get("/healthz", response_model=HealthResponse)\n'
        "async def get_health() -> HealthResponse:\n"
        '    """Return liveness status for Cloud Run startup and health probes."""\n'
        '    return HealthResponse(status="ok")\n',
        encoding="utf-8",
    )

    (tests_dir / "test_health.py").write_text(
        "from __future__ import annotations\n\n"
        "from fastapi.testclient import TestClient\n\n"
        "from api_service.main import app\n\n\n"
        "def test_healthz_returns_ok() -> None:\n"
        "    client = TestClient(app)\n"
        '    response = client.get("/healthz")\n'
        "    assert response.status_code == 200\n"
        '    assert response.json() == {"status": "ok"}\n',
        encoding="utf-8",
    )

    run_checked(["uv", "sync"], cwd=py_dir)
    run_checked(["uv", "run", "ruff", "format", "."], cwd=py_dir)


def scaffold_go_service(sandbox_dir: Path) -> None:
    """Scaffold `services/go_api` (`net/http` + `gofmt` + `golangci-lint`/`go vet` + `-race`)."""
    go_dir = sandbox_dir / "services" / "go_api"
    cmd_dir = go_dir / "cmd" / "server"
    cmd_dir.mkdir(parents=True, exist_ok=True)

    golangci_src = sandbox_dir / "_agents/skills/add-backend-cloud-run/resources/go_golangci.yml"
    shutil.copyfile(golangci_src, go_dir / ".golangci.yml")

    (go_dir / "go.mod").write_text(
        "module example.com/smoke_go_api\n\n"
        "go 1.23\n",
        encoding="utf-8",
    )

    (cmd_dir / "main.go").write_text(
        "// Package main serves the stateless Go Cloud Run smoke API.\n"
        "package main\n\n"
        "import (\n"
        '\t"encoding/json"\n'
        '\t"log"\n'
        '\t"net/http"\n'
        '\t"os"\n'
        '\t"time"\n'
        ")\n\n"
        "// HealthResponse represents the JSON payload returned by GET /healthz.\n"
        "type HealthResponse struct {\n"
        '\tStatus string `json:"status"`\n'
        "}\n\n"
        "// NewMux constructs the HTTP handler mux for the service.\n"
        "func NewMux() *http.ServeMux {\n"
        "\tmux := http.NewServeMux()\n"
        '\tmux.HandleFunc("GET /healthz", func(w http.ResponseWriter, _ *http.Request) {\n'
        '\t\tw.Header().Set("Content-Type", "application/json")\n'
        '\t\t_ = json.NewEncoder(w).Encode(HealthResponse{Status: "ok"})\n'
        "\t})\n"
        "\treturn mux\n"
        "}\n\n"
        "func main() {\n"
        '\tport := os.Getenv("PORT")\n'
        '\tif port == "" {\n'
        '\t\tport = "8080"\n'
        "\t}\n"
        "\tserver := &http.Server{\n"
        '\t\tAddr:              ":" + port,\n'
        "\t\tHandler:           NewMux(),\n"
        "\t\tReadHeaderTimeout: 5 * time.Second,\n"
        "\t}\n"
        "\tif err := server.ListenAndServe(); err != nil && err != http.ErrServerClosed {\n"
        "\t\tlog.Fatal(err)\n"
        "\t}\n"
        "}\n",
        encoding="utf-8",
    )

    (cmd_dir / "main_test.go").write_text(
        "package main\n\n"
        "import (\n"
        '\t"net/http"\n'
        '\t"net/http/httptest"\n'
        '\t"strings"\n'
        '\t"testing"\n'
        ")\n\n"
        "func TestHealthzEndpoint(t *testing.T) {\n"
        '\treq := httptest.NewRequest(http.MethodGet, "/healthz", nil)\n'
        "\trec := httptest.NewRecorder()\n\n"
        "\tNewMux().ServeHTTP(rec, req)\n\n"
        "\tif rec.Code != http.StatusOK {\n"
        '\t\tt.Fatalf("expected 200 OK, got %d", rec.Code)\n'
        "\t}\n"
        '\tif !strings.Contains(rec.Body.String(), `"status":"ok"`) {\n'
        '\t\tt.Fatalf("unexpected body: %s", rec.Body.String())\n'
        "\t}\n"
        "}\n",
        encoding="utf-8",
    )

    run_checked(["gofmt", "-w", "."], cwd=go_dir)


def scaffold_react_app(sandbox_dir: Path) -> None:
    """Scaffold `apps/web` (React + strict TypeScript + ESLint + Prettier + Vitest)."""
    web_dir = sandbox_dir / "apps" / "web"
    src_dir = web_dir / "src"
    src_dir.mkdir(parents=True, exist_ok=True)

    react_res = sandbox_dir / "_agents/skills/add-client-react/resources"
    shutil.copyfile(react_res / "tsconfig.base.json", web_dir / "tsconfig.base.json")
    shutil.copyfile(react_res / "eslint.config.mjs", web_dir / "eslint.config.mjs")
    shutil.copyfile(react_res / "prettierrc.json", web_dir / ".prettierrc.json")

    (web_dir / "package.json").write_text(
        "{\n"
        '  "name": "smoke-web",\n'
        '  "private": true,\n'
        '  "version": "0.1.0",\n'
        '  "type": "module",\n'
        '  "scripts": {\n'
        '    "lint": "eslint .",\n'
        '    "lint:strict": "eslint . --max-warnings=0",\n'
        '    "test": "vitest --run"\n'
        "  },\n"
        '  "dependencies": {\n'
        '    "react": "^19.0.0",\n'
        '    "react-dom": "^19.0.0"\n'
        "  },\n"
        '  "devDependencies": {\n'
        '    "@eslint/js": "^9.19.0",\n'
        '    "@types/react": "^19.0.0",\n'
        '    "@types/react-dom": "^19.0.0",\n'
        '    "eslint": "^9.19.0",\n'
        '    "eslint-plugin-jsdoc": "^50.6.0",\n'
        '    "eslint-plugin-react-hooks": "^5.1.0",\n'
        '    "globals": "^15.14.0",\n'
        '    "prettier": "^3.4.0",\n'
        '    "typescript": "^5.7.0",\n'
        '    "typescript-eslint": "^8.22.0",\n'
        '    "vitest": "^3.0.0"\n'
        "  }\n"
        "}\n",
        encoding="utf-8",
    )

    (web_dir / "tsconfig.json").write_text(
        "{\n"
        '  "extends": "./tsconfig.base.json",\n'
        '  "include": ["src"]\n'
        "}\n",
        encoding="utf-8",
    )

    (src_dir / "App.tsx").write_text(
        "import type { ReactElement } from 'react';\n\n"
        "/** Props accepted by the root `App` banner component. */\n"
        "export interface AppProps {\n"
        "  readonly title?: string;\n"
        "}\n\n"
        "/** Renders the primary smoke-test application shell. */\n"
        "export function App({ title = 'Harness Web Smoke' }: AppProps): ReactElement {\n"
        "  return (\n"
        "    <main>\n"
        "      <h1>{title}</h1>\n"
        "    </main>\n"
        "  );\n"
        "}\n",
        encoding="utf-8",
    )

    (src_dir / "App.test.tsx").write_text(
        "import { describe, expect, it } from 'vitest';\n"
        "import { App } from './App';\n\n"
        "describe('App', () => {\n"
        "  it('creates a valid React element with default title', () => {\n"
        "    const element = App({});\n"
        "    expect(element).toBeTruthy();\n"
        "  });\n"
        "});\n",
        encoding="utf-8",
    )

    run_checked(["npm", "install", "--no-audit", "--no-fund"], cwd=web_dir)
    run_checked(["npx", "--no-install", "prettier", "--write", "."], cwd=web_dir)


def run_smoke_suite(options: SmokeOptions) -> int:
    """Scaffold the selected stacks inside `scratch/<name>` and run `--mode strict` checks."""
    if not any(
        (
            options.include_dart,
            options.include_firebase,
            options.include_react,
            options.include_python,
            options.include_go,
        )
    ):
        raise SandboxError("Nothing to smoke-test: at least one stack must remain enabled.")

    print(f"==> Initializing clean sandbox at scratch/{options.name}/ ...")
    sandbox_dir = create_sandbox_clone(options.name, force=True)
    simulate_post_kickoff_cleanup(sandbox_dir, f"smoke-{options.name}")

    enabled_plugins: list[str] = []
    if options.include_dart:
        print("==> Scaffolding Dart/Flutter Pub Workspace (apps/mobile + shared_models + api) ...")
        scaffold_dart_pub_workspace(sandbox_dir)
        enabled_plugins.append("dart-mcp")

    if options.include_firebase:
        print("==> Scaffolding Firebase Security Rules & Emulator test kit (firebase/) ...")
        scaffold_firebase_stack(sandbox_dir)
        enabled_plugins.append("firebase-mcp")

    if options.include_python:
        print("==> Scaffolding Python FastAPI Cloud Run service (services/py_api/) ...")
        scaffold_python_service(sandbox_dir)
        if "cloud-run-mcp" not in enabled_plugins:
            enabled_plugins.append("cloud-run-mcp")

    if options.include_go:
        print("==> Scaffolding Go Cloud Run service (services/go_api/) ...")
        scaffold_go_service(sandbox_dir)
        if "cloud-run-mcp" not in enabled_plugins:
            enabled_plugins.append("cloud-run-mcp")

    if options.include_react:
        print("==> Scaffolding React + strict TypeScript web client (apps/web/) ...")
        scaffold_react_app(sandbox_dir)

    if enabled_plugins:
        configure_script = (
            sandbox_dir / "_agents/skills/kickoff-new-project/scripts/configure_plugins.py"
        )
        run_checked(
            [sys.executable, str(configure_script), "--enable", *enabled_plugins],
            cwd=sandbox_dir,
        )

    run_checked(["git", "add", "."], cwd=sandbox_dir)
    run_checked(["git", "commit", "-m", "Scaffold smoke test workspace"], cwd=sandbox_dir)

    print(f"\n==> Running strict workspace verification inside scratch/{options.name}/ ...")
    verifier = sandbox_dir / "_agents/skills/verify-codebase/scripts/verify_workspace.py"
    completed = subprocess.run(
        [sys.executable, str(verifier), "--mode", "strict", "--root", str(sandbox_dir)],
        cwd=str(sandbox_dir),
        check=False,
    )

    rel_sandbox = f"scratch/{options.name}"
    print(f"\nSandbox kept on disk for inspection: {rel_sandbox}/")
    print(f"To remove when finished: python3 _agents/scripts/harness_sandbox.py clean {options.name}")
    return completed.returncode


def detect_sandbox_summary(sandbox_dir: Path) -> str:
    """Return a concise one-line description of stacks and git branch in `sandbox_dir`."""
    stacks: list[str] = []
    for folder in ("apps", "packages", "services", "agents"):
        parent = sandbox_dir / folder
        if parent.is_dir():
            children = sorted(p.name for p in parent.iterdir() if p.is_dir() and not p.name.startswith("."))
            if children:
                stacks.append(f"{folder}:[{','.join(children)}]")
    if (sandbox_dir / "firebase").is_dir():
        stacks.append("firebase")

    mode_label = (
        "uninitialized-template"
        if (sandbox_dir / "TEMPLATE_PLAN.md").is_file()
        else "initialized-project"
    )
    stack_str = ", ".join(stacks) if stacks else "zero-code"
    return f"{mode_label} ({stack_str})"


def handle_init(args: argparse.Namespace) -> int:
    """Execute the `init` subcommand."""
    sandbox_dir = create_sandbox_clone(args.name, force=bool(args.force))
    rel = sandbox_dir.relative_to(REPO_ROOT).as_posix()
    print(f"Initialized isolated harness sandbox at {rel}/")
    print("Next steps:")
    print(f"  1. Dogfood skills/prompts with Cwd={rel} (or open {rel}/ in an IDE window).")
    print(
        f"  2. Harvest _agents/ improvements back: "
        f"python3 _agents/scripts/harness_sandbox.py retro {args.name} --show-diffs"
    )
    print(f"  3. Delete when finished: python3 _agents/scripts/harness_sandbox.py clean {args.name}")
    return 0


def handle_smoke(args: argparse.Namespace) -> int:
    """Execute the `smoke` subcommand."""
    run_all = bool(args.all)
    options = SmokeOptions(
        name=args.name,
        include_dart=run_all or not bool(args.skip_dart),
        include_firebase=run_all or bool(args.firebase),
        include_react=run_all or bool(args.react),
        include_python=run_all or bool(args.python),
        include_go=run_all or bool(args.go),
    )
    return run_smoke_suite(options)


def handle_list(_args: argparse.Namespace) -> int:
    """Execute the `list` subcommand."""
    if not SCRATCH_ROOT.is_dir():
        print("No scratch/ sandboxes exist.")
        return 0
    sandboxes = sorted(
        p for p in SCRATCH_ROOT.iterdir() if p.is_dir() and not p.name.startswith(".")
    )
    if not sandboxes:
        print("No scratch/ sandboxes exist.")
        return 0

    print("Active scratch/ sandboxes:")
    for sb in sandboxes:
        print(f"  - scratch/{sb.name:<20} {detect_sandbox_summary(sb)}")
    return 0


def handle_retro(args: argparse.Namespace) -> int:
    """Execute the `retro` subcommand against `scratch/<name>`."""
    sandbox_dir = resolve_sandbox_dir(args.name)
    if not sandbox_dir.is_dir():
        raise SandboxError(f"Sandbox 'scratch/{args.name}' does not exist.")

    retro_script = REPO_ROOT / "_agents/skills/template-retro/scripts/harvest_template_diff.py"
    cmd = [
        sys.executable,
        str(retro_script),
        "--project",
        str(sandbox_dir),
        "--template-root",
        str(REPO_ROOT),
    ]
    if args.show_diffs:
        cmd.append("--show-diffs")
    if args.json:
        cmd.append("--json")

    completed = subprocess.run(cmd, cwd=str(REPO_ROOT), check=False)
    return completed.returncode


def handle_clean(args: argparse.Namespace) -> int:
    """Execute the `clean` subcommand safely via path-jailed `remove_tree_safely`."""
    if not args.all and not args.names:
        raise SandboxError("Specify one or more sandbox names to clean, or pass --all.")

    if not SCRATCH_ROOT.is_dir():
        print("scratch/ is already empty.")
        return 0

    targets: list[Path]
    if args.all:
        targets = sorted(
            p for p in SCRATCH_ROOT.iterdir() if p.is_dir() and not p.name.startswith(".")
        )
    else:
        targets = [resolve_sandbox_dir(name) for name in args.names]

    removed: list[str] = []
    for target in targets:
        if target.exists():
            remove_tree_safely(target)
            removed.append(f"scratch/{target.name}")

    if not removed:
        print("No matching scratch/ sandboxes found to remove.")
    else:
        print(f"Removed {len(removed)} sandbox(es): {', '.join(removed)}")
    return 0


def build_parser() -> argparse.ArgumentParser:
    """Construct the CLI parser for `harness_sandbox.py`."""
    parser = argparse.ArgumentParser(
        description="Manage gitignored scratch/ sandboxes and run polyglot harness smoke tests.",
    )
    subparsers = parser.add_subparsers(dest="command", required=True)

    init_p = subparsers.add_parser(
        "init",
        help="Clone the live harness working tree into an isolated git repo at scratch/<name>/.",
    )
    init_p.add_argument("name", help="Sandbox folder name under scratch/ (e.g., notes-trial).")
    init_p.add_argument(
        "--force",
        action="store_true",
        help="Overwrite scratch/<name>/ if it already exists.",
    )
    init_p.set_defaults(handler=handle_init)

    smoke_p = subparsers.add_parser(
        "smoke",
        help="Scaffold reference stacks in scratch/<name>/ and run verify_workspace.py --mode strict.",
    )
    smoke_p.add_argument(
        "--name",
        default="smoke",
        help="Sandbox name under scratch/ (default: smoke).",
    )
    smoke_p.add_argument(
        "--skip-dart",
        action="store_true",
        help="Skip the default Dart/Flutter Pub Workspace stack.",
    )
    smoke_p.add_argument(
        "--firebase",
        action="store_true",
        help="Include Firebase rules + @firebase/rules-unit-testing emulator check.",
    )
    smoke_p.add_argument(
        "--react",
        action="store_true",
        help="Include React + strict TypeScript + ESLint + Prettier + Vitest stack.",
    )
    smoke_p.add_argument(
        "--python",
        action="store_true",
        help="Include Python FastAPI + uv + Ruff + Pyright + Pytest Cloud Run stack.",
    )
    smoke_p.add_argument(
        "--go",
        action="store_true",
        help="Include Go net/http + gofmt + go vet/golangci-lint + go test -race stack.",
    )
    smoke_p.add_argument(
        "--all",
        action="store_true",
        help="Scaffold and strictly verify all local stacks (Dart/Flutter, Firebase, React, Python, Go).",
    )
    smoke_p.set_defaults(handler=handle_smoke)

    list_p = subparsers.add_parser("list", help="List active sandboxes inside scratch/.")
    list_p.set_defaults(handler=handle_list)

    retro_p = subparsers.add_parser(
        "retro",
        help="Run harvest_template_diff.py against scratch/<name> to inspect _agents/ changes.",
    )
    retro_p.add_argument("name", help="Sandbox name under scratch/.")
    retro_p.add_argument(
        "--show-diffs",
        action="store_true",
        help="Print unified diffs for modified _agents/ files.",
    )
    retro_p.add_argument("--json", action="store_true", help="Emit JSON report.")
    retro_p.set_defaults(handler=handle_retro)

    clean_p = subparsers.add_parser(
        "clean",
        help="Delete one or more scratch/<name>/ sandboxes without shell rm -rf.",
    )
    clean_p.add_argument("names", nargs="*", help="Sandbox name(s) under scratch/ to remove.")
    clean_p.add_argument("--all", action="store_true", help="Remove all sandboxes inside scratch/.")
    clean_p.set_defaults(handler=handle_clean)

    return parser


def main(argv: list[str] | None = None) -> int:
    """CLI entrypoint returning 0 on success or 1 on `SandboxError` / failed checks."""
    parser = build_parser()
    args = parser.parse_args(argv if argv is not None else sys.argv[1:])
    handler: Callable[[argparse.Namespace], int] = args.handler
    try:
        return handler(args)
    except SandboxError as exc:
        print(f"Sandbox error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
