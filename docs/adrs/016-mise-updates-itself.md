# ADR-016: mise installs and updates itself

**Status:** Accepted (replaces "mise via brew" in ADR-004)
**Date:** 2026-12-08

## Context

mise came from Homebrew (`brew:mise` in `[bootstrap.packages]`), so `mup` upgraded it with everything else, through mise's own Homebrew code rather than `brew`. That code installs a bottle by rewriting Homebrew's placeholders in its files. Upgrading mise itself, it failed on the new `mise` binary, twice (2026.11.9 to 2026.11.16, then 2026.11.16 to 2026.12.5): "replacement for @@HOMEBREW_JAVA@@ does not fit". Each failure also stopped every other formula's upgrade, and `brew upgrade mise`, the way out, left mise unlinked once. A program replacing its own binary through a package backend is the fragile case, whatever mise fixes upstream.

## Decision

**mise comes from its own installer and updates itself.**

```
mise.sh       curl https://mise.run | sh     ~/.local/bin/mise (checksum checked)
mup           mise self-update --yes         signature checked; releases under a day old skipped
              mise bootstrap ... --upgrade   packages and global tools, mise no longer among them
dsync         mise self-update --yes         when mise is below the config's min_version
bootstrap     a Homebrew mise moves over once: the installer, then brew uninstall mise
```

- **"mise manages everything" holds, mise included,** through `self-update`, the path mise provides for itself. Homebrew still installs the other packages, driven by mise.
- **`mise.sh` runs the mise it installed** (`~/.local/bin/mise`), not whatever `mise` is on `PATH`, so a Homebrew copy left from before can't stand in.
- **Homebrew is upgraded away from, not around.** A Mac set up before has its Homebrew mise replaced by bootstrap, the new mise installed and running before `brew uninstall mise`. A Homebrew mise can't `self-update`; until bootstrap moves it, `dsync` says so and carries on.

The alternative, `brew upgrade mise` in `mup` with mise out of the packages, kept Homebrew as mise's installer: it avoids mise's bug, but leaves mise managed by something other than mise, and `brew upgrade mise` once hung on a managed Mac's Spotlight indexing.

## Consequences

- One mise per Mac, in `~/.local/bin`, which `.zshenv` puts on `PATH`
- `mup` and `dsync` depend on GitHub Releases for mise's own updates, as the installer does
- `mise self-update` skips releases younger than a day: a new mise reaches the Macs a day after it ships
