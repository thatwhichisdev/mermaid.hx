# mermaid.hx

Preview Mermaid fences in Markdown with [Mercat](https://github.com/tawago/mercat)
and Steelix. Render diagrams below their fences, including unsaved edits.

```mermaid
graph TD
  A --> B
```

Place the cursor on the block and run `:mermaid-render`, or use
`:mermaid-render-all` for every block. Run `:mermaid-clear` to hide them.

```text
┌───┐
│ A │
└─┬─┘
  │
  ▼
┌───┐
│ B │
└───┘
```

[Installation, popup preview and inline hint limitations](docs/README.md)
