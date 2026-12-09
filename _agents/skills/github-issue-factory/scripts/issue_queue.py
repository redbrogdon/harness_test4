#!/usr/bin/env python3
"""Deterministic GitHub Issue & PR queue manager for `github-issue-factory`.

Handles:
1. Optional GitHub App installation token minting (`GITHUB_APP_CLIENT_ID` or
   `GITHUB_APP_ID` + `GITHUB_APP_PRIVATE_KEY_PATH` / `GITHUB_APP_PRIVATE_KEY`)
   using stdlib + `openssl` RS256 signing, with seamless fallback to `gh auth`.
2. Prompt-injection trust firewall filtering untrusted public issues and
   comments in Python BEFORE any untrusted text reaches an LLM context.
3. Idempotent `agent:*` label state machine (`bootstrap-labels`, `scan`,
   `transition`, `push-branch`, `open-pr`, `reply-pr`, `auth-check`).

Security invariants:
- Never prints or logs private keys or minted GitHub installation tokens.
- Never pushes to `main`/`master`, never force-pushes, and never merges PRs.
"""

from __future__ import annotations

import argparse
import base64
from dataclasses import dataclass
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile
import time
from typing import Any
from urllib import error as urllib_error
from urllib import request as urllib_request

TRUSTED_ASSOCIATIONS: frozenset[str] = frozenset({"OWNER", "MEMBER", "COLLABORATOR"})
OPT_IN_LABELS: frozenset[str] = frozenset(
    {"agent:ready", "agent:approved", "agent:auto"}
)
MUTUALLY_EXCLUSIVE_STATE_LABELS: tuple[str, ...] = (
    "agent:ready",
    "agent:needs-info",
    "agent:spec-review",
    "agent:approved",
    "agent:in-progress",
    "agent:pr-open",
    "agent:blocked",
)
LABEL_SPECS: tuple[tuple[str, str, str], ...] = (
    ("agent:ready", "0E8A16", "Maintainer opt-in: eligible for agent triage"),
    ("agent:auto", "1D76DB", "Maintainer opt-in: skip Gate 2 and run to PR"),
    ("agent:needs-info", "FBCA04", "Agent posted clarifying questions on issue"),
    ("agent:spec-review", "5319E7", "Phase 1 spec posted; awaiting Gate 2 approval"),
    ("agent:approved", "0E8A16", "Gate 2 approved; ready for Phase 2-3 build"),
    ("agent:in-progress", "0052CC", "Actively claimed by an agent worker"),
    ("agent:pr-open", "006B75", "Verified Pull Request open for human merge"),
    ("agent:blocked", "D93F0B", "Agent hit blocker or 3-iteration cap; needs human"),
)
STATE_TO_LABEL: dict[str, str] = {
    "ready": "agent:ready",
    "needs-info": "agent:needs-info",
    "spec-review": "agent:spec-review",
    "approved": "agent:approved",
    "in-progress": "agent:in-progress",
    "pr-open": "agent:pr-open",
    "blocked": "agent:blocked",
}

AGENT_MARKER_RE: re.Pattern[str] = re.compile(r"<!--\s*harness-agent:([^>]+?)\s*-->")
APPROVE_COMMAND_RE: re.Pattern[str] = re.compile(r"(?im)(?:^|\s)/approve\b")
SAFE_ISSUE_BRANCH_RE: re.Pattern[str] = re.compile(
    r"^(?:feat|fix)/issue-([0-9]+)-[a-z0-9][a-z0-9-]*$"
)
GITHUB_REPO_URL_RE: re.Pattern[str] = re.compile(
    r"github\.com[:/]([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+?)(?:\.git)?$"
)


class QueueError(RuntimeError):
    """Raised on actionable GitHub CLI, App auth, or validation failures."""


@dataclass(frozen=True)
class GitHubAppConfig:
    """Validated GitHub App environment or local config settings."""

    issuer: str
    private_key_path: Path | None
    private_key_pem: str | None
    installation_id: str | None
    source: str = "env"


@dataclass(frozen=True)
class AuthSession:
    """Resolved GitHub CLI / Git authentication context (token stays in memory)."""

    mode: str
    repo: str
    token: str | None
    installation_id: str | None = None
    app_slug: str | None = None
    config_source: str = "gh-cli"


DEFAULT_GITHUB_APP_CONFIG_PATH: Path = (
    Path.home() / ".config" / "harness" / "github-app.json"
)


def _b64url(data: bytes) -> str:
    """Base64url-encode bytes without padding per RFC 7515."""
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def slugify(text: str, *, max_len: int = 40) -> str:
    """Convert an issue title into a lowercase hyphenated branch/spec slug."""
    cleaned = re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")
    cleaned = re.sub(r"-{2,}", "-", cleaned)
    if not cleaned:
        return "work"
    return cleaned[:max_len].rstrip("-") or "work"


def parse_iso_timestamp(raw: str | None) -> datetime | None:
    """Parse an ISO-8601 UTC timestamp returned by GitHub CLI/API."""
    if not raw:
        return None
    normalized = raw.strip().replace("Z", "+00:00")
    try:
        parsed = datetime.fromisoformat(normalized)
    except ValueError:
        return None
    return parsed if parsed.tzinfo is not None else parsed.replace(tzinfo=timezone.utc)


def _load_github_app_config_file(config_path: Path) -> GitHubAppConfig | None:
    """Load GitHub App settings from a local JSON file outside the workspace."""
    if not config_path.is_file():
        return None
    try:
        parsed = json.loads(config_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise QueueError(
            f"Failed to read GitHub App config {config_path}: {exc}"
        ) from exc
    if not isinstance(parsed, dict):
        raise QueueError(f"GitHub App config {config_path} must be a JSON object.")

    issuer = str(parsed.get("clientId") or parsed.get("appId") or "").strip()
    key_path_raw = str(parsed.get("privateKeyPath") or "").strip()
    installation_id = str(parsed.get("installationId") or "").strip() or None
    if not issuer:
        raise QueueError(
            f"GitHub App config {config_path} must define 'clientId' or 'appId'."
        )
    if not key_path_raw:
        raise QueueError(
            f"GitHub App config {config_path} must define 'privateKeyPath'."
        )

    candidate = Path(key_path_raw).expanduser()
    key_path = (
        candidate.resolve()
        if candidate.is_absolute()
        else (config_path.parent / candidate).resolve()
    )
    if not key_path.is_file():
        raise QueueError(
            f"privateKeyPath in {config_path} does not exist: {key_path}"
        )

    return GitHubAppConfig(
        issuer=issuer,
        private_key_path=key_path,
        private_key_pem=None,
        installation_id=installation_id,
        source="file",
    )


def load_github_app_config(
    env: dict[str, str] | None = None,
    *,
    default_config_path: Path | None = None,
) -> GitHubAppConfig | None:
    """Load GitHub App credentials from env vars or `~/.config/harness/github-app.json`.

    Precedence:
    1. Environment variables (`GITHUB_APP_CLIENT_ID` / `GITHUB_APP_ID` paired
       with `GITHUB_APP_PRIVATE_KEY_PATH` or `GITHUB_APP_PRIVATE_KEY`).
    2. Local JSON config at `GITHUB_APP_CONFIG_PATH` or
       `~/.config/harness/github-app.json` (stored outside any git repo).
    3. `None` (caller falls back to local `gh auth`).
    """
    source = env if env is not None else os.environ
    issuer = (
        source.get("GITHUB_APP_CLIENT_ID", "").strip()
        or source.get("GITHUB_APP_ID", "").strip()
    )
    key_path_raw = source.get("GITHUB_APP_PRIVATE_KEY_PATH", "").strip()
    key_pem_raw = source.get("GITHUB_APP_PRIVATE_KEY", "").strip()
    installation_id = source.get("GITHUB_APP_INSTALLATION_ID", "").strip() or None

    if not issuer and not key_path_raw and not key_pem_raw:
        override_path = source.get("GITHUB_APP_CONFIG_PATH", "").strip()
        if override_path:
            cfg_path = Path(override_path).expanduser().resolve()
            if not cfg_path.is_file():
                raise QueueError(f"GITHUB_APP_CONFIG_PATH does not exist: {cfg_path}")
            return _load_github_app_config_file(cfg_path)
        fallback_path = (
            default_config_path
            if default_config_path is not None
            else DEFAULT_GITHUB_APP_CONFIG_PATH
        )
        return _load_github_app_config_file(fallback_path)

    if not issuer:
        raise QueueError(
            "GitHub App private key is set, but neither GITHUB_APP_CLIENT_ID nor "
            "GITHUB_APP_ID is configured."
        )
    if not key_path_raw and not key_pem_raw:
        raise QueueError(
            "GITHUB_APP_ID / GITHUB_APP_CLIENT_ID is set, but neither "
            "GITHUB_APP_PRIVATE_KEY_PATH nor GITHUB_APP_PRIVATE_KEY is configured."
        )

    key_path: Path | None = None
    if key_path_raw:
        key_path = Path(key_path_raw).expanduser().resolve()
        if not key_path.is_file():
            raise QueueError(
                f"GITHUB_APP_PRIVATE_KEY_PATH does not exist: {key_path}"
            )

    return GitHubAppConfig(
        issuer=issuer,
        private_key_path=key_path,
        private_key_pem=key_pem_raw or None,
        installation_id=installation_id,
        source="env",
    )


def build_github_app_jwt(
    config: GitHubAppConfig,
    *,
    now_epoch: int | None = None,
) -> str:
    """Mint a 10-minute RS256 GitHub App JWT using local `openssl` (stdlib only)."""
    now = int(time.time()) if now_epoch is None else now_epoch
    header = {"alg": "RS256", "typ": "JWT"}
    payload = {"iat": now - 60, "exp": now + 540, "iss": config.issuer}
    signing_input = (
        f"{_b64url(json.dumps(header, separators=(',', ':')).encode('utf-8'))}."
        f"{_b64url(json.dumps(payload, separators=(',', ':')).encode('utf-8'))}"
    ).encode("ascii")

    temp_key: Path | None = None
    try:
        if config.private_key_path is not None:
            pem_file = config.private_key_path
        else:
            fd, raw_path = tempfile.mkstemp(prefix="harness-app-", suffix=".pem")
            os.chmod(raw_path, stat.S_IRUSR | stat.S_IWUSR)
            with os.fdopen(fd, "w", encoding="utf-8") as handle:
                handle.write(config.private_key_pem or "")
            temp_key = Path(raw_path)
            pem_file = temp_key

        proc = subprocess.run(
            ["openssl", "dgst", "-sha256", "-sign", str(pem_file)],
            input=signing_input,
            capture_output=True,
            check=False,
        )
        if proc.returncode != 0 or not proc.stdout:
            raise QueueError(
                "Failed to sign GitHub App JWT via openssl (verify PEM key format)."
            )
        signature = _b64url(proc.stdout)
        return f"{signing_input.decode('ascii')}.{signature}"
    finally:
        if temp_key is not None and temp_key.exists():
            temp_key.unlink()


def github_api_json(
    *,
    method: str,
    url: str,
    bearer_token: str,
    body: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Perform a JSON HTTPS call against the GitHub REST API without logging tokens."""
    data = json.dumps(body).encode("utf-8") if body is not None else None
    req = urllib_request.Request(
        url=url,
        data=data,
        method=method,
        headers={
            "Accept": "application/vnd.github+json",
            "Authorization": f"Bearer {bearer_token}",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "harness-github-issue-factory",
            **({"Content-Type": "application/json"} if data is not None else {}),
        },
    )
    try:
        with urllib_request.urlopen(req, timeout=15) as resp:
            raw = resp.read().decode("utf-8")
            parsed = json.loads(raw) if raw else {}
            if not isinstance(parsed, dict):
                raise QueueError(f"Unexpected non-object response from GitHub API: {url}")
            return parsed
    except urllib_error.HTTPError as exc:
        detail = exc.read().decode("utf-8", errors="replace").strip()
        raise QueueError(
            f"GitHub API {method} {url} failed (HTTP {exc.code}): {detail[:200]}"
        ) from exc
    except urllib_error.URLError as exc:
        raise QueueError(f"GitHub API request failed for {url}: {exc.reason}") from exc


def mint_installation_token(
    config: GitHubAppConfig,
    *,
    repo: str,
) -> AuthSession:
    """Exchange a GitHub App JWT for a repo-scoped 1-hour installation token."""
    if "/" not in repo:
        raise QueueError(f"Repository must be in 'owner/name' format, got: {repo!r}")
    owner, repo_name = repo.split("/", 1)
    jwt_token = build_github_app_jwt(config)

    app_info = github_api_json(
        method="GET",
        url="https://api.github.com/app",
        bearer_token=jwt_token,
    )
    app_slug = str(app_info.get("slug") or "") or None

    installation_id = config.installation_id
    if not installation_id:
        inst = github_api_json(
            method="GET",
            url=f"https://api.github.com/repos/{owner}/{repo_name}/installation",
            bearer_token=jwt_token,
        )
        installation_id = str(inst.get("id") or "")
        if not installation_id:
            raise QueueError(
                f"GitHub App is not installed on {repo} (no installation id returned)."
            )

    token_resp = github_api_json(
        method="POST",
        url=f"https://api.github.com/app/installations/{installation_id}/access_tokens",
        bearer_token=jwt_token,
        body={"repositories": [repo_name]},
    )
    token = str(token_resp.get("token") or "")
    if not token:
        raise QueueError("GitHub API did not return an installation access token.")

    return AuthSession(
        mode="github-app",
        repo=repo,
        token=token,
        installation_id=installation_id,
        app_slug=app_slug,
        config_source=config.source,
    )


def detect_github_repo(explicit_repo: str | None = None, *, cwd: Path | None = None) -> str:
    """Resolve `owner/repo` from `--repo` or `git remote get-url origin`."""
    if explicit_repo:
        cleaned = explicit_repo.strip()
        if "/" in cleaned:
            return cleaned
        raise QueueError(f"--repo must be 'owner/name', got: {explicit_repo!r}")

    proc = subprocess.run(
        ["git", "remote", "get-url", "origin"],
        cwd=str(cwd) if cwd else None,
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        raise QueueError(
            "Unable to detect GitHub repository from 'git remote get-url origin'; pass --repo owner/name."
        )
    match = GITHUB_REPO_URL_RE.search(proc.stdout.strip())
    if not match:
        raise QueueError(
            f"Origin remote is not a GitHub URL ({proc.stdout.strip()!r}); pass --repo owner/name."
        )
    return f"{match.group(1)}/{match.group(2)}"


def resolve_auth_session(
    *,
    repo: str,
    env: dict[str, str] | None = None,
) -> AuthSession:
    """Resolve GitHub App installation auth when configured, else `gh` CLI auth."""
    app_cfg = load_github_app_config(env)
    if app_cfg is None:
        return AuthSession(mode="gh-cli", repo=repo, token=None)
    return mint_installation_token(app_cfg, repo=repo)


def run_gh(
    args: list[str],
    *,
    session: AuthSession,
    cwd: Path | None = None,
) -> str:
    """Execute `gh` with in-memory `GH_TOKEN` (when using GitHub App auth)."""
    child_env = os.environ.copy()
    if session.token:
        child_env["GH_TOKEN"] = session.token
    proc = subprocess.run(
        ["gh", *args],
        cwd=str(cwd) if cwd else None,
        env=child_env,
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        err = (proc.stderr or proc.stdout).strip()
        raise QueueError(f"gh {' '.join(args[:3])} failed: {err[:240]}")
    return proc.stdout


def _author_login(item: dict[str, Any]) -> str:
    """Extract author login from either `gh` GraphQL (`author`) or REST (`user`)."""
    author = item.get("author") or item.get("user") or {}
    if isinstance(author, dict):
        return str(author.get("login") or "").strip()
    return ""


def _author_association(item: dict[str, Any]) -> str:
    """Extract normalized uppercase `authorAssociation` / `author_association`."""
    raw = item.get("authorAssociation") or item.get("author_association") or ""
    return str(raw).strip().upper()


def _is_bot_or_agent_comment(comment: dict[str, Any]) -> bool:
    """Return True if a comment was authored by a bot or carries a harness marker."""
    login = _author_login(comment).lower()
    body = str(comment.get("body") or "")
    if AGENT_MARKER_RE.search(body):
        return True
    if login.endswith("[bot]") or login.endswith("-bot"):
        return True
    author = comment.get("author") or comment.get("user") or {}
    if isinstance(author, dict) and str(author.get("type") or "").lower() == "bot":
        return True
    return False


def _is_trusted_actor(
    item: dict[str, Any],
    *,
    allow_authors: frozenset[str],
) -> bool:
    """Return True when the item author is a trusted maintainer or allowlisted user."""
    if _author_association(item) in TRUSTED_ASSOCIATIONS:
        return True
    login = _author_login(item).lower()
    return bool(login and login in allow_authors)


def _label_names(item: dict[str, Any]) -> set[str]:
    """Extract lowercased label names from a GitHub issue or PR JSON dict."""
    labels = item.get("labels") or []
    names: set[str] = set()
    for entry in labels:
        if isinstance(entry, dict) and entry.get("name"):
            names.add(str(entry["name"]).strip().lower())
        elif isinstance(entry, str) and entry.strip():
            names.add(entry.strip().lower())
    return names


def _extract_human_replies_after_last_agent_comment(
    comments: list[dict[str, Any]],
    *,
    allow_authors: frozenset[str],
) -> list[dict[str, str]]:
    """Return trusted human comments posted strictly after the last agent comment."""
    last_agent_idx = -1
    for idx, comment in enumerate(comments):
        if _is_bot_or_agent_comment(comment):
            last_agent_idx = idx

    replies: list[dict[str, str]] = []
    for comment in comments[last_agent_idx + 1 :]:
        if _is_bot_or_agent_comment(comment):
            continue
        if not _is_trusted_actor(comment, allow_authors=allow_authors):
            continue
        replies.append(
            {
                "author": _author_login(comment),
                "createdAt": str(comment.get("createdAt") or comment.get("created_at") or ""),
                "body": str(comment.get("body") or "").strip(),
            }
        )
    return replies


def _linked_issue_numbers_from_pr(pr: dict[str, Any]) -> set[int]:
    """Identify issue numbers linked to `pr` via closing refs or branch naming."""
    linked: set[int] = set()
    for ref in pr.get("closingIssuesReferences") or []:
        if isinstance(ref, dict) and ref.get("number"):
            try:
                linked.add(int(ref["number"]))
            except (TypeError, ValueError):
                pass
    branch = str(pr.get("headRefName") or "")
    match = SAFE_ISSUE_BRANCH_RE.match(branch)
    if match:
        linked.add(int(match.group(1)))
    return linked


def _timestamp_of_last_agent_pr_marker(comments: list[dict[str, Any]]) -> datetime | None:
    """Return the latest timestamp of an agent-marked comment on a PR, if any."""
    latest: datetime | None = None
    for comment in comments:
        if not _is_bot_or_agent_comment(comment):
            continue
        ts = parse_iso_timestamp(
            str(comment.get("createdAt") or comment.get("created_at") or "")
        )
        if ts is not None and (latest is None or ts > latest):
            latest = ts
    return latest


def build_scan_result(
    *,
    repo: str,
    issues: list[dict[str, Any]],
    open_prs: list[dict[str, Any]],
    pr_inline_comments: dict[int, list[dict[str, Any]]],
    max_issues: int = 3,
    stale_minutes: int = 120,
    allow_authors: frozenset[str] = frozenset(),
    now: datetime | None = None,
) -> dict[str, Any]:
    """Run the deterministic trust gate, deduplication, and routing over GitHub state."""
    current_time = now if now is not None else datetime.now(timezone.utc)
    open_pr_by_issue: dict[int, int] = {}
    for pr in open_prs:
        pr_num = int(pr.get("number") or 0)
        for issue_num in _linked_issue_numbers_from_pr(pr):
            open_pr_by_issue[issue_num] = pr_num

    skipped_untrusted_issues: list[int] = []
    skipped_waiting_on_human: list[int] = []
    skipped_already_active: list[int] = []
    issue_queue: list[dict[str, Any]] = []

    sorted_issues = sorted(issues, key=lambda item: int(item.get("number") or 0))
    for issue in sorted_issues:
        number = int(issue.get("number") or 0)
        labels = _label_names(issue)
        is_trusted = _is_trusted_actor(issue, allow_authors=allow_authors) or bool(
            labels & OPT_IN_LABELS
        )
        if not is_trusted:
            # Prompt-injection firewall: never emit untrusted title/body text.
            skipped_untrusted_issues.append(number)
            continue

        if number in open_pr_by_issue or "agent:pr-open" in labels or "agent:blocked" in labels:
            skipped_already_active.append(number)
            continue

        if "agent:in-progress" in labels:
            updated = parse_iso_timestamp(str(issue.get("updatedAt") or ""))
            is_stale = (
                updated is not None
                and (current_time - updated).total_seconds() >= stale_minutes * 60
            )
            if not is_stale:
                skipped_already_active.append(number)
                continue

        comments = list(issue.get("comments") or [])
        human_replies = _extract_human_replies_after_last_agent_comment(
            comments,
            allow_authors=allow_authors,
        )

        action: str | None = None
        if "agent:approved" in labels:
            action = "build"
        elif "agent:spec-review" in labels:
            if not human_replies:
                skipped_waiting_on_human.append(number)
                continue
            if any(APPROVE_COMMAND_RE.search(r["body"]) for r in human_replies):
                action = "build"
            else:
                action = "revise_spec"
        elif "agent:needs-info" in labels:
            if not human_replies:
                skipped_waiting_on_human.append(number)
                continue
            action = "resume_triage"
        elif "agent:auto" in labels:
            action = "auto_build"
        else:
            action = "triage"

        title = str(issue.get("title") or "").strip()
        slug = slugify(title)
        prefix = "fix" if "bug" in labels else "feat"
        issue_queue.append(
            {
                "number": number,
                "action": action,
                "title": title,
                "author": _author_login(issue),
                "labels": sorted(labels),
                "slug": slug,
                "branch": f"{prefix}/issue-{number}-{slug}",
                "specDir": f"docs/specs/issue-{number}-{slug}",
                "body": str(issue.get("body") or "").strip(),
                "humanRepliesSinceLastAgentComment": human_replies,
            }
        )

    pr_queue: list[dict[str, Any]] = []
    skipped_untrusted_pr_comments = 0
    for pr in sorted(open_prs, key=lambda item: int(item.get("number") or 0)):
        branch = str(pr.get("headRefName") or "")
        match = SAFE_ISSUE_BRANCH_RE.match(branch)
        if not match:
            continue

        pr_number = int(pr.get("number") or 0)
        linked_issue = int(match.group(1))
        comments = list(pr.get("comments") or [])
        cutoff = _timestamp_of_last_agent_pr_marker(comments)

        new_general: list[dict[str, str]] = []
        for comment in comments:
            if _is_bot_or_agent_comment(comment):
                continue
            ts = parse_iso_timestamp(str(comment.get("createdAt") or ""))
            if cutoff is not None and ts is not None and ts <= cutoff:
                continue
            if not _is_trusted_actor(comment, allow_authors=allow_authors):
                skipped_untrusted_pr_comments += 1
                continue
            new_general.append(
                {
                    "author": _author_login(comment),
                    "createdAt": str(comment.get("createdAt") or ""),
                    "body": str(comment.get("body") or "").strip(),
                }
            )

        new_reviews: list[dict[str, str]] = []
        for review in pr.get("reviews") or []:
            if _is_bot_or_agent_comment(review):
                continue
            state = str(review.get("state") or "").upper()
            body = str(review.get("body") or "").strip()
            if state == "APPROVED" and not body:
                continue
            ts = parse_iso_timestamp(str(review.get("submittedAt") or ""))
            if cutoff is not None and ts is not None and ts <= cutoff:
                continue
            if not _is_trusted_actor(review, allow_authors=allow_authors):
                skipped_untrusted_pr_comments += 1
                continue
            if state == "CHANGES_REQUESTED" or body:
                new_reviews.append(
                    {
                        "author": _author_login(review),
                        "state": state,
                        "submittedAt": str(review.get("submittedAt") or ""),
                        "body": body,
                    }
                )

        new_inline: list[dict[str, Any]] = []
        for inline in pr_inline_comments.get(pr_number, ()):
            if _is_bot_or_agent_comment(inline):
                continue
            ts = parse_iso_timestamp(str(inline.get("created_at") or ""))
            if cutoff is not None and ts is not None and ts <= cutoff:
                continue
            if not _is_trusted_actor(inline, allow_authors=allow_authors):
                skipped_untrusted_pr_comments += 1
                continue
            new_inline.append(
                {
                    "id": inline.get("id"),
                    "author": _author_login(inline),
                    "path": str(inline.get("path") or ""),
                    "line": inline.get("line") or inline.get("original_line"),
                    "diffHunk": str(inline.get("diff_hunk") or "")[-400:],
                    "body": str(inline.get("body") or "").strip(),
                }
            )

        if new_general or new_reviews or new_inline:
            pr_queue.append(
                {
                    "prNumber": pr_number,
                    "action": "address_pr_feedback",
                    "linkedIssue": linked_issue,
                    "branch": branch,
                    "headSha": str(pr.get("headRefOid") or ""),
                    "title": str(pr.get("title") or "").strip(),
                    "generalComments": new_general,
                    "reviews": new_reviews,
                    "inlineComments": new_inline,
                }
            )

    return {
        "repo": repo,
        "skippedUntrustedIssues": skipped_untrusted_issues,
        "skippedUntrustedPrComments": skipped_untrusted_pr_comments,
        "skippedWaitingOnHuman": skipped_waiting_on_human,
        "skippedAlreadyActive": skipped_already_active,
        "issueQueue": issue_queue[:max_issues],
        "totalEligibleIssues": len(issue_queue),
        "prQueue": pr_queue,
    }


def validate_safe_issue_branch(branch: str) -> str:
    """Ensure `branch` strictly matches `feat/issue-<N>-<slug>` or `fix/issue-<N>-<slug>`."""
    cleaned = branch.strip()
    if cleaned in {"main", "master"} or not SAFE_ISSUE_BRANCH_RE.match(cleaned):
        raise QueueError(
            f"Refusing to push non-issue branch {branch!r}. Only "
            "'feat/issue-<N>-<slug>' and 'fix/issue-<N>-<slug>' are permitted."
        )
    return cleaned


def push_issue_branch(
    *,
    branch: str,
    session: AuthSession,
    cwd: Path | None = None,
) -> dict[str, str]:
    """Push a validated issue branch using GitHub App token (via ephemeral ASKPASS) or origin."""
    safe_branch = validate_safe_issue_branch(branch)

    if not session.token:
        proc = subprocess.run(
            ["git", "push", "-u", "origin", safe_branch],
            cwd=str(cwd) if cwd else None,
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode != 0:
            raise QueueError(f"git push failed: {(proc.stderr or proc.stdout).strip()[:240]}")
        return {"pushed": safe_branch, "authMode": session.mode}

    https_url = f"https://x-access-token@github.com/{session.repo}.git"
    askpass_path: Path | None = None
    try:
        fd, raw_path = tempfile.mkstemp(prefix="harness-askpass-", suffix=".sh")
        os.chmod(raw_path, stat.S_IRUSR | stat.S_IXUSR)
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write("#!/bin/sh\nprintf '%s\\n' \"$HARNESS_EPHEMERAL_GH_TOKEN\"\n")
        askpass_path = Path(raw_path)

        child_env = os.environ.copy()
        child_env["GIT_ASKPASS"] = str(askpass_path)
        child_env["GIT_TERMINAL_PROMPT"] = "0"
        child_env["HARNESS_EPHEMERAL_GH_TOKEN"] = session.token

        proc = subprocess.run(
            ["git", "push", "-u", https_url, f"{safe_branch}:{safe_branch}"],
            cwd=str(cwd) if cwd else None,
            env=child_env,
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode != 0:
            err = (proc.stderr or proc.stdout).replace(session.token, "[REDACTED]")
            raise QueueError(f"git push failed: {err.strip()[:240]}")
        return {"pushed": safe_branch, "authMode": session.mode}
    finally:
        if askpass_path is not None and askpass_path.exists():
            askpass_path.unlink()


def _read_text_arg(text: str | None, file_path: str | None) -> str | None:
    """Resolve optional inline text or UTF-8 file contents."""
    if file_path:
        return Path(file_path).read_text(encoding="utf-8").strip()
    if text is not None:
        return text.strip()
    return None


def cmd_auth_check(args: argparse.Namespace) -> int:
    """Verify active GitHub App or `gh` CLI authentication without printing secrets."""
    repo = detect_github_repo(args.repo)
    session = resolve_auth_session(repo=repo)
    payload: dict[str, Any] = {
        "repo": session.repo,
        "authMode": session.mode,
        "configSource": session.config_source,
    }
    if session.mode == "github-app":
        payload["botLogin"] = f"{session.app_slug}[bot]" if session.app_slug else "app[bot]"
        payload["installationId"] = session.installation_id
        payload["tokenScopedToRepo"] = True
    else:
        raw_user = run_gh(["api", "user", "--jq", ".login"], session=session).strip()
        payload["viewerLogin"] = raw_user
    print(json.dumps(payload, indent=2))
    return 0


def cmd_bootstrap_labels(args: argparse.Namespace) -> int:
    """Create missing canonical `agent:*` labels in the target GitHub repository."""
    repo = detect_github_repo(args.repo)
    session = resolve_auth_session(repo=repo)
    existing_raw = run_gh(
        ["label", "list", "--repo", repo, "--limit", "100", "--json", "name"],
        session=session,
    )
    existing = {str(item["name"]).lower() for item in json.loads(existing_raw)}
    created: list[str] = []
    for name, color, description in LABEL_SPECS:
        if name.lower() in existing:
            continue
        run_gh(
            [
                "label",
                "create",
                name,
                "--repo",
                repo,
                "--color",
                color,
                "--description",
                description,
            ],
            session=session,
        )
        created.append(name)
    print(json.dumps({"repo": repo, "created": created, "existingCount": len(existing)}, indent=2))
    return 0


def cmd_scan(args: argparse.Namespace) -> int:
    """Fetch open issues and PRs, apply trust firewall, and emit actionable queues."""
    repo = detect_github_repo(args.repo)
    session = resolve_auth_session(repo=repo)

    issues_raw = run_gh(
        [
            "issue",
            "list",
            "--repo",
            repo,
            "--state",
            "open",
            "--limit",
            "50",
            "--json",
            "number,title,body,author,authorAssociation,labels,createdAt,updatedAt,comments",
        ],
        session=session,
    )
    prs_raw = run_gh(
        [
            "pr",
            "list",
            "--repo",
            repo,
            "--state",
            "open",
            "--limit",
            "50",
            "--json",
            "number,title,headRefName,baseRefName,isDraft,author,authorAssociation,labels,body,comments,reviews,closingIssuesReferences,headRefOid",
        ],
        session=session,
    )
    issues = json.loads(issues_raw)
    open_prs = json.loads(prs_raw)

    pr_inline: dict[int, list[dict[str, Any]]] = {}
    for pr in open_prs:
        branch = str(pr.get("headRefName") or "")
        if not SAFE_ISSUE_BRANCH_RE.match(branch):
            continue
        pr_num = int(pr["number"])
        inline_raw = run_gh(
            ["api", f"repos/{repo}/pulls/{pr_num}/comments"],
            session=session,
        )
        parsed_inline = json.loads(inline_raw) if inline_raw.strip() else []
        if isinstance(parsed_inline, list):
            pr_inline[pr_num] = parsed_inline

    allow_authors = frozenset(a.strip().lower() for a in (args.allow_author or []) if a.strip())
    result = build_scan_result(
        repo=repo,
        issues=issues,
        open_prs=open_prs,
        pr_inline_comments=pr_inline,
        max_issues=args.max_issues,
        stale_minutes=args.stale_minutes,
        allow_authors=allow_authors,
    )
    result["authMode"] = session.mode
    print(json.dumps(result, indent=2))
    return 0


def cmd_transition(args: argparse.Namespace) -> int:
    """Swap mutually-exclusive `agent:*` state labels and optionally post a marked comment."""
    repo = detect_github_repo(args.repo)
    session = resolve_auth_session(repo=repo)
    target_label = STATE_TO_LABEL[args.to]

    issue_raw = run_gh(
        ["issue", "view", str(args.issue), "--repo", repo, "--json", "labels"],
        session=session,
    )
    current_labels = _label_names(json.loads(issue_raw))
    to_remove = [
        lbl
        for lbl in MUTUALLY_EXCLUSIVE_STATE_LABELS
        if lbl in current_labels and lbl != target_label
    ]

    edit_args = ["issue", "edit", str(args.issue), "--repo", repo, "--add-label", target_label]
    for lbl in to_remove:
        edit_args.extend(["--remove-label", lbl])
    run_gh(edit_args, session=session)

    comment_body = _read_text_arg(args.comment, args.comment_file)
    if comment_body:
        marked = f"<!-- harness-agent:state={args.to} -->\n{comment_body}"
        run_gh(
            ["issue", "comment", str(args.issue), "--repo", repo, "--body", marked],
            session=session,
        )

    print(
        json.dumps(
            {
                "repo": repo,
                "issue": args.issue,
                "label": target_label,
                "removed": to_remove,
                "commented": bool(comment_body),
            },
            indent=2,
        )
    )
    return 0


def cmd_push_branch(args: argparse.Namespace) -> int:
    """Push a validated `feat/issue-*` or `fix/issue-*` branch safely."""
    repo = detect_github_repo(args.repo)
    session = resolve_auth_session(repo=repo)
    outcome = push_issue_branch(branch=args.branch, session=session)
    print(json.dumps(outcome, indent=2))
    return 0


def cmd_open_pr(args: argparse.Namespace) -> int:
    """Create or update a PR for an issue branch and transition the issue to `agent:pr-open`."""
    repo = detect_github_repo(args.repo)
    session = resolve_auth_session(repo=repo)
    safe_branch = validate_safe_issue_branch(args.head)
    body = _read_text_arg(args.body, args.body_file)
    if not body:
        raise QueueError("open-pr requires --body or --body-file.")

    head_sha = subprocess.run(
        ["git", "rev-parse", "HEAD"],
        capture_output=True,
        text=True,
        check=False,
    ).stdout.strip()
    marked_body = f"<!-- harness-agent:pr-head={head_sha or 'unknown'} -->\n{body}"

    existing_raw = run_gh(
        [
            "pr",
            "list",
            "--repo",
            repo,
            "--state",
            "open",
            "--head",
            safe_branch,
            "--json",
            "number,url",
        ],
        session=session,
    )
    existing_prs = json.loads(existing_raw)

    if existing_prs:
        pr_number = int(existing_prs[0]["number"])
        pr_url = str(existing_prs[0]["url"])
        run_gh(
            [
                "pr",
                "edit",
                str(pr_number),
                "--repo",
                repo,
                "--title",
                args.title,
                "--body",
                marked_body,
            ],
            session=session,
        )
        action = "updated"
    else:
        create_args = [
            "pr",
            "create",
            "--repo",
            repo,
            "--base",
            args.base,
            "--head",
            safe_branch,
            "--title",
            args.title,
            "--body",
            marked_body,
        ]
        if args.draft:
            create_args.append("--draft")
        pr_url = run_gh(create_args, session=session).strip().splitlines()[-1]
        action = "created"

    # Transition linked issue to `agent:pr-open` and link the PR.
    issue_num = int(args.issue)
    issue_raw = run_gh(
        ["issue", "view", str(issue_num), "--repo", repo, "--json", "labels"],
        session=session,
    )
    current_labels = _label_names(json.loads(issue_raw))
    edit_args = ["issue", "edit", str(issue_num), "--repo", repo, "--add-label", "agent:pr-open"]
    for lbl in MUTUALLY_EXCLUSIVE_STATE_LABELS:
        if lbl in current_labels and lbl != "agent:pr-open":
            edit_args.extend(["--remove-label", lbl])
    run_gh(edit_args, session=session)
    run_gh(
        [
            "issue",
            "comment",
            str(issue_num),
            "--repo",
            repo,
            "--body",
            f"<!-- harness-agent:state=pr-open -->\nOpened Pull Request {pr_url} (`{safe_branch}`).",
        ],
        session=session,
    )

    print(
        json.dumps(
            {
                "repo": repo,
                "issue": issue_num,
                "branch": safe_branch,
                "action": action,
                "prUrl": pr_url,
            },
            indent=2,
        )
    )
    return 0


def cmd_reply_pr(args: argparse.Namespace) -> int:
    """Post a marked reply comment on a PR after addressing review feedback."""
    repo = detect_github_repo(args.repo)
    session = resolve_auth_session(repo=repo)
    body = _read_text_arg(args.comment, args.comment_file)
    if not body:
        raise QueueError("reply-pr requires --comment or --comment-file.")
    head_sha = args.head_sha or subprocess.run(
        ["git", "rev-parse", "HEAD"],
        capture_output=True,
        text=True,
        check=False,
    ).stdout.strip()
    marked = f"<!-- harness-agent:pr-head={head_sha or 'unknown'} -->\n{body}"
    run_gh(
        ["pr", "comment", str(args.pr), "--repo", repo, "--body", marked],
        session=session,
    )
    print(json.dumps({"repo": repo, "pr": args.pr, "headSha": head_sha}, indent=2))
    return 0


def build_parser() -> argparse.ArgumentParser:
    """Build the CLI argument parser for `issue_queue.py`."""
    parser = argparse.ArgumentParser(
        description="Deterministic GitHub Issue & PR queue manager for github-issue-factory."
    )
    parser.add_argument(
        "--repo",
        default=None,
        help="Optional GitHub 'owner/repo' override (defaults to origin remote).",
    )
    sub_repo_parent = argparse.ArgumentParser(add_help=False)
    sub_repo_parent.add_argument(
        "--repo",
        default=argparse.SUPPRESS,
        help="Optional GitHub 'owner/repo' override (defaults to origin remote).",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser(
        "auth-check",
        parents=[sub_repo_parent],
        help="Verify GitHub App or gh CLI auth without printing secrets.",
    )
    sub.add_parser(
        "bootstrap-labels",
        parents=[sub_repo_parent],
        help="Create missing canonical agent:* labels.",
    )

    scan_p = sub.add_parser(
        "scan",
        parents=[sub_repo_parent],
        help="Read-only scan of open issues and agent PR feedback.",
    )
    scan_p.add_argument("--max-issues", type=int, default=3, help="Max issues to return per run.")
    scan_p.add_argument(
        "--stale-minutes",
        type=int,
        default=120,
        help="Re-claim agent:in-progress issues older than this threshold.",
    )
    scan_p.add_argument(
        "--allow-author",
        action="append",
        default=[],
        help="Optional extra trusted GitHub login (repeatable).",
    )

    trans_p = sub.add_parser(
        "transition",
        parents=[sub_repo_parent],
        help="Swap agent:* state labels and optionally comment.",
    )
    trans_p.add_argument("--issue", type=int, required=True)
    trans_p.add_argument("--to", choices=sorted(STATE_TO_LABEL.keys()), required=True)
    trans_p.add_argument("--comment", default=None)
    trans_p.add_argument("--comment-file", default=None)

    push_p = sub.add_parser(
        "push-branch",
        parents=[sub_repo_parent],
        help="Push a validated feat/issue-* or fix/issue-* branch.",
    )
    push_p.add_argument("--branch", required=True)

    pr_p = sub.add_parser(
        "open-pr",
        parents=[sub_repo_parent],
        help="Create or update a PR and transition linked issue.",
    )
    pr_p.add_argument("--issue", type=int, required=True)
    pr_p.add_argument("--head", required=True)
    pr_p.add_argument("--base", default="main")
    pr_p.add_argument("--title", required=True)
    pr_p.add_argument("--body", default=None)
    pr_p.add_argument("--body-file", default=None)
    pr_p.add_argument("--draft", action="store_true")

    reply_p = sub.add_parser(
        "reply-pr",
        parents=[sub_repo_parent],
        help="Post a marked agent reply on an open PR.",
    )
    reply_p.add_argument("--pr", type=int, required=True)
    reply_p.add_argument("--head-sha", default=None)
    reply_p.add_argument("--comment", default=None)
    reply_p.add_argument("--comment-file", default=None)

    return parser


def main(argv: list[str] | None = None) -> int:
    """Entrypoint dispatching subcommands with clean JSON error reporting."""
    parser = build_parser()
    args = parser.parse_args(argv if argv is not None else sys.argv[1:])
    dispatch = {
        "auth-check": cmd_auth_check,
        "bootstrap-labels": cmd_bootstrap_labels,
        "scan": cmd_scan,
        "transition": cmd_transition,
        "push-branch": cmd_push_branch,
        "open-pr": cmd_open_pr,
        "reply-pr": cmd_reply_pr,
    }
    try:
        return dispatch[args.command](args)
    except QueueError as exc:
        print(json.dumps({"error": str(exc)}), file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
