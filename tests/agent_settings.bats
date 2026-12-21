#!/usr/bin/env bats
# Claude Code's shared permissions (claude/.claude/settings.json). git runs
# outside Claude's own sandbox (excludedCommands), so what it may run without
# asking matters; and a rule without :* matches only the bare command.

load test_helper

settings=$DOTFILES_ROOT/claude/.claude/settings.json

rules() {   # rules <allow|deny|ask>: one per line
    python3 -I -c 'import json, sys; print("\n".join(json.load(open(sys.argv[1]))["permissions"].get(sys.argv[2], [])))' \
        "$settings" "$1"
}

setting() {   # setting <key.path>: its JSON value
    python3 -I -c 'import json, sys
v = json.load(open(sys.argv[1]))
for k in sys.argv[2].split("."): v = v.get(k) if isinstance(v, dict) else None
print(json.dumps(v))' "$settings" "$1"
}

@test "deny and ask rules for commands match their arguments too (:*)" {
    local loose=$({ rules deny; rules ask; } | grep '^Bash(' | grep -v ':\*)$' || true)
    [ -z "$loose" ]
}

# An entry without a wildcard matches only the bare command: "git" left every
# git push inside the sandbox, where ~/.ssh and ssh-agent are hidden, so
# GitHub was offered no key. git and docker run outside it, with arguments.
@test "git and docker leave the sandbox with their arguments, so pushes reach ssh-agent" {
    run setting sandbox.excludedCommands
    [[ "$output" == *'"git *"'* ]]
    [[ "$output" == *'"docker *"'* ]]
    local loose=$(python3 -I -c 'import json, sys
for c in json.load(open(sys.argv[1]))["sandbox"].get("excludedCommands", []):
    if not c.endswith((" *", ":*")): print(c)' "$settings")
    [ -z "$loose" ]
}

@test "git isn't allowed wholesale: git -c and git config would run anything" {
    run rules allow
    [[ "$output" != *"Bash(git:*)"* ]]
    [[ "$output" == *"Bash(git status:*)"* ]]
    [[ "$output" != *"Bash(git config"* ]]
}

@test "Claude can't edit git hooks or git config, which the next git command would run" {
    run rules deny
    for rule in 'Edit(**/.git/hooks/**)' 'Write(**/.git/hooks/**)' 'Edit(**/.git/config)' 'Write(**/.git/config)'; do
        [[ "$output" == *"$rule"* ]]
    done
}

# Sessions run on their own: a classifier approves routine work and stops
# what's risky, instead of a prompt for every command. Deny rules and the
# sandbox's limits still hold.
@test "sessions start in auto mode, with no ask rules to interrupt them" {
    [ "$(setting permissions.defaultMode)" = '"auto"' ] || [ "$(setting defaultMode)" = '"auto"' ]
    [ -z "$(rules ask)" ]
}

# A sandboxed command may write caches, but nothing on PATH or in mise's
# installs and trust records: a file there runs, or loads, outside the sandbox.
@test "the sandbox's extra write paths hold no commands and no mise state" {
    run setting sandbox.filesystem.allowWrite
    [[ "$output" == *'"~/.cache"'* ]]
    for path in '~/.local' '~/.local/bin' '~/.local/share' '~/.local/share/mise' '~/.local/state' \
        '~/.local/state/mise' '~/.cargo' '~/.cargo/bin' '~/.bun' '~/.bun/bin' '~'; do
        [[ "$output" != *"\"$path\""* ]]
    done
}

# A sandboxed command can send what it reads to any host it reaches. Package
# registries are where builds download from; GitHub, where this Mac is logged
# in, stays out (git itself runs outside the sandbox).
@test "the sandbox reaches the template stacks' package registries, not GitHub" {
    run setting sandbox.network.allowedDomains
    for host in rubygems.org index.rubygems.org registry.npmjs.org pypi.org \
        files.pythonhosted.org index.crates.io static.crates.io; do
        [[ "$output" == *"\"$host\""* ]]
    done
    [[ "$output" != *github* ]]
    [[ "$output" != *'"*"'* ]]
}

@test "extra directories are plain paths: globs aren't documented to work there" {
    run setting additionalDirectories
    [ "$status" -eq 0 ]
    [[ "$output" != *'*'* ]]
}

# Claude Code finds a skill by the name and description in its SKILL.md.
@test "every skill names itself after its directory and says when to use it" {
    for skill in "$DOTFILES_ROOT"/claude/.claude/skills/*/; do
        name=$(basename "$skill")
        head -1 "$skill/SKILL.md" | grep -qx -- '---'
        grep -qx "name: $name" "$skill/SKILL.md"
        grep -q '^description: .*[Uu]se ' "$skill/SKILL.md"
    done
    [ -f "$DOTFILES_ROOT/claude/.claude/skills/visual-explainer/SKILL.md" ]
}
