#!/usr/bin/env python3
"""PreToolUse permission and safety guard for project-wide and per-agent policies.

Evaluates `run_command`, `write_to_file`, `replace_file_content`,
`multi_replace_file_content`, `view_file`, and `grep_search` tool invocations
against the declarative policy in `_agents/permissions.json`.

Key guarantees:
1. Secret files (`.env`, service-account keys, private keys) are hard-denied.
2. Permission policy files (`hooks.json`, `permissions.json`, `pre_tool_guard.py`)
   require explicit human confirmation (`force_ask`) before modification.
3. Gate 4 external/destructive commands (`git push`, cloud deploys, IAM/secrets,
   `rm -rf`) and Gate 3 merges into `main` always trigger `force_ask`.
4. Safe local inner-loop commands (formatters, linters, unit/widget/eval tests,
   local emulators, `_agents/` scripts, and authorized local git commits) are
   auto-approved (`allow`) across every segment of `&&` chains.
5. Per-agent path, command, and git-commit boundaries hard-deny (`deny`) out-of-scope
   actions when running as swarm subagents (including `Workspace: "share"` git
   worktrees resolving `.swarm/*/board.json` from the common repo root), prompt
   (`force_ask`) when running as an interactive 1-on-1 Main Agent, and always
   hard-deny mutations by read-only reviewer/scout personas.
"""

from __future__ import annotations

from dataclasses import dataclass
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from typing import Any

DECISION_RANK: dict[str, int] = {
    "allow": 1,
    "ask": 2,
    "force_ask": 3,
    "deny": 4,
}

WRITE_TOOLS: frozenset[str] = frozenset(
    {
        "write_to_file",
        "replace_file_content",
        "multi_replace_file_content",
    }
)
READ_TOOLS: frozenset[str] = frozenset({"view_file", "grep_search"})

SAFE_REDIRECTIONS: re.Pattern[str] = re.compile(
    r"(?:^|\s)(?:[12]?>\s*/dev/null|2>&1|1>&2|>&2)(?=\s|$)"
)
UNSAFE_SHELL_SYNTAX: re.Pattern[str] = re.compile(r"`|\$\(|[<>]")
ENV_ASSIGNMENT_PREFIX: re.Pattern[str] = re.compile(
    r"^(?:[A-Za-z_][A-Za-z0-9_]*=(?:\"[^\"]*\"|'[^']*'|[^\s;&|]+)\s+)+"
)
MUTATING_GIT_SUBCOMMAND: re.Pattern[str] = re.compile(
    r"^git\s+(add|commit|merge|rebase|cherry-pick|checkout\s+-b|switch\s+-c|checkout|switch|branch\s+-[dD]|tag|stash)\b"
)
GIT_BRANCH_SWITCH: re.Pattern[str] = re.compile(
    r"^git\s+(?:checkout|switch)\s+(?:(?:-[bcC]|--create)\s+)?([^\s]+)"
)
MAIN_MERGE_COMMAND: re.Pattern[str] = re.compile(r"^git\s+merge\b")


@dataclass(frozen=True)
class DecisionResult:
    """Represents a PreToolUse permission decision and optional explanation."""

    decision: str
    reason: str = ""
    permission_overrides: tuple[str, ...] = ()

    def to_payload(self) -> dict[str, Any]:
        """Serializes the decision to the Antigravity PreToolUse JSON schema."""
        payload: dict[str, Any] = {"decision": self.decision}
        if self.reason:
            payload["reason"] = self.reason
        if self.permission_overrides:
            payload["permissionOverrides"] = list(self.permission_overrides)
        return payload


def _quotes_balanced(text: str) -> bool:
    """Returns True when unescaped single and double quotes are balanced."""
    active_quote: str | None = None
    escaped = False
    for char in text:
        if escaped:
            escaped = False
            continue
        if char == "\\" and active_quote != "'":
            escaped = True
            continue
        if active_quote is not None:
            if char == active_quote:
                active_quote = None
            continue
        if char in {"'", '"'}:
            active_quote = char
    return active_quote is None


def _safe_command_override(command: str) -> str | None:
    """Formats a single `command(...)` override, truncating cleanly before parens."""
    cleaned = command.strip()
    if not cleaned or "\n" in cleaned:
        return None
    if "(" not in cleaned and ")" not in cleaned:
        return f"command({cleaned})"

    safe_tokens: list[str] = []
    for token in cleaned.split():
        if "(" in token or ")" in token:
            break
        safe_tokens.append(token)

    # Unwind trailing tokens if truncation broke inside a quoted argument.
    while safe_tokens and not _quotes_balanced(" ".join(safe_tokens)):
        safe_tokens.pop()

    if not safe_tokens:
        return None
    return f"command({' '.join(safe_tokens)})"


def build_command_permission_overrides(
    *,
    command_line: str,
    raw_segments: list[str],
    normalized_segments: list[str],
) -> tuple[str, ...]:
    """Builds deduplicated temporary `command(...)` overrides for allowed commands."""
    overrides: list[str] = []
    for candidate in (*normalized_segments, *raw_segments, command_line):
        override = _safe_command_override(candidate)
        if override and override not in overrides:
            overrides.append(override)
    return tuple(overrides)


@dataclass(frozen=True)
class AgentContext:
    """Resolved runtime identity and active swarm assignment for the caller."""

    agent_name: str
    is_subagent: bool
    workspace_mode: str | None
    owned_paths: tuple[str, ...]
    git_branch: str


def stricter_decision(first: DecisionResult, second: DecisionResult) -> DecisionResult:
    """Returns whichever `DecisionResult` has higher security precedence."""
    if DECISION_RANK.get(second.decision, 2) > DECISION_RANK.get(first.decision, 2):
        return second
    return first


def glob_to_regex(glob_pattern: str) -> re.Pattern[str]:
    """Compiles a workspace-relative POSIX glob (`**`, `*`, `?`) into a regex.

    Args:
        glob_pattern: POSIX-style glob string (e.g., `apps/*/test/**` or `**/.env`).

    Returns:
        Anchored compiled regular expression matching normalized relative paths.
    """
    normalized = glob_pattern.strip("/")
    if normalized == "**":
        return re.compile(r"^.*$")

    parts: list[str] = ["^"]
    idx = 0
    length = len(normalized)
    while idx < length:
        if normalized.startswith("**/", idx):
            parts.append("(?:.+/)?")
            idx += 3
            continue
        if normalized.startswith("/**", idx) and idx + 3 == length:
            parts.append("(?:/.*)?")
            idx += 3
            continue
        if normalized.startswith("**", idx):
            parts.append(".*")
            idx += 2
            continue
        char = normalized[idx]
        if char == "*":
            parts.append("[^/]*")
        elif char == "?":
            parts.append("[^/]")
        else:
            parts.append(re.escape(char))
        idx += 1

    parts.append("$")
    return re.compile("".join(parts))


def matches_any_glob(relative_posix_path: str, globs: list[str]) -> bool:
    """Returns True if `relative_posix_path` matches at least one glob pattern."""
    clean_path = relative_posix_path.strip("/")
    return any(glob_to_regex(pattern).match(clean_path) is not None for pattern in globs)


def load_permissions_config() -> dict[str, Any]:
    """Loads `_agents/permissions.json` relative to this script's location."""
    config_path = Path(__file__).resolve().parents[1] / "permissions.json"
    return json.loads(config_path.read_text(encoding="utf-8"))


def resolve_git_dir(workspace_root: Path) -> Path | None:
    """Resolves the `.git` metadata directory for a repo or linked git worktree."""
    dot_git = workspace_root / ".git"
    if dot_git.is_dir():
        return dot_git
    if dot_git.is_file():
        content = dot_git.read_text(encoding="utf-8", errors="ignore").strip()
        if content.startswith("gitdir:"):
            raw_gitdir = content.removeprefix("gitdir:").strip()
            candidate = Path(raw_gitdir)
            if not candidate.is_absolute():
                candidate = (workspace_root / candidate).resolve()
            return candidate
    return None


def resolve_common_git_repo_root(workspace_root: Path) -> Path | None:
    """Resolves the parent repository root when `workspace_root` is a git worktree.

    In `Workspace: "share"` subagent runs, gitignored `.swarm/*/board.json` lives
    in the parent repository rather than inside the worktree checkout.
    """
    dot_git = workspace_root / ".git"
    if not dot_git.is_file():
        return None
    gitdir = resolve_git_dir(workspace_root)
    if gitdir is None:
        return None

    commondir_file = gitdir / "commondir"
    if commondir_file.is_file():
        raw_common = commondir_file.read_text(encoding="utf-8", errors="ignore").strip()
        common_git = (gitdir / raw_common).resolve()
        if common_git.name == ".git":
            return common_git.parent

    if gitdir.parent.name == "worktrees" and gitdir.parent.parent.name == ".git":
        return gitdir.parent.parent.parent
    return None


def detect_git_branch(workspace_root: Path) -> str:
    """Detects the active git branch name in `workspace_root`, or empty string."""
    env_branch = os.environ.get("HARNESS_GIT_BRANCH")
    if env_branch is not None:
        return env_branch.strip()

    gitdir = resolve_git_dir(workspace_root)
    if gitdir is not None:
        head_file = gitdir / "HEAD"
        if head_file.is_file():
            content = head_file.read_text(encoding="utf-8", errors="ignore").strip()
            if content.startswith("ref: refs/heads/"):
                return content.removeprefix("ref: refs/heads/").strip()

    try:
        proc = subprocess.run(
            ["git", "rev-parse", "--abbrev-ref", "HEAD"],
            cwd=str(workspace_root),
            capture_output=True,
            text=True,
            timeout=1.0,
            check=False,
        )
    except OSError:
        return ""
    return proc.stdout.strip() if proc.returncode == 0 else ""


def find_swarm_board_task(
    *,
    workspace_root: Path,
    conversation_id: str,
) -> tuple[str, str | None, tuple[str, ...]] | None:
    """Looks up an active subagent task in `.swarm/*/board.json` by `conversationId`.

    Searches both `workspace_root` and, for `Workspace: "share"` git worktrees,
    the common parent repository root where gitignored `.swarm/` state resides.

    Args:
        workspace_root: Root directory of the active workspace or worktree.
        conversation_id: Current conversation UUID from the hook payload.

    Returns:
        Tuple of `(agent_type, workspace_mode, owned_paths)` if found, else None.
    """
    if not conversation_id:
        return None

    candidate_roots: list[Path] = [workspace_root]
    common_root = resolve_common_git_repo_root(workspace_root)
    if common_root is not None and common_root.resolve() != workspace_root.resolve():
        candidate_roots.append(common_root)

    for root in candidate_roots:
        swarm_dir = root / ".swarm"
        if not swarm_dir.is_dir():
            continue
        for board_file in sorted(swarm_dir.glob("*/board.json"), reverse=True):
            try:
                board = json.loads(board_file.read_text(encoding="utf-8"))
            except (OSError, json.JSONDecodeError):
                continue
            for task in board.get("tasks") or []:
                if task.get("conversationId") == conversation_id:
                    agent_type = str(task.get("agentType") or "default")
                    workspace_mode = task.get("workspaceMode")
                    owned_raw = [str(p) for p in (task.get("ownedPaths") or []) if p]
                    return agent_type, workspace_mode, tuple(owned_raw)
    return None


def resolve_agent_context(
    *,
    payload: dict[str, Any],
    workspace_root: Path,
) -> AgentContext:
    """Determines the active persona, swarm/solo mode, owned paths, and git branch."""
    git_branch = detect_git_branch(workspace_root)

    env_agent = os.environ.get("HARNESS_AGENT_NAME")
    if env_agent:
        is_sub = os.environ.get("HARNESS_IS_SUBAGENT", "").lower() in {"1", "true", "yes"}
        ws_mode = os.environ.get("HARNESS_WORKSPACE_MODE") or None
        raw_owned = os.environ.get("HARNESS_OWNED_PATHS", "")
        owned = tuple(p.strip() for p in raw_owned.split(",") if p.strip())
        return AgentContext(
            agent_name=env_agent.strip(),
            is_subagent=is_sub,
            workspace_mode=ws_mode,
            owned_paths=owned,
            git_branch=git_branch,
        )

    conversation_id = str(payload.get("conversationId") or "")
    board_hit = find_swarm_board_task(
        workspace_root=workspace_root,
        conversation_id=conversation_id,
    )
    if board_hit is not None:
        agent_type, workspace_mode, owned_paths = board_hit
        return AgentContext(
            agent_name=agent_type,
            is_subagent=True,
            workspace_mode=workspace_mode,
            owned_paths=owned_paths,
            git_branch=git_branch,
        )

    return AgentContext(
        agent_name="default",
        is_subagent=False,
        workspace_mode=None,
        owned_paths=(),
        git_branch=git_branch,
    )


def relative_to_any_root(target_path: Path, roots: list[Path]) -> str | None:
    """Returns POSIX path relative to the first matching root, or None if external."""
    resolved = target_path.resolve(strict=False)
    for root in roots:
        resolved_root = root.resolve(strict=False)
        try:
            return resolved.relative_to(resolved_root).as_posix()
        except ValueError:
            continue
    return None


def violation_decision(
    *,
    config: dict[str, Any],
    agent_policy: dict[str, Any],
    context: AgentContext,
    reason: str,
) -> DecisionResult:
    """Selects `deny` vs `force_ask` when a persona steps outside its role scope."""
    if bool(agent_policy.get("alwaysEnforceDeny")) or context.is_subagent:
        mode = str(config.get("subagentViolationMode") or "deny")
        return DecisionResult(decision=mode, reason=reason)
    mode = str(config.get("soloAgentViolationMode") or "force_ask")
    return DecisionResult(
        decision=mode,
        reason=f"{reason} (Interactive Main Agent override requires approval.)",
    )


def evaluate_file_tool(
    *,
    tool_name: str,
    args: dict[str, Any],
    config: dict[str, Any],
    context: AgentContext,
    workspace_roots: list[Path],
    artifact_dir: Path | None,
) -> DecisionResult:
    """Evaluates `view_file`, `grep_search`, and file-mutation tools against policy."""
    raw_target = str(
        args.get("TargetFile")
        or args.get("AbsolutePath")
        or args.get("SearchPath")
        or ""
    ).strip()
    if not raw_target:
        return DecisionResult(decision="ask")

    target_path = Path(raw_target).expanduser()
    rel_workspace = relative_to_any_root(target_path, workspace_roots)
    check_path = rel_workspace if rel_workspace is not None else target_path.name

    protected = (config.get("projectWide") or {}).get("protectedFiles") or {}
    safe_globs = list(protected.get("safeExceptionGlobs") or [])
    deny_globs = list(protected.get("denyReadAndWriteGlobs") or [])

    if not matches_any_glob(check_path, safe_globs) and matches_any_glob(check_path, deny_globs):
        return DecisionResult(
            decision="deny",
            reason=f"Access to secret or credential file '{check_path}' is blocked by _agents/permissions.json.",
        )

    if artifact_dir is not None and relative_to_any_root(target_path, [artifact_dir]) is not None:
        return DecisionResult(decision="allow")

    # Preserve native cross-workspace permission prompts for external directories.
    if rel_workspace is None:
        return DecisionResult(decision="ask")

    if tool_name not in WRITE_TOOLS:
        return DecisionResult(decision="allow")

    force_ask_globs = list(protected.get("forceAskWriteGlobs") or [])
    if matches_any_glob(rel_workspace, force_ask_globs):
        return DecisionResult(
            decision="force_ask",
            reason=f"Modifying permission/hook policy file '{rel_workspace}' requires explicit human confirmation.",
        )

    agent_policy = (config.get("agents") or {}).get(context.agent_name)
    if agent_policy is None:
        if context.owned_paths:
            narrowed = [f"{p.strip('/')}/**" for p in context.owned_paths] + ["docs/specs/**"]
            if not matches_any_glob(rel_workspace, narrowed):
                return DecisionResult(
                    decision="deny",
                    reason=f"Write to '{rel_workspace}' is outside swarm task ownedPaths {list(context.owned_paths)}.",
                )
        return DecisionResult(decision="allow")

    peer_hint = str(agent_policy.get("peerHint") or "")
    if not bool(agent_policy.get("allowFileWrite")):
        return violation_decision(
            config=config,
            agent_policy=agent_policy,
            context=context,
            reason=f"[{context.agent_name}] File writes ('{rel_workspace}') are disabled for this persona. {peer_hint}".strip(),
        )

    if context.owned_paths:
        effective_globs = [f"{p.strip('/')}/**" for p in context.owned_paths] + ["docs/specs/**"]
    else:
        effective_globs = list(agent_policy.get("writablePathGlobs") or [])

    if matches_any_glob(rel_workspace, effective_globs):
        return DecisionResult(decision="allow")

    return violation_decision(
        config=config,
        agent_policy=agent_policy,
        context=context,
        reason=(
            f"[{context.agent_name}] Write to '{rel_workspace}' is outside owned paths "
            f"{effective_globs}. {peer_hint}"
        ).strip(),
    )


def split_shell_segments(command_line: str) -> list[str]:
    """Splits a shell command across top-level `&&`, `||`, `;`, `|`, and newlines."""
    segments: list[str] = []
    current: list[str] = []
    quote_char: str | None = None
    escaped = False
    idx = 0
    length = len(command_line)

    while idx < length:
        char = command_line[idx]
        if escaped:
            current.append(char)
            escaped = False
            idx += 1
            continue
        if char == "\\":
            current.append(char)
            escaped = True
            idx += 1
            continue
        if quote_char is not None:
            current.append(char)
            if char == quote_char:
                quote_char = None
            idx += 1
            continue
        if char in {"'", '"'}:
            quote_char = char
            current.append(char)
            idx += 1
            continue
        if command_line.startswith("&&", idx) or command_line.startswith("||", idx):
            seg = "".join(current).strip()
            if seg:
                segments.append(seg)
            current = []
            idx += 2
            continue
        if char in {";", "|", "\n"}:
            seg = "".join(current).strip()
            if seg:
                segments.append(seg)
            current = []
            idx += 1
            continue
        current.append(char)
        idx += 1

    tail = "".join(current).strip()
    if tail:
        segments.append(tail)
    return segments


def normalize_segment(segment: str) -> str:
    """Strips safe `/dev/null` redirections and leading `VAR=val` assignments."""
    without_safe_redirs = SAFE_REDIRECTIONS.sub(" ", segment).strip()
    return ENV_ASSIGNMENT_PREFIX.sub("", without_safe_redirs).strip()


def check_agent_segment_scope(
    *,
    normalized_segment: str,
    config: dict[str, Any],
    agent_policy: dict[str, Any],
    context: AgentContext,
) -> DecisionResult | None:
    """Checks per-agent command profile and git commit authority for one segment."""
    peer_hint = str(agent_policy.get("peerHint") or "")
    git_match = MUTATING_GIT_SUBCOMMAND.match(normalized_segment)
    if git_match is not None:
        subcmd = git_match.group(1)
        commit_mode = str(agent_policy.get("gitCommitMode") or "never")
        if commit_mode == "never":
            return violation_decision(
                config=config,
                agent_policy=agent_policy,
                context=context,
                reason=f"[{context.agent_name}] Git mutation ('git {subcmd}') is not permitted for this persona. {peer_hint}".strip(),
            )
        if commit_mode == "swarm_branch_only":
            if subcmd.startswith(("merge", "rebase", "branch")):
                return violation_decision(
                    config=config,
                    agent_policy=agent_policy,
                    context=context,
                    reason=(
                        f"[{context.agent_name}] Branch integration ('git {subcmd}') belongs to "
                        "tech-lead-orchestrator."
                    ),
                )
            on_swarm_branch = (
                context.git_branch.startswith("swarm/")
                or context.workspace_mode == "share"
            )
            if subcmd.startswith(("checkout", "switch")):
                switch_match = GIT_BRANCH_SWITCH.match(normalized_segment)
                target_branch = switch_match.group(1) if switch_match else ""
                if not on_swarm_branch or not target_branch.startswith("swarm/"):
                    return violation_decision(
                        config=config,
                        agent_policy=agent_policy,
                        context=context,
                        reason=(
                            f"[{context.agent_name}] Builders may only create or switch to "
                            "'swarm/*' branches inside an isolated 'share' worktree "
                            f"(mode='{context.workspace_mode or 'solo'}', "
                            f"requested='{target_branch or 'unknown'}')."
                        ),
                    )
            if subcmd in {"add", "commit"} and not on_swarm_branch:
                return violation_decision(
                    config=config,
                    agent_policy=agent_policy,
                    context=context,
                    reason=(
                        f"[{context.agent_name}] Git stage/commit is disabled outside isolated "
                        f"'swarm/*' worktree branches (active branch: '{context.git_branch or 'unknown'}'). "
                        "Leave verified edits unstaged for tech-lead-orchestrator."
                    ),
                )

    profile_name = str(agent_policy.get("commandProfile") or "all")
    profile_patterns = list((config.get("commandProfiles") or {}).get(profile_name) or [])
    if "*" in profile_patterns:
        return None
    commands_cfg = (config.get("projectWide") or {}).get("commands") or {}
    shared_safe_patterns = [
        str(pat) for pat in (commands_cfg.get("safeReadOnlyShellPatterns") or [])
    ]
    effective_patterns = (
        profile_patterns + shared_safe_patterns if profile_patterns else []
    )
    if any(re.search(pat, normalized_segment) for pat in effective_patterns):
        return None

    return violation_decision(
        config=config,
        agent_policy=agent_policy,
        context=context,
        reason=(
            f"[{context.agent_name}] Command '{normalized_segment[:80]}' is outside "
            f"the '{profile_name}' command profile. {peer_hint}"
        ).strip(),
    )


def evaluate_project_wide_segment(
    *,
    normalized_segment: str,
    commands_cfg: dict[str, Any],
    git_branch: str,
    default_decision: str,
) -> DecisionResult:
    """Evaluates one normalized shell segment against project-wide command tiers."""
    if MAIN_MERGE_COMMAND.match(normalized_segment) and git_branch in {"main", "master"}:
        return DecisionResult(
            decision="force_ask",
            reason="Merging into 'main' requires explicit pre-merge human approval (Gate 3).",
        )

    for rule in commands_cfg.get("denyPatterns") or []:
        if re.search(str(rule["pattern"]), normalized_segment):
            return DecisionResult(decision="deny", reason=str(rule.get("reason") or ""))

    for rule in commands_cfg.get("forceAskPatterns") or []:
        if re.search(str(rule["pattern"]), normalized_segment):
            return DecisionResult(decision="force_ask", reason=str(rule.get("reason") or ""))

    for rule in commands_cfg.get("askPatterns") or []:
        if re.search(str(rule["pattern"]), normalized_segment):
            return DecisionResult(decision="ask", reason=str(rule.get("reason") or ""))

    allow_patterns = list(commands_cfg.get("safeReadOnlyShellPatterns") or []) + list(
        commands_cfg.get("allowPatterns") or []
    )
    for pattern in allow_patterns:
        if re.search(str(pattern), normalized_segment):
            return DecisionResult(decision="allow")

    return DecisionResult(decision=default_decision)


def evaluate_run_command(
    *,
    args: dict[str, Any],
    config: dict[str, Any],
    context: AgentContext,
    workspace_roots: list[Path],
    artifact_dir: Path | None,
) -> DecisionResult:
    """Evaluates `run_command` calls across both per-agent and project-wide policies."""
    command_line = str(args.get("CommandLine") or "").strip()
    if not command_line:
        return DecisionResult(decision="ask")

    project_wide = config.get("projectWide") or {}
    commands_cfg = project_wide.get("commands") or {}
    default_decision = str(project_wide.get("defaultCommandDecision") or "ask")
    agent_policy = (config.get("agents") or {}).get(context.agent_name)

    if agent_policy is not None and not bool(agent_policy.get("allowCommands")):
        return violation_decision(
            config=config,
            agent_policy=agent_policy,
            context=context,
            reason=f"[{context.agent_name}] Shell execution is disabled for this read-only persona.",
        )

    # Check whole-command deny rules first (e.g., `curl ... | sh` spans a pipe).
    for rule in commands_cfg.get("denyPatterns") or []:
        if re.search(str(rule["pattern"]), command_line):
            return DecisionResult(decision="deny", reason=str(rule.get("reason") or ""))

    if re.search(r"(?:hooks\.json|permissions\.json|pre_tool_guard\.py)", command_line) and re.search(
        r"(?:>|tee\b|cp\b|mv\b|rm\b|sed\s+-i)", command_line
    ):
        return DecisionResult(
            decision="force_ask",
            reason="Mutating permission/hook policy files via shell requires explicit human confirmation.",
        )

    whole_force_ask: DecisionResult | None = None
    for rule in commands_cfg.get("forceAskPatterns") or []:
        if re.search(str(rule["pattern"]), command_line):
            whole_force_ask = DecisionResult(
                decision="force_ask",
                reason=str(rule.get("reason") or ""),
            )
            break

    segments = split_shell_segments(command_line)
    if not segments:
        return whole_force_ask or DecisionResult(decision=default_decision)

    combined = whole_force_ask or DecisionResult(decision="allow")

    raw_cwd = str(args.get("Cwd") or "").strip()
    if raw_cwd:
        cwd_path = Path(raw_cwd).expanduser()
        allowed_roots = list(workspace_roots) + ([artifact_dir] if artifact_dir else [])
        if relative_to_any_root(cwd_path, allowed_roots) is None:
            combined = stricter_decision(
                combined,
                DecisionResult(
                    decision="ask",
                    reason="Command Cwd is outside the active workspace.",
                ),
            )

    raw_segments_used: list[str] = []
    normalized_segments: list[str] = []
    for raw_seg in segments:
        scrubbed_redirs = SAFE_REDIRECTIONS.sub(" ", raw_seg)
        if UNSAFE_SHELL_SYNTAX.search(scrubbed_redirs):
            if agent_policy is not None and str(agent_policy.get("commandProfile")) == "read_only_audit":
                return DecisionResult(
                    decision="deny",
                    reason=f"[{context.agent_name}] Subshells and file redirections are blocked in read-only audit mode.",
                )
            combined = stricter_decision(
                combined,
                DecisionResult(
                    decision="ask",
                    reason="Shell redirection or subshell substitution requires review.",
                ),
            )

        normalized = normalize_segment(raw_seg)
        if not normalized:
            continue
        raw_segments_used.append(raw_seg.strip())
        normalized_segments.append(normalized)

        if agent_policy is not None:
            agent_violation = check_agent_segment_scope(
                normalized_segment=normalized,
                config=config,
                agent_policy=agent_policy,
                context=context,
            )
            if agent_violation is not None:
                combined = stricter_decision(combined, agent_violation)

        seg_decision = evaluate_project_wide_segment(
            normalized_segment=normalized,
            commands_cfg=commands_cfg,
            git_branch=context.git_branch,
            default_decision=default_decision,
        )
        combined = stricter_decision(combined, seg_decision)

    if combined.decision == "allow":
        return DecisionResult(
            decision="allow",
            reason=combined.reason,
            permission_overrides=build_command_permission_overrides(
                command_line=command_line,
                raw_segments=raw_segments_used,
                normalized_segments=normalized_segments,
            ),
        )

    return combined


def evaluate_hook_payload(payload: dict[str, Any]) -> DecisionResult:
    """Evaluates a complete Antigravity PreToolUse stdin JSON payload."""
    config = load_permissions_config()
    default_repo_root = Path(__file__).resolve().parents[2]

    raw_workspaces = [str(p) for p in (payload.get("workspacePaths") or []) if p]
    workspace_roots = (
        [Path(p).expanduser() for p in raw_workspaces]
        if raw_workspaces
        else [default_repo_root]
    )
    primary_root = workspace_roots[0]

    artifact_raw = str(payload.get("artifactDirectoryPath") or "").strip()
    artifact_dir = Path(artifact_raw).expanduser() if artifact_raw else None

    tool_call = payload.get("toolCall") or {}
    tool_name = str(tool_call.get("name") or "").strip()
    args = tool_call.get("args") or {}

    context = resolve_agent_context(
        payload=payload,
        workspace_root=primary_root,
    )

    if tool_name == "run_command":
        return evaluate_run_command(
            args=args,
            config=config,
            context=context,
            workspace_roots=workspace_roots,
            artifact_dir=artifact_dir,
        )

    if tool_name in WRITE_TOOLS or tool_name in READ_TOOLS:
        return evaluate_file_tool(
            tool_name=tool_name,
            args=args,
            config=config,
            context=context,
            workspace_roots=workspace_roots,
            artifact_dir=artifact_dir,
        )

    return DecisionResult(decision="ask")


def main() -> None:
    """Reads PreToolUse hook JSON from stdin and writes decision JSON to stdout."""
    raw_input = sys.stdin.read().strip()
    if not raw_input:
        print(json.dumps({"decision": "ask"}))
        return

    try:
        payload = json.loads(raw_input)
    except json.JSONDecodeError:
        print(json.dumps({"decision": "ask"}))
        return

    result = evaluate_hook_payload(payload)
    print(json.dumps(result.to_payload()))


if __name__ == "__main__":
    main()
