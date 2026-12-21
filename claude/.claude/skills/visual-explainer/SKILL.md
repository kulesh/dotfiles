---
name: visual-explainer
description: Use when Kulesh asks for an architecture diagram, a tutorial, an explainer, a walkthrough of how something works, or other visual documentation. Produces one self-contained HTML page designed like a well-made book, with figures, diagrams, simulations and animations in a pastel palette. Not for a quick answer in chat, or when a Markdown doc is asked for by name.
---

# Visual explainer

Kulesh wants explanations as a beautiful single-page HTML document, the book Dieter Rams would design: less, but better. Every element earns its place. Nothing decorates; everything explains.

## Before designing

- Read the code and `docs/` first. Every name in a diagram is a name in the code, and every arrow is a call, a message or a data flow that exists. An explainer that is beautiful and wrong is worse than none.
- Decide the reader's path: what they know at the start, what they should understand at the end, and the order of ideas between. That order is the table of contents.
- Pick the form per idea. Structure is a diagram, a sequence is an animation, behaviour under change is a simulation with controls, and a fact is a sentence. Don't animate what a still figure says as well.

## Structure

- One HTML file with inline CSS and JS, readable offline apart from web fonts. Libraries only when they earn it (D3 for a simulation, say), from a CDN with an exact version.
- A title page: title, one-sentence subtitle, date.
- A slim table of contents beside the text on wide screens (above it on narrow ones), marking the chapter in view.
- Chapters that read like a book: short paragraphs, a measure of about 65 characters, and numbered figures with captions (Figure 2.1) that the text refers to.
- Margin notes for asides, not footnotes.
- Code excerpts short and real, with the file path as a caption.

## Look

Colour, as CSS custom properties on `:root`. Pastels fill shapes; text is always ink, never pastel:

| Token | Light | Use |
|---|---|---|
| `--paper` | `#FAF8F4` | page |
| `--ink` | `#262626` | text, strokes |
| `--ink-soft` | `#6B6760` | captions, secondary text |
| `--rule` | `#E6E1D8` | hairlines, grid |
| `--sage` | `#C9DDCF` | fills |
| `--sky` | `#C8DCEB` | fills |
| `--apricot` | `#F3D5BE` | fills |
| `--lavender` | `#DAD3EC` | fills |
| `--butter` | `#F1E6B8` | fills |
| `--signal` | `#E2723A` | one accent: what to look at now, used sparingly |

Give the same roles a dark-mode set under `prefers-color-scheme: dark` (deep warm grey paper, light ink, the pastels darkened to keep contrast). Assign colours by meaning, the same colour for the same kind of thing in every figure, with a legend where it isn't obvious.

Type, from Google Fonts with system fallbacks:
- Text: Inter, `system-ui`, at 17–18px, line height 1.6
- Headings: Inter, tighter tracking, a modular scale of 1.25
- Code and labels in figures: IBM Plex Mono

Layout: a strict grid, generous white space, hairline rules instead of boxes and shadows. Corners square or barely rounded. Diagrams in hand-written inline SVG, so every line sits on the grid and labels never collide.

## Motion and simulation

- Animation shows change over time and nothing else: a request travelling the stack, state changing step by step.
- Simulations have plain controls: play, pause, step, reset, and sliders for the variables that matter, each labelled with its unit.
- Easing is calm (about 200–400ms). Nothing loops forever unless the reader starts it.
- `prefers-reduced-motion` gets still frames with step controls.

## Finish

- Check it in a browser with Playwright at a desktop width and a phone width (375px). Look at the screenshots, then fix overlaps, clipped labels, orphaned headings and low contrast. No console errors.
- Text contrast meets WCAG AA. Every SVG has a title and a description, and controls work from the keyboard.
- Save it where it belongs: `docs/<topic>.html` in a project, or `tmp/` for something throwaway. On a Mac, open it with `open`.
