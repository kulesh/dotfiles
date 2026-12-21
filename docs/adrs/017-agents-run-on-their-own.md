# ADR-017: Coding agents run on their own

**Status:** Accepted
**Date:** 2026-12-21

## Context

Claude Code sessions stopped to ask about most shell commands, even in the project directory. The settings (`claude/.claude/settings.json`) caused it, not the deny rules:

- `defaultMode: "plan"` turns off the sandbox's auto-allow, so every Bash command that isn't read-only asked.
- `ask` rules for `rm`, `chmod`, `kill`, `truncate`, `curl`, `wget`, `git reset --hard` and every web fetch asked even inside the sandbox.
- A sandboxed command that wrote a cache outside the project failed, and its rerun outside the sandbox asked.
- `additionalDirectories` used globs (`~/dev/*`), a form the docs don't describe.

Models now recover from mistakes better and destroy things less. The git history and the sandbox already limit what a mistake can cost.

## Decision

```
defaultMode           auto: a classifier approves routine work and stops what's risky
permissions.ask       none
permissions.deny      kept: power, disks, sudo, ssh, git hooks and config
sandbox               on; writes to tool caches allowed, nothing on PATH
additionalDirectories ~/dev, ~/.local, ~/.cache, /tmp (no globs)
```

- **Auto mode, not bypass:** deny rules still block, the sandbox's file and network limits still hold, and the classifier, not a prompt, stops a risky action and tells the agent why.
- **Cache writes only:** `sandbox.filesystem.allowWrite` adds `~/.cache`, `~/.npm`, Bun's and Cargo's download caches. Nothing that runs outside the sandbox: no `bin` directory, no mise installs (`~/.local/share/mise`), no mise state, where trust records live (ADR-014).
- **Plan mode on request:** shift-tab, or `--permission-mode plan`, when a session should propose before acting.

## Consequences

- Sessions run until done or blocked, and a blocked action comes back with a reason instead of a prompt.
- An `rm` inside the project runs without asking. Uncommitted work is the exposure, so commit often.
- Installing tools still leaves the sandbox, approved by the classifier rather than a prompt.
- `workon -s` (ADR-002) is unchanged: it confines the whole agent, whatever its own settings.
