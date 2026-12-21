
## This project

A Bun workspace: a library in `packages/core` (built with tsup, ESM and CJS), and an Ink terminal UI in `packages/cli` that uses it. Biome lints and formats; Vitest tests.

- Use `bun`, never npm or yarn. `bun run --filter @<project-name>/core <script>` runs one package's script.
- Run: `bun run dev`
- Test: `bun run test:run`. Plain `bun run test` starts watch mode and never exits.
- Check before committing: `bun run lint` (`lint:fix` to fix), `bun run typecheck`
- The CLI uses core's build in `packages/core/dist`: after changing core, `bun run build` before running the CLI
- Biome's rules are in `biome.json`. Don't add Prettier or ESLint.
