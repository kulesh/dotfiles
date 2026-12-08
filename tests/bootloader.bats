#!/usr/bin/env bats
# Acceptance tests for mise.sh, the bootloader, on a stand-in Mac: uname,
# xcode-select, Homebrew (under $HOMEBREW_PREFIX), curl and mise are stubs
# that record their calls, in a scratch home that already has the checkout.
# curl serves mise's installer (https://mise.run), which puts a mise stub in
# ~/.local/bin, as the real one puts mise there.

load test_helper

setup() {
    # Without the seam, mise.sh would run the real Homebrew in /opt/homebrew.
    grep -q 'HOMEBREW_PREFIX' "$DOTFILES_ROOT/mise.sh" || skip "mise.sh ignores HOMEBREW_PREFIX"
    export HOME=$(scratch)
    mkdir "$HOME/.dotfiles"
    # The checkout states the oldest mise it works with.
    printf 'min_version = { soft = "2026.10.22" }\n' > "$HOME/.dotfiles/.mise.toml"
    STUBS=$(scratch)
    export HOMEBREW_PREFIX=$(scratch)
    export CALLS=$HOME/calls
    mkdir "$HOMEBREW_PREFIX/bin"
    stub uname 'case $1 in -m) echo arm64 ;; *) echo Darwin ;; esac'
    stub xcode-select 'exit 0'
    cat > "$HOMEBREW_PREFIX/bin/brew" <<EOF
#!/bin/sh
echo "brew \$*" >> "$CALLS"
echo "\$XDG_CONFIG_HOME" > "$HOME/brew-config-home"
EOF
    chmod +x "$HOMEBREW_PREFIX/bin/brew"
    # mise reports $MISE_STUB_VERSION (default: newer than the floor).
    printf '#!/bin/sh\necho "mise $*" >> "%s"\n[ "$1" = --version ] && echo "${MISE_STUB_VERSION:-2026.11.1} macos-arm64 (2026-11-04)"\nexit 0\n' "$CALLS" > "$HOME/mise-stub"
    printf 'mkdir -p "%s/.local/bin"\ncp "%s/mise-stub" "%s/.local/bin/mise"\nchmod +x "%s/.local/bin/mise"\n' "$HOME" "$HOME" "$HOME" "$HOME" > "$HOME/mise-installer"
    # curl serves the installer; it fails while $MISE_INSTALL_FAILS is set.
    stub curl "case \"\$*\" in *mise.run*) echo 'curl https://mise.run' >> '$CALLS'; [ -n \"\$MISE_INSTALL_FAILS\" ] && exit 22; cat '$HOME/mise-installer' ;; esac"
}

stub() {   # stub <command> <shell body>
    printf '#!/bin/sh\n%s\n' "$2" > "$STUBS/$1"
    chmod +x "$STUBS/$1"
}

installed_mise() {   # a mise from its installer already in ~/.local/bin
    sh "$HOME/mise-installer"
}

bootload() {
    PATH="$STUBS:/usr/bin:/bin" run bash "$DOTFILES_ROOT/mise.sh"
}

@test "a Mac without mise gets it from mise's own installer, then hands off to mise bootstrap" {
    bootload
    [ "$status" -eq 0 ]
    grep -qx "curl https://mise.run" "$CALLS"
    [ -x "$HOME/.local/bin/mise" ]
    grep -qx "mise bootstrap" "$CALLS"
    ! grep -q "brew install mise" "$CALLS" || false
}

# An older mise misreads the config (.mise.toml sets min_version), so a mise
# that's already here is brought up to date first, by its own updater.
@test "a mise below the config's floor updates itself before bootstrap" {
    installed_mise
    MISE_STUB_VERSION=2026.10.18 bootload
    [ "$status" -eq 0 ]
    grep -qx "mise self-update --yes" "$CALLS"
    ! grep -q "curl https://mise.run" "$CALLS" || false
    [ "$(grep -n 'mise self-update' "$CALLS" | cut -d: -f1)" -lt "$(grep -n 'mise bootstrap' "$CALLS" | cut -d: -f1)" ]
}

# Keeping mise current is mup's job: a re-run leaves a mise that can read
# the config alone.
@test "a mise that meets the config's floor isn't updated" {
    installed_mise
    bootload
    [ "$status" -eq 0 ]
    ! grep -q "self-update" "$CALLS" || false
    grep -qx "mise bootstrap" "$CALLS"
}

# A Mac set up before had mise from Homebrew; bootstrap removes that one.
@test "another mise on PATH doesn't stand in: mise.sh installs and runs its own" {
    stub mise 'echo "path-mise $*" >> "$CALLS"; [ "$1" = --version ] && echo "2026.11.1 macos-arm64"; exit 0'
    bootload
    [ "$status" -eq 0 ]
    grep -qx "curl https://mise.run" "$CALLS"
    grep -qx "mise bootstrap" "$CALLS"
    ! grep -q "path-mise bootstrap" "$CALLS" || false
}

# Homebrew reads tap trust from $XDG_CONFIG_HOME/homebrew/trust.json, which
# the shell sets (.zshenv); mise.sh runs in bash, before anything is linked.
@test "Homebrew in mise.sh reads the same trust file as the shell" {
    installed_mise
    bootload
    [ "$status" -eq 0 ]
    [ "$(cat "$HOME/brew-config-home")" = "$HOME/.config" ]
}

@test "an installer that fails stops before bootstrap and says so" {
    MISE_INSTALL_FAILS=1 bootload
    [ "$status" -ne 0 ]
    [[ "$output" == *"installer"* ]]
    ! grep -q "mise bootstrap" "$CALLS" || false
}

# xcode-select --install fails while an install it started is still pending.
@test "re-running while the Xcode tools install is pending waits for it instead of stopping" {
    installed_mise
    stub xcode-select '
case $1 in
    -p) [ -e "$HOME/xcode-done" ] ;;
    --install) touch "$HOME/xcode-done"; echo "already requested" >&2; exit 1 ;;
esac'
    stub sleep 'exit 0'
    bootload
    [ "$status" -eq 0 ]
    grep -qx "mise bootstrap" "$CALLS"
}
