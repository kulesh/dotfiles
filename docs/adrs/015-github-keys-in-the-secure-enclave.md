# ADR-015: GitHub keys live in the Secure Enclave

**Status:** Accepted
**Date:** 2026-11-13; revisited 2026-12-03 (the NSA advisory, below)

## Context

Each Mac had one SSH key, `~/.ssh/id_ed25519`, registered on GitHub twice: to sign in (push, fetch, clone) and to sign commits. Its passphrase sat in the Keychain so agents could sign without a prompt. The key was a file: anything that could read the home folder, a malicious install script or a leaked backup, could copy it and use it from anywhere, for as long as it stayed registered.

macOS (26 and later) can make SSH keys inside the Secure Enclave: `sc_auth create-ctk-identity` makes the key, and OpenSSH reaches it through Apple's provider, `/usr/lib/ssh-keychain.dylib`. The private key never leaves the chip. On disk there's only a handle, useless on any other Mac. A spike on macOS 27.2.1 (`tests/spike/secure-enclave-check.zsh`) showed:

- keys without Touch ID (`-t none`) work; `ssh-keygen -w <provider> -K` exports a handle per key, named after its label
- ssh-agent takes a handle, and git signs through the agent, inside the `workon -s` sandbox as well
- two keys made in the same second fail ("Failed to create certificate") while `sc_auth` still exits 0
- each key carries a certificate valid for one year; nothing documents what happens when it lapses

## Decision

**Two keys per Mac, both in the Secure Enclave, neither behind Touch ID.**

| | Auth key | Signing key |
|---|---|---|
| Enclave label | `ssh-auth-<date>` | `ssh-sign-<date>` |
| Handle | `~/.ssh/id_enclave_auth` | `~/.ssh/id_enclave_sign` |
| Used by | `~/.ssh/config`: `IdentityFile`, `SecurityKeyProvider` | `.gitconfig`: `signingkey = ~/.ssh/id_enclave_sign.pub`, through the agent |
| On GitHub | `<host> enclave`, authentication | `<host> enclave signing`, signing |
| When replaced | the old one is removed from GitHub | the old one stays on GitHub |

- **Two keys, because the jobs differ.** The auth key is used in bulk and in the background (`updateproject <org>/` makes dozens of connections; `dsync` runs unattended) and can be replaced at any time. A signing key must stay registered on GitHub for good: removing it turns every commit it signed Unverified. With one key, cutting a lost Mac's access would also cost its commits their badge. With two, its auth key goes and its signing key stays, still verifying old commits and unable to sign new ones, since it never left that Mac.
- **No Touch ID.** Agents make nearly every commit, so a signing prompt would fire on almost every one, and an auth prompt would stall bulk fetches. What the enclave protects against, a key copied off the Mac, needs no prompt. Something running as you can still use the keys while it runs; it can't take them away.
- **One pair per Mac.** Enclave keys can't be copied, so each Mac makes its own. `allowed_signers` holds every signing key registered on GitHub, so each Mac verifies the others' commits.
- **P-256 elliptic curve.** It's the only key type that works end to end: the enclave makes P-256 or P-384 keys, OpenSSH's hardware-backed types are `sk-ecdsa-sha2-nistp256` and `sk-ssh-ed25519`, and GitHub takes those two. See the 2026-12-03 section for what this now costs.
- **Post-quantum where it exists: the connection.** What a future quantum computer could use from a recording is the session key, so `~/.ssh/config` allows only hybrid post-quantum key exchange with GitHub (`mlkem768x25519-sha256`, `sntrup761x25519-sha512@openssh.com`), which GitHub negotiates already. An attacker in the path can't push the connection back to a classical exchange. Every other host prefers the same hybrids with classical as the fallback (`Host *`, `KexAlgorithms ^mlkem768x25519-sha256,...`): Apple's `/etc/ssh/crypto.conf` moves `ecdh-sha2-nistp256` to the front, so macOS's ssh otherwise skips post-quantum with almost every server. The `Host *` block follows GitHub's, since ssh takes the first value it reads.
- **GitHub's host keys, as published.** ssh checks github.com against `~/.ssh/known_hosts.d/github` alone, strictly: nothing is trusted on first use. The file is in the repo (`ssh/.ssh/known_hosts.d/github`, checked against GitHub's published fingerprints) and linked in the same step as the ssh config, so ssh never requires a file bootstrap hasn't written yet: on Stryker it had, `dsync` couldn't pull, and so never reached the bootstrap that would write it. Bootstrap refreshes the keys from `gh api meta` through the link, writing only lines that are keys, and `dsync` shares a rotation with the other Macs.
- **Renewed before the certificate lapses.** The label carries the creation date; bootstrap (and so `dsync`) replaces a key that is 11 months old: make the new one, export its handle beside the one in use, register it, prove it (an auth key signs in), swap it in, then retire the old one, found on GitHub by its key, not its title (titles repeat and change). Fixed handle names mean renewal changes no config.
- **Bootstrap trusts the listing, not `sc_auth`'s exit status**, and waits between two keys made in a row.
- **The old `id_ed25519` is retired once the enclave key signs in.** Bootstrap asks, at a terminal only, on every run until the answer is yes, saying that servers which accept the key stop accepting it. On yes it removes the key's authentication entry from GitHub, leaves its signing entry so its commits stay Verified, and deletes the files.
- **No `UseKeychain` in the ssh config.** Apple's option looks every identity file up in the Keychain before connecting, and it hung there on the enclave handle (Orion, 2026-11-13).

## 2026-12-03: the NSA advisory

The NSA advised an immediate move to post-quantum cryptography, and listed P-256 and EdDSA (by exclusion) among algorithms to inventory and replace; read with the joint statement, 256-bit elliptic curves (P-256, X25519, Ed25519) are likely weakened by a classical attack AI labs disclosed, "not an immediate and widespread threat" yet. RSA 3072 and P-384 are named as stopgaps, ML-DSA and ML-KEM as the destination ([Filippo Valsorda's reading](https://words.filippo.io/nsa-advisory/)).

| Where | What we use | Effect |
|---|---|---|
| Key exchange with GitHub | `mlkem768x25519-sha256` | Unaffected: a hybrid holds while either half does, and ML-KEM is fine |
| GitHub's host key | ed25519, ecdsa (P-256) or rsa accepted | An attacker who breaks 256-bit curves could impersonate github.com; GitHub also has a 3072-bit RSA host key, so ssh can accept only that |
| Our auth and signing keys | P-256 in the enclave | The enclave stops copying, not a break from the public key, which GitHub publishes |

**Decision: keep the enclave keys for now, move to post-quantum keys once the chain supports them.** The replacement the advisory points to, `ssh-mldsa44-ed25519` (OpenSSH 10.6), is a file key, and GitHub doesn't accept it: its server's `server-sig-algs` lists no ML-DSA type. RSA file keys would trade a costly, targeted attack for the cheaper, familiar one of a copied file. An enclave-held post-quantum key needs Apple (ML-DSA identities from `sc_auth` and its SSH provider), OpenSSH (a hardware-backed ML-DSA key type; its hybrid is with Ed25519, which the enclave can't do) and GitHub (the new type, for sign-in and for signing). Check GitHub with `ssh -v -T git@github.com 2>&1 | rg server-sig-algs`.

What changes now: ssh accepts only GitHub's RSA host key, once a run against GitHub confirms it (`HostKeyAlgorithms rsa-sha2-512,rsa-sha2-256`).

## Consequences

- A stolen disk, backup or home folder yields no usable GitHub key
- A Mac that dies takes its keys with it; nothing to recover, as every Mac has its own pair and GitHub access is per Mac
- GitHub lists two keys per Mac, plus one signing key for each renewal; old signing keys accumulate by design
- The sandbox reads the two `.pub` files and nothing else in `~/.ssh` that's secret; signing goes through the agent, as before
- `ssh-keygen -K` asks for a PIN when exporting a handle; pressing Enter answers it (enclave keys have none)
- Every commit on `main` is signed, and a ruleset requires it: Macs sign their own; a cloud session, which has no enclave and no key worth storing, lands its work as squash-merged PRs, whose commits GitHub signs
- Commits signed with a P-256 key are weaker evidence if P-256 falls; that is true of every commit signed so far, and changes only with ML-DSA signing keys
- This file was out of git until 2026-12-03: `.gitignore`'s `*keys*` matched its name; the pattern now names key files only, and a test checks the repo's own files aren't ignored
