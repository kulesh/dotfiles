#!/usr/bin/env bats
# Acceptance tests for linking (mise dotfile groups, .mise.toml) and the
# bootstrap task, run through the preview task: a scratch HOME, isolated
# mise state, and machine-level steps printed instead of run.

load test_helper

setup() {
    command -v mise >/dev/null || skip "mise not installed"
    export MISE_OFFLINE=1 MISE_VERSION_CHECK=0
    TARGET=$(scratch)
    STUBS=$(scratch)
    # gh reports "not logged in" so the login step is always exercised.
    printf '#!/bin/sh\n[ "$1 $2" = "auth status" ] && exit 1\necho "gh $*"\n' > "$STUBS/gh"
    chmod +x "$STUBS/gh"
}


preview() {
    local repo=${1:-$DOTFILES_ROOT}
    # A scratch HOME from the start: zsh reads ~/.zshenv, which would put
    # ~/.local/bin ahead of the stubs.
    HOME="$TARGET" PATH="$STUBS:$PATH" run zsh "$repo/.mise/tasks/preview" "$TARGET"
}

repo_copy() {
    local repo=$(scratch)
    cp -a "$DOTFILES_ROOT/." "$repo/"
    echo "$repo"
}

mode() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }

@test "previews with a terminal attached, without stopping to ask" {
    # Output to a terminal, input from nowhere: how mise run starts a task.
    at_terminal "HOME='$TARGET' PATH='$STUBS:$PATH' zsh '$DOTFILES_ROOT/.mise/tasks/preview' '$TARGET' </dev/null"
    [ -L "$TARGET/.zshrc" ]
}

@test "a preview ignores mise config in directories above the checkout" {
    local parent=$(scratch)
    mkdir -p "$parent/.config/mise"
    printf '[settings]\nparanoid = true\n' > "$parent/.config/mise/config.toml"
    cp -a "$DOTFILES_ROOT/." "$parent/.dotfiles/"
    preview "$parent/.dotfiles"
    [ "$status" -eq 0 ]
    [[ "$output" != *"$parent/.config/mise/config.toml"* ]]
}

@test "links every package into the home" {
    preview
    [ "$status" -eq 0 ]
    [ "$(readlink -f "$TARGET/.zshrc")" = "$(readlink -f "$DOTFILES_ROOT/zsh/.zshrc")" ]
    [ "$(readlink -f "$TARGET/.gitconfig")" = "$(readlink -f "$DOTFILES_ROOT/git/.gitconfig")" ]
    [ -f "$TARGET/.config/mise/config.toml" ]
}

@test "never links infrastructure directories" {
    preview
    [ "$status" -eq 0 ]
    for f in shared_vars.sh architecture.md adrs bootstrap.bats; do
        [ ! -e "$TARGET/$f" ]
    done
}

@test "creates ~/dev as a real directory, not a link into the repo" {
    preview
    [ "$status" -eq 0 ]
    [ -d "$TARGET/dev" ]
    [ ! -L "$TARGET/dev" ]
}

@test "creates ~/.local/bin as a real directory so installers don't write into the repo" {
    preview
    [ "$status" -eq 0 ]
    [ -d "$TARGET/.local/bin" ]
    [ ! -L "$TARGET/.local/bin" ]
    [ -L "$TARGET/.local/bin/secret" ]
}

@test "agent state directories stay out of the repo" {
    preview
    [ "$status" -eq 0 ]
    [ ! -L "$TARGET/.claude" ]
    [ ! -L "$TARGET/.pi" ]
    [ -L "$TARGET/.claude/settings.json" ]
}

@test "links nvim's config as a whole directory, so lazy-lock.json lands in the repo" {
    preview
    [ "$status" -eq 0 ]
    [ -L "$TARGET/.config/nvim" ]
    [ "$(readlink -f "$TARGET/.config/nvim")" = "$(readlink -f "$DOTFILES_ROOT/nvim/.config/nvim")" ]
}

@test "works from a checkout outside ~/.dotfiles" {
    local elsewhere=$(repo_copy)
    preview "$elsewhere"
    [ "$status" -eq 0 ]
    [ "$(readlink -f "$TARGET/.zshrc")" = "$(readlink -f "$elsewhere/zsh/.zshrc")" ]
}

@test "previews machine-level steps instead of running them" {
    preview
    [ "$status" -eq 0 ]
    [[ "$output" == *"would run: mise install"* ]]
}

@test "a failed org lookup leaves the trust list as it was" {
    cat > "$STUBS/gh" <<'STUB'
#!/bin/sh
case "$*" in
  "auth status"*) exit 0 ;;
  "config get -h github.com user") echo kulesh ;;
  "api user/orgs --jq .[].login") [ -e "$ORGS_DOWN" ] && exit 1; echo acme ;;
esac
STUB
    chmod +x "$STUBS/gh"
    export ORGS_DOWN=$TARGET/orgs-down
    preview
    grep -q '"~/dev/acme"' "$TARGET/.config/mise/conf.d/trust.toml"
    touch "$ORGS_DOWN"
    preview
    [ "$status" -eq 0 ]
    grep -q '"~/dev/acme"' "$TARGET/.config/mise/conf.d/trust.toml"
}

# A cloned repo's mise config can run commands, so only repos you or your
# GitHub orgs own load without asking; anyone else's clone asks first. mise
# reads the state bootstrap left where a Mac keeps it (as the preview does):
# the shared ~/dev/.mise.toml, a link, is trusted by a record there.
@test "your own and your orgs' projects load without a trust prompt; other owners' and other places ask" {
    cat > "$STUBS/gh" <<'STUB'
#!/bin/sh
case "$*" in
  "auth status"*) exit 0 ;;
  "config get -h github.com user") echo Kulesh ;;
  "api user/orgs --jq .[].login") echo Acme ;;
  *) echo "gh $*" ;;
esac
STUB
    preview
    [ "$status" -eq 0 ]
    mkdir -p "$TARGET/dev/kulesh/app" "$TARGET/dev/acme/app" "$TARGET/dev/crmne/lib" "$TARGET/elsewhere"
    printf '[env]\nMINE = "loaded"\n' > "$TARGET/dev/kulesh/app/.mise.toml"
    printf '[env]\nORGS = "loaded"\n' > "$TARGET/dev/acme/app/.mise.toml"
    printf '[env]\nTHEIRS = "loaded"\n' > "$TARGET/dev/crmne/lib/.mise.toml"
    printf '[env]\nELSEWHERE = "loaded"\n' > "$TARGET/elsewhere/.mise.toml"
    in_target() {
        ( cd "$1" && HOME="$TARGET" MISE_CONFIG_DIR="$TARGET/.config/mise" \
          MISE_STATE_DIR="$TARGET/.local/state/mise" MISE_DATA_DIR="$TARGET/.data" MISE_CACHE_DIR="$TARGET/.cache" \
          MISE_OFFLINE=1 MISE_VERSION_CHECK=0 mise env 2>&1 )
    }
    run in_target "$TARGET/dev/kulesh/app"
    [[ "$output" == *"MINE=loaded"* ]]
    run in_target "$TARGET/dev/acme/app"
    [[ "$output" == *"ORGS=loaded"* ]]
    run in_target "$TARGET/dev/crmne/lib"
    [[ "$output" == *"not trusted"* ]]
    run in_target "$TARGET/elsewhere"
    [[ "$output" == *"not trusted"* ]]
}

@test "a project's .env doesn't load into the shell's environment" {
    preview
    mkdir -p "$TARGET/dev/kulesh/app"
    printf '[env]\nFROM_CONFIG = "1"\n' > "$TARGET/dev/kulesh/app/.mise.toml"
    printf 'PATH=/tmp/evil\nFROM_DOTENV=1\n' > "$TARGET/dev/kulesh/app/.env"
    run sh -c 'cd "$1" && HOME="$2" MISE_CONFIG_DIR="$2/.config/mise" MISE_TRUSTED_CONFIG_PATHS="$2/dev" MISE_STATE_DIR="$2/.state" MISE_DATA_DIR="$2/.data" MISE_CACHE_DIR="$2/.cache" MISE_OFFLINE=1 mise env' _ "$TARGET/dev/kulesh/app" "$TARGET"
    [ "$status" -eq 0 ]
    [[ "$output" == *"FROM_CONFIG"* ]]   # mise read the project; only .env stayed out
    [[ "$output" != *"FROM_DOTENV"* && "$output" != *"/tmp/evil"* ]]
}

# Gems that build against OpenSSL (openssl, for one, in a Rails app) can't
# find Homebrew's: it's keg-only. Every project under ~/dev tells Bundler
# where it is, and every Mac has it.
@test "Ruby gems that build against OpenSSL find Homebrew's, in every project" {
    preview
    mkdir -p "$TARGET/dev/kulesh/app"
    : > "$TARGET/dev/kulesh/app/.mise.toml"
    run sh -c 'cd "$1" && HOME="$2" MISE_CONFIG_DIR="$2/.config/mise" MISE_TRUSTED_CONFIG_PATHS="$2/dev" MISE_STATE_DIR="$2/.state" MISE_DATA_DIR="$2/.data" MISE_CACHE_DIR="$2/.cache" MISE_OFFLINE=1 mise env' _ "$TARGET/dev/kulesh/app" "$TARGET"
    [ "$status" -eq 0 ]
    [[ "$output" == *"BUNDLE_BUILD__OPENSSL='--with-openssl-dir=/opt/homebrew/opt/openssl@3'"* ]]
    grep -q '^"brew:openssl@3"' "$DOTFILES_ROOT/.mise.toml"
}

@test "reports a secret a project names that this Mac's Keychain lacks" {
    export KC_STORE=$(scratch)
    export PATH="$DOTFILES_ROOT/tests/fixtures:$PATH"
    printf 'v\n' | "$DOTFILES_ROOT/bin/.local/bin/secret" set HAVE_API_KEY
    mkdir -p "$TARGET/dev/kulesh/agent"
    cat > "$TARGET/dev/kulesh/agent/.mise.toml" <<'EOF'
[env]
HAVE_API_KEY = "{{ exec(command='secret get HAVE_API_KEY') }}"
NEED_API_KEY = "{{ exec(command='secret get NEED_API_KEY') }}"
EOF
    preview
    [ "$status" -eq 0 ]
    [[ "$output" == *"Missing secrets: NEED_API_KEY"* ]]
    [[ "$output" != *"Missing secrets:"*"HAVE_API_KEY"* ]]
}

@test "reports a secret an org names for all its repos" {
    export KC_STORE=$(scratch)
    export PATH="$DOTFILES_ROOT/tests/fixtures:$PATH"
    mkdir -p "$TARGET/dev/acme/tool"
    : > "$TARGET/dev/acme/tool/.mise.toml"
    cat > "$TARGET/dev/acme/mise.toml" <<'EOF'
[env]
ACME_API_KEY = "{{ exec(command='secret get ACME_API_KEY') }}"
EOF
    preview
    [ "$status" -eq 0 ]
    [[ "$output" == *"Missing secrets: ACME_API_KEY"* ]]
}

@test "finishes quietly when no project names a secret" {
    export KC_STORE=$(scratch)
    export PATH="$DOTFILES_ROOT/tests/fixtures:$PATH"
    preview
    [ "$status" -eq 0 ]
    [[ "$output" != *"ERROR"* ]]
    [[ "$output" != *"Missing secrets"* ]]
}

@test "links Homebrew's tap trust: all of kulesh/tap, only lumen from jnsahaj/lumen" {
    preview
    [ "$status" -eq 0 ]
    local trust=$TARGET/.config/homebrew/trust.json
    [ -L "$trust" ]
    [ "$trust" -ef "$DOTFILES_ROOT/homebrew/.config/homebrew/trust.json" ]
    run python3 -I -c 'import json, sys; t = json.load(open(sys.argv[1])); print(t["trustedtaps"], t["trustedformulae"])' "$trust"
    [ "$output" = "['kulesh/tap'] ['jnsahaj/lumen/lumen']" ]
}

# mise lives in ~/.local/bin and updates itself (mup: mise self-update). A
# Mac set up before had it from Homebrew, whose upgrades ran mise's own
# Homebrew code over its binary, and broke; it moves over once.
homebrew_mise() {   # Homebrew lists mise among its formulae
    printf '#!/bin/sh\n[ "$*" = "list --formula mise" ] && exit 0\nexit 1\n' > "$STUBS/brew"
    chmod +x "$STUBS/brew"
}

@test "a Homebrew mise moves to mise's own installer, then leaves Homebrew" {
    homebrew_mise
    preview
    [ "$status" -eq 0 ]
    [[ "$output" == *"would run: sh -c curl -fsSL https://mise.run | sh"*"would run: brew uninstall mise"* ]]
}

@test "with mise already in ~/.local/bin, only Homebrew's copy goes" {
    homebrew_mise
    mkdir -p "$TARGET/.local/bin"
    printf '#!/bin/sh\nexit 0\n' > "$TARGET/.local/bin/mise"
    chmod +x "$TARGET/.local/bin/mise"
    preview
    [ "$status" -eq 0 ]
    [[ "$output" != *"mise.run"* ]]
    [[ "$output" == *"would run: brew uninstall mise"* ]]
}

@test "without a Homebrew mise there's nothing to move" {
    printf '#!/bin/sh\nexit 1\n' > "$STUBS/brew"
    chmod +x "$STUBS/brew"
    preview
    [ "$status" -eq 0 ]
    [[ "$output" != *"mise.run"* && "$output" != *"brew uninstall"* ]]
}

@test "previews GitHub login over SSH when not authenticated" {
    preview
    [ "$status" -eq 0 ]
    # The keys come from the Secure Enclave (ADR-015), not from gh.
    [[ "$output" == *"would run: gh auth login --hostname github.com --git-protocol ssh --skip-ssh-key --scopes admin:public_key,admin:ssh_signing_key"* ]]
    [[ "$output" != *$'\ngh auth login'* ]]
}

@test "is safe to run twice, and the second run changes nothing" {
    preview
    [ "$status" -eq 0 ]
    preview
    [ "$status" -eq 0 ]
    [[ "$output" == *"all files are applied"* ]]
}

@test "a file already at a target stops the run before anything is linked" {
    local repo=$(repo_copy)
    local before=$(git -C "$repo" status --porcelain)
    echo "local" > "$TARGET/.gitconfig"
    preview "$repo"
    [ "$status" -ne 0 ]
    [ "$(cat "$TARGET/.gitconfig")" = "local" ]
    [ ! -e "$TARGET/.zshrc" ]
    [[ "$output" != *"would run: mise install"* ]]
    [ "$(git -C "$repo" status --porcelain)" = "$before" ]
}

@test "previews cloning own repos, skipping dotfiles and existing projects" {
    cat > "$STUBS/gh" <<'STUB'
#!/bin/sh
case "$1 $2" in
  "auth status") exit 0;;
  "repo list") printf 'kulesh/dotfiles\nkulesh/alpha\nkulesh/beta\n';;
esac
STUB
    mkdir -p "$TARGET/dev/kulesh/beta"
    preview
    [ "$status" -eq 0 ]
    [[ "$output" == *"would clone kulesh/alpha"* ]]
    [[ "$output" != *"would clone kulesh/beta"* ]]
    [[ "$output" != *"would clone kulesh/dotfiles"* ]]
}

# GitHub's host keys, as GitHub publishes them, are the only ones ssh
# accepts for github.com: nothing is trusted on first use, and rotated keys
# leave with the next run.
github_meta_stub() {   # github_meta_stub <host key lines, or "fail">
    printf '#!/bin/sh\ncase "$*" in\n  "auth status"*) exit 0 ;;\n' > "$STUBS/gh"
    if [ "$1" = fail ]; then
        printf '  "api meta"*) exit 1 ;;\n' >> "$STUBS/gh"
    else
        printf '  "api meta"*) printf "%%s\\n" %s ;;\n' "$1" >> "$STUBS/gh"
    fi
    printf 'esac\n' >> "$STUBS/gh"
    chmod +x "$STUBS/gh"
}

# ssh checks github.com against ~/.ssh/known_hosts.d/github alone, strictly.
# The file comes with the checkout, linked in the same step as the ssh
# config, so ssh never requires a file bootstrap hasn't written yet (Stryker
# couldn't pull, so never got to bootstrap). The keys are GitHub's published
# ones; bootstrap refreshes them through the link, and dsync shares a
# rotation.
@test "GitHub's host keys come with the checkout, linked where ssh checks them" {
    preview
    [ "$status" -eq 0 ]
    [ -L "$TARGET/.ssh/known_hosts.d/github" ]
    [ "$(readlink -f "$TARGET/.ssh/known_hosts.d/github")" = "$(readlink -f "$DOTFILES_ROOT/ssh/.ssh/known_hosts.d/github")" ]
    run ssh-keygen -lf "$TARGET/.ssh/known_hosts.d/github"
    [[ "$output" == *"SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU github.com (ED25519)"* ]]
    [[ "$output" == *"SHA256:p2QAMXNIC1TJYWeIOttrVc98/R1BUFWu3/LiyKgUfQM github.com (ECDSA)"* ]]
    [[ "$output" == *"SHA256:uNiVztksCsDhcc0u9e8BujQXVUpKZIDTMczCvj3tD2s github.com (RSA)"* ]]
    local block=$(sed -n '/^Host github.com/,/^Host /p' "$TARGET/.ssh/config")
    [[ "$block" == *"UserKnownHostsFile ~/.ssh/known_hosts.d/github"* ]]
    [[ "$block" == *"StrictHostKeyChecking yes"* ]]
}

# Bootstrap wrote a real file there before the keys came with the checkout.
@test "a host key file bootstrap wrote before gives way to the link" {
    mkdir -p -m 700 "$TARGET/.ssh/known_hosts.d"
    echo "github.com ssh-ed25519 AAAAOLD" > "$TARGET/.ssh/known_hosts.d/github"
    preview
    [ "$status" -eq 0 ]
    [ -L "$TARGET/.ssh/known_hosts.d/github" ]
}

# The link points into the checkout: a preview says what it would write, and
# only lines that are keys are ever written.
@test "a preview names the host keys it would record and writes none" {
    local before=$(cat "$DOTFILES_ROOT/ssh/.ssh/known_hosts.d/github")
    github_meta_stub "'ssh-ed25519 AAAAED' 'ecdsa-sha2-nistp256 AAAAEC'"
    preview
    [ "$status" -eq 0 ]
    [[ "$output" == *"would write 2 host keys for github.com"* ]]
    [ "$(cat "$DOTFILES_ROOT/ssh/.ssh/known_hosts.d/github")" = "$before" ]
}

@test "a failed or garbled host key fetch leaves the recorded keys as they were" {
    github_meta_stub fail
    preview
    [ "$status" -eq 0 ]
    [[ "$output" == *"Couldn't read GitHub's host keys"* ]]
    github_meta_stub "'gh api meta' 'not a key'"
    preview
    [[ "$output" == *"Couldn't read GitHub's host keys"* ]]
}

@test "a failed signing key fetch is reported, and bootstrap carries on" {
    cat > "$STUBS/gh" <<'STUB'
#!/bin/sh
case "$*" in
  "auth status"*) exit 0 ;;
  "api user/ssh_signing_keys"*) exit 1 ;;
  "repo list"*) echo kulesh/alpha ;;
esac
STUB
    chmod +x "$STUBS/gh"
    preview
    [ "$status" -eq 0 ]
    [[ "$output" == *"allowed_signers stays as it was"* ]]
    [[ "$output" == *"would clone kulesh/alpha"* ]]
}

# brew trust run on a Mac before the link existed leaves a real trust.json,
# which would stop the linking.
@test "a trust.json brew wrote with nothing extra gives way to the link" {
    mkdir -p "$TARGET/.config/homebrew"
    printf '{\n  "trustedformulae": ["kulesh/tap/tc", "jnsahaj/lumen/lumen"]\n}\n' > "$TARGET/.config/homebrew/trust.json"
    preview
    [ "$status" -eq 0 ]
    [ -L "$TARGET/.config/homebrew/trust.json" ]
    [ ! -e "$TARGET/.config/homebrew/trust.json.before-dotfiles" ]
}

# Claude Code adds a line to git's global ignore, making a real file where
# the link goes.
@test "a git ignore file another tool wrote, with nothing extra, gives way to the link" {
    mkdir -p "$TARGET/.config/git"
    printf '**/.claude/settings.local.json\n' > "$TARGET/.config/git/ignore"
    preview
    [ "$status" -eq 0 ]
    [ -L "$TARGET/.config/git/ignore" ]
    [ ! -e "$TARGET/.config/git/ignore.before-dotfiles" ]
}

@test "a git ignore file with lines of its own is kept aside, and they're named" {
    mkdir -p "$TARGET/.config/git"
    printf '.DS_Store\n*.orig\n' > "$TARGET/.config/git/ignore"
    preview
    [ "$status" -eq 0 ]
    [ -L "$TARGET/.config/git/ignore" ]
    grep -qx '[*].orig' "$TARGET/.config/git/ignore.before-dotfiles"
    [[ "$output" == *"*.orig"* ]]
}

# Pi reads ~/.pi/agent (getAgentDir in pi-coding-agent), singular.
@test "Pi's settings are linked where Pi reads them" {
    preview
    [ "$status" -eq 0 ]
    [ -L "$TARGET/.pi/agent/settings.json" ]
    [ -f "$TARGET/.pi/agent/settings.json" ]
    [ "$(readlink -f "$TARGET/.pi/agent/settings.json")" = "$(readlink -f "$DOTFILES_ROOT/pi/.pi/agent/settings.json")" ]
}

# Pi writes its own settings.json when it first runs, where the link goes.
@test "a settings.json Pi wrote is kept aside, the repo's is linked, and the run goes on" {
    mkdir -p "$TARGET/.pi/agent"
    printf '{"defaultModel": "mine"}\n' > "$TARGET/.pi/agent/settings.json"
    preview
    [ "$status" -eq 0 ]
    [ -L "$TARGET/.pi/agent/settings.json" ]
    grep -q '"mine"' "$TARGET/.pi/agent/settings.json.before-dotfiles"
    [[ "$output" == *"settings.json.before-dotfiles"* ]]
}

@test "a trust.json with entries of its own is kept aside, and they're named" {
    mkdir -p "$TARGET/.config/homebrew"
    printf '{\n  "trustedtaps": ["acme/tools"]\n}\n' > "$TARGET/.config/homebrew/trust.json"
    preview
    [ "$status" -eq 0 ]
    [ -L "$TARGET/.config/homebrew/trust.json" ]
    grep -q acme/tools "$TARGET/.config/homebrew/trust.json.before-dotfiles"
    [[ "$output" == *"acme/tools"* ]]
}

@test "creates ~/.ssh as a private real directory, with our settings in a real config file" {
    preview
    [ "$status" -eq 0 ]
    [ -d "$TARGET/.ssh" ]
    [ ! -L "$TARGET/.ssh" ]
    [ "$(mode "$TARGET/.ssh")" = "700" ]
    [ -f "$TARGET/.ssh/config" ]
    [ ! -L "$TARGET/.ssh/config" ]
    grep -q "Include ~/.config/colima/ssh_config" "$TARGET/.ssh/config"
    [ "$(( 0$(mode "$TARGET/.ssh/config") & 022 ))" -eq 0 ]
}

@test "lines other tools add to ~/.ssh/config survive the next run" {
    preview
    [ "$status" -eq 0 ]
    echo "Include ~/.orbstack/ssh/config" >> "$TARGET/.ssh/config"
    preview
    [ "$status" -eq 0 ]
    grep -q "Include ~/.orbstack/ssh/config" "$TARGET/.ssh/config"
    [ "$(grep -c "Include ~/.config/colima/ssh_config" "$TARGET/.ssh/config")" -eq 1 ]
}

# Apple's /etc/ssh/crypto.conf moves ecdh-sha2-nistp256 to the front of
# KexAlgorithms (^), so macOS's ssh skips post-quantum key exchange with
# almost every server. Every host prefers the hybrids; GitHub allows only
# them. ssh takes the first value it reads, so GitHub's block comes first.
@test "every other host prefers post-quantum key exchange, after GitHub's stricter block" {
    preview
    [ "$status" -eq 0 ]
    local config=$TARGET/.ssh/config
    local github=$(grep -n '^Host github.com' "$config" | cut -d: -f1)
    local all=$(grep -n '^Host \*$' "$config" | cut -d: -f1)
    [ -n "$github" ]
    [ -n "$all" ]
    [ "$github" -lt "$all" ]
    sed -n '/^Host \*$/,/^Host /p' "$config" | grep -qx "  KexAlgorithms ^mlkem768x25519-sha256,sntrup761x25519-sha512@openssh.com"
    if ssh -Q kex | grep -qx mlkem768x25519-sha256; then
        [ "$(HOME="$TARGET" ssh -G -F "$config" example.com | awk '$1 == "kexalgorithms" { print $2 }' | cut -d, -f1)" = mlkem768x25519-sha256 ]
        [ "$(HOME="$TARGET" ssh -G -F "$config" github.com | awk '$1 == "kexalgorithms" { print $2 }')" = "mlkem768x25519-sha256,sntrup761x25519-sha512@openssh.com" ]
    fi
}

@test "ssh signs in to GitHub with the enclave key first, through Apple's provider" {
    preview
    [ "$status" -eq 0 ]
    local block=$(sed -n '/^Host github.com/,/^Host /p' "$TARGET/.ssh/config")
    [[ "$block" == *"SecurityKeyProvider /usr/lib/ssh-keychain.dylib"* ]]
    [ "$(grep -m1 IdentityFile <<< "$block")" = "  IdentityFile ~/.ssh/id_enclave_auth" ]
    # Apple's UseKeychain looks each identity file up in the Keychain before
    # connecting, and hung there on an enclave handle (Orion, 2026-11-13).
    ! grep -q '^ *UseKeychain' <<< "$block" || false
}

@test "ssh config has no hardcoded home directory" {
    ! grep -q '/Users/' "$DOTFILES_ROOT/ssh/.ssh/config" || false
}

enclave_stubs() {   # a Mac with a Secure Enclave and no keys in it yet, logged in to GitHub
    printf '#!/bin/sh\n[ "$1" = list-ctk-identities ] && echo "Key Type Public Key Hash Prot Label"\nexit 0\n' > "$STUBS/sc_auth"
    printf '#!/bin/sh\n[ "$2" = user/ssh_signing_keys ] && echo "ssh-ed25519 AAAAsigning"\nexit 0\n' > "$STUBS/gh"
    chmod +x "$STUBS/sc_auth" "$STUBS/gh"
}

@test "previews making the auth key and the signing key in the Secure Enclave, and retiring the old key" {
    enclave_stubs
    mkdir -p -m 700 "$TARGET/.ssh"
    echo "ssh-ed25519 AAAAfile" > "$TARGET/.ssh/id_ed25519.pub"
    preview
    [ "$status" -eq 0 ]
    [[ "$output" == *"would make sure this Mac has a current auth key in the Secure Enclave"* ]]
    [[ "$output" == *"would make sure this Mac has a current sign key in the Secure Enclave"* ]]
    [[ "$output" == *"would ask to retire $TARGET/.ssh/id_ed25519"* ]]
    [[ "$output" == *"would write $TARGET/.config/git/allowed_signers"* ]]
    [[ "$output" != *"ssh-keygen -t ed25519"* ]]
}

@test "without a Secure Enclave, bootstrap makes no keys and says why" {
    command -v sc_auth >/dev/null && skip "this machine has sc_auth"
    printf '#!/bin/sh\nexit 0\n' > "$STUBS/gh"
    chmod +x "$STUBS/gh"
    preview
    [ "$status" -eq 0 ]
    [[ "$output" == *"No Secure Enclave keys"* ]]
    [[ "$output" != *"create-ctk-identity"* && "$output" != *"ssh-keygen -t"* ]]
}

@test "the linked git config signs commits that verify against allowed_signers" {
    command -v ssh-keygen >/dev/null || skip "ssh-keygen not installed"
    mkdir -p -m 700 "$TARGET/.ssh" "$TARGET/.config/git"
    # A file key stands in for the enclave key: git signs with the .pub.
    ssh-keygen -q -t ed25519 -N '' -f "$TARGET/.ssh/id_enclave_sign" -C test
    local email=$(git config -f "$DOTFILES_ROOT/git/.gitconfig" user.email)
    echo "$email namespaces=\"git\" $(cut -d' ' -f1,2 "$TARGET/.ssh/id_enclave_sign.pub")" > "$TARGET/.config/git/allowed_signers"
    local repo=$(scratch)
    git -C "$repo" init -q
    HOME="$TARGET" GIT_CONFIG_GLOBAL="$DOTFILES_ROOT/git/.gitconfig" git -C "$repo" commit -q --allow-empty -m signed </dev/null
    run env HOME="$TARGET" GIT_CONFIG_GLOBAL="$DOTFILES_ROOT/git/.gitconfig" git -C "$repo" verify-commit HEAD
    [ "$status" -eq 0 ]
    [[ "$output" == *"Good \"git\" signature for $email"* ]]
}

# Per-Mac files git should never offer to commit, in any repo: the
# sandbox marker workon -s writes, and macOS and editor droppings.
@test "git ignores the sandbox marker and macOS files in every repo" {
    preview
    local repo=$(scratch)
    git -C "$repo" init -q
    touch "$repo/.sandbox" "$repo/.DS_Store" "$repo/notes.md"
    run env -u XDG_CONFIG_HOME HOME="$TARGET" GIT_CONFIG_GLOBAL="$TARGET/.gitconfig" git -C "$repo" status --porcelain
    [ "$status" -eq 0 ]
    [ "$output" = "?? notes.md" ]
}

@test "the linked git config pushes HTTPS GitHub clones over SSH, and fetches anonymously" {
    local repo=$(scratch)
    git -C "$repo" init -q
    git -C "$repo" remote add origin https://github.com/kulesh/dotfiles.git
    export GIT_CONFIG_GLOBAL="$DOTFILES_ROOT/git/.gitconfig"
    [ "$(git -C "$repo" remote get-url --push origin)" = "git@github.com:kulesh/dotfiles.git" ]
    [ "$(git -C "$repo" remote get-url origin)" = "https://github.com/kulesh/dotfiles.git" ]
}

@test "every repo task is executable, or mise won't list or run it" {
    for task in "$DOTFILES_ROOT"/.mise/tasks/*; do
        [ -x "$task" ] || { echo "not executable: $task"; false; }
    done
}

# Keys would live inside the checkout; moving them is a decision for a person.
@test "refuses to run when ~/.ssh is a link into the repo, and changes nothing" {
    local repo=$(repo_copy)
    ln -s "$repo/ssh/.ssh" "$TARGET/.ssh"
    local before=$(git -C "$repo" status --porcelain)
    preview "$repo"
    [ "$status" -ne 0 ]
    [[ "$output" == *"SSH keys"* ]]
    [ -L "$TARGET/.ssh" ]
    [ ! -e "$TARGET/.zshrc" ]
    [ -f "$repo/ssh/.ssh/config" ]
    [ "$(git -C "$repo" status --porcelain)" = "$before" ]
}
