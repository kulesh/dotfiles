# CLAUDE.md

Kulesh's macOS dotfiles, built on mise-en-place: system packages, dev environments, dotfile linking (groups, ADR-010), bootstrap, sync between Macs, and the project commands. Everything stays inside the checkout, `~/.dotfiles`.

The working agreement every project of Kulesh's gets, this one included:

@mise/.config/mise/tasks/mkproject/_shared/AGENTS.header.md

## This repository

How it fits together: [docs/architecture.md](docs/architecture.md), the component map and the bootstrap, sync, project and sandbox flows. Why each piece is the way it is: [docs/adrs/](docs/adrs/).

It is a public repository. Never commit secrets, session transcripts or other private data, and never commit a `.local` file.

### Commands

```bash
# Bootstrap a fresh machine
bash <(curl -fsSL https://raw.githubusercontent.com/kulesh/dotfiles/main/mise.sh)

# Or if already cloned
cd ~/.dotfiles && mise bootstrap

# Day 2: packages live in ~/.dotfiles/.mise.toml, read only from the repo
mise -C ~/.dotfiles bootstrap packages use brew:foo
mise -C ~/.dotfiles bootstrap packages use brew-cask:bar
mup                               # update mise, then upgrade all packages and global tools
dsync                             # share this Mac's changes, apply other Macs'
mise -C ~/.dotfiles run test      # the test suite, each test timed; one stuck past 60s fails

# Project lifecycle
mkproject [org/]name [template]   # Create in ~/dev/<org> (default: your GitHub login) from a template
cloneproject <user>/<repo>        # Clone GitHub repo into ~/dev/<user>/<repo>
workon [name]                     # Switch to project; no name opens an fzf picker with a showproject preview
showproject                       # Current project status and git info
updateproject [name|org/]         # Pull latest: one project, or every repo in an org (in one: no name)
rmproject [name] [--delete]       # Archive (default) or delete; no name opens an fzf picker
lsprojects [--type=cloned|created] [--tools]
list_project_types                # Available templates
cdproject                         # cd to current mise project root
```

Projects are `~/dev/<org>/<repo>`. An org directory is a plain folder, and a `mise.toml` you put there (tools, `[env]`) reaches every repo in it (ADR-013).

### Where things are

| File | Purpose |
|------|---------|
| `.mise.toml` | Bootstrap config: `[bootstrap.packages]`, dotfile groups (`dotfile_groups`), pre-dotfiles hook, `[bootstrap.user]`, taps |
| `.mise/tasks/bootstrap` | GitHub login, host keys, Secure Enclave keys (`lib/enclave.zsh`), mise trust, Claude Code, clones, missing secrets |
| `mise/.config/mise/config.toml` | Runtime config, linked: `[settings]`, `[tools]`, and `[shell_alias]` for the short command names, `mup` and `dsync` |
| `include/shared_vars.sh` | `PROJECT_DIR` (`~/dev`), exported: where bootstrap clones and the project commands look |
| `mise/.config/mise/tasks/project/` | Project commands as tasks; `_lib.zsh` holds shared helpers |
| `mise/.config/mise/tasks/mkproject/` | Project templates, and the `AGENTS.md` each new project gets |

Packages a Mac needs go in `[bootstrap.packages]`. mise installs and updates itself (ADR-016). Tools for one project go in that project's `.mise.toml`. When packages change, update the docs that list them.

### Tests

- Run the suite with `mise run test` (`bats --timing`, `BATS_TEST_TIMEOUT=60`). A test that hangs fails by name instead of stalling the run.
- Tests get scratch directories from `scratch` (`tests/test_helper.bash`), inside `$BATS_TEST_TMPDIR`, which bats removes itself. A test never deletes anything it didn't just create: a cleanup that ran after a skipped `setup` once removed the real `$HOME`. `tests/safety.bats` guards it.
- In bats, a bare `! cmd` or an `a && b` check never fails a test. Use `run` and check `$status`, or separate lines.
- Tests run on macOS's bash 3.2 too: no negative array indexes, no bash 4 features.

### Commits

Everything on `main` is signed. A Mac signs with its Secure Enclave key (ADR-015). A session without one, such as Claude Code in the cloud, pushes a branch, opens a PR and squash-merges it, so GitHub signs the commit that lands. One PR per logical change, its title and description written like a commit message.

### Settings Kulesh has fixed

- Leave `cleanupPeriodDays` in `claude/.claude/settings.json` as it is.
- Keep Kulesh's shell aliases (below). When a script or command needs the real tool, call it by absolute path.

## Commands for Kulesh to paste

Commands given to Kulesh are pasted into an interactive zsh, often while the shell is in `~/.dotfiles`. A pasted block once deleted every non-hidden file in the checkout. A trailing note wasn't treated as a comment, and the backticks in it ran `ls`, which handed the whole directory to `rm -rf`.

- No inline comments and no backticks or apostrophes in command blocks; explain in prose instead
- No `!` either, even in double quotes: zsh expands it from history (`event not found`)
- The shell aliases `grep` to `rg`, `cat` to `bat`, `ls` to `eza`, `top` to `htop`, `time` to `hyperfine`, `vim` to `nvim` (`.zshrc`, `alias_if_exists`). When a command needs the real tool, name it by absolute path (`/usr/bin/time`, `/bin/ls`) or with `command`; otherwise write `rg` syntax (no `-E`; regex is the default)
- Use absolute paths, never paths relative to the current directory
- Put destructive commands (`rm`, `find -delete`, `git reset`, `git clean`) in their own block, after a read-only command that shows exactly what they will touch
