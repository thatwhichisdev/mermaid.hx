# Development guide

Use fff for repository searches, including the directory or module in the
first query and definitions_only for declarations. Use Context Mode for
large outputs and repeated searches. Keep commands unprefixed.

- Keep Helix calls and view state in [mermaid.scm](mermaid.scm). Read the
  outer Markdown tree and convert byte offsets against the same rope.
  Never edit a document. Track inline positions per document and view.
  Steelix removes all other-category hints at a position, so limit cleanup
  to tracked anchors and their mapped positions after edits.
- Keep [mermaid/model.scm](mermaid/model.scm) pure. Use half-open character
  ranges and keep placement independent of the render key.
- Keep command template validation and expansion in
  [mermaid/providers.scm](mermaid/providers.scm). Keep renderer-specific flags
  in user configuration and examples. Keep shared process handling
  in [mermaid/renderer.scm](mermaid/renderer.scm). Run commands on a worker
  with literal stdin, bounded streams and a deadline.
- Run `bash tests/run.sh`. Add Steel suites to [tests/run.scm](tests/run.scm)
  with explicit requires and calls. Check the component separately in an
  isolated Steelix profile. Record verification limits in [docs](docs/README.md).

Keep the cog and Nix versions aligned. Use Conventional Commits when asked
to commit.
