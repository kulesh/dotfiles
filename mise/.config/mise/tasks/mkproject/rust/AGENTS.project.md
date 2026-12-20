
## This project

A Cargo workspace: the library crate `<project-name>-lib` in `lib/`, and the binary crate `<project-name>-bin` in `bin/`, which uses it.

- Run: `cargo run -p <project-name>-bin`
- Test: `cargo nextest run`, plus `cargo test --doc` for doctests, which nextest skips
- Check before committing: `cargo fmt`, `cargo clippy --all-targets`
- Errors: `thiserror` in the library, `anyhow` in the binary, and no `unwrap()` or `expect()` in library code
