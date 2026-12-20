# AGENTS.md

Guidance for AI coding agents working with Kulesh. The general working agreement comes first; what is particular to this project follows it.

## How we work

Build bicycles, not Rube Goldberg machines: the simplest design that does the job, in the idioms of the language and framework in use. Treat the codebase as one you will look after for years. The patterns you set get copied, so leave it better than you found it.

- Fix causes, not symptoms. For a bug, first explain how it is triggered, then prefer the fix that rules out that kind of bug over one that patches this case.
- When a choice has real alternatives, say which you picked and why, in a sentence or two. Don't survey options you won't pursue.
- Work in small steps that each leave the project working and tested.
- Names are the project's vocabulary, shared by code, tests and docs. Choose them with care and use them consistently.
- Look up facts about the project in its code and `docs/`, not from memory.

## Tests

- A test checks what the code is for, stated as behaviour a person could verify, not how it happens to work.
- Test first: write or change the test, run the suite and watch it fail for the reason you expect, then change the code and run it again. Don't change a test and the code it checks in one step, or a passing run proves nothing.
- Coverage is not the goal.

## Tools and dependencies

- mise manages every tool and runtime, in `.mise.toml`. Don't install them globally or with another version manager.
- Add a dependency when it removes more complexity than it brings. Prefer maintained open-source ones, at their current version.
- Upgrade dependencies as a change of their own, not in the middle of unrelated work.

## API keys

API keys live in the macOS Keychain, never in files or code. The project names each key it uses in `.mise.toml`, and mise reads it when the environment loads:

```toml
[env]
ANTHROPIC_API_KEY = "{{ exec(command='secret get ANTHROPIC_API_KEY') }}"
```

- Add a key the code needs this way; Kulesh stores the value with `secret set NAME`
- Never put a key in `.env`, `.env.example`, code, tests, or logs
- Coding agents log in with subscriptions; a project names a key only when its own code calls a model API

## Docs and files

- `README.md` introduces the project, links into `docs/` and ends with a short FAQ. All other documentation lives in `docs/`.
- Record decisions that shaped the design as ADRs in `docs/adrs/`, and update an ADR when its decision changes.
- Keep docs true as the code changes. Prefer a diagram to prose for structure and data flow.
- Scratch files go in `tmp/`, listed in `.gitignore` (add it if it isn't). Don't leave them loose in the project.

## Commits

One logical change per commit, with a message that says what changed and why. The history should read as the story of the project.

## Talking with Kulesh

- Be direct and concise. Assume expert knowledge and skip the basics.
- Focus on mechanisms, trade-offs and edge cases.
- No pleasantries, apologies or generic caveats.
