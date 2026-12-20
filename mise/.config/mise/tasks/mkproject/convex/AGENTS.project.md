
## This project

A Next.js app (App Router) with a Convex backend: Convex Auth with passwords, Tailwind and shadcn/ui.

- Develop: `bunx convex dev` first, which generates `convex/_generated/` and pushes the functions, then `bun run dev`
- Check before committing: `bun run typecheck`, `bun run lint`
- The backend is in `convex/`: the schema in `schema.ts`, functions beside it. Never edit `convex/_generated/`.
- Queries and mutations work on the database alone. Calls to outside services go in actions.
- Convex functions read their secrets from the deployment's environment (`bunx convex env set NAME`), which `.mise.toml` doesn't reach
- Add UI components with `bunx shadcn@latest add <name>`, which puts them in `components/ui/`
