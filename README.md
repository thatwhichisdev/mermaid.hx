# mermaid.hx

Preview Mermaid fences in Steelix, including unsaved edits.
[Choose a text renderer](docs/README.md#choosing-a-renderer) in your init.scm.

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
