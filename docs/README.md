# mermaid.hx reference

## Installation

Use Steelix with Markdown grammar support. Put Mercat and GNU Coreutils
`timeout` on the editor's PATH. New Nix users can get Mercat from
[Numtide's llm-agents.nix](https://github.com/numtide/llm-agents.nix/blob/main/packages/mercat/package.nix).

With the helix-plugins-nix overlay and Home Manager module enabled, add this
attribute alongside your other plugins in a module with `pkgs` in scope.

```nix
programs.helix.plugins.mermaid =
  pkgs.callPackage /absolute/path/to/mermaid.hx/package.nix {
    inherit (pkgs.helixPlugins) buildHelixPlugin;
  };
```

Replace the path with your checkout's package.nix. For a pin, use a
non-flake input named `mermaid-hx` pointing at the desired Git revision,
pass `inputs` into the module and use `(inputs.mermaid-hx + "/package.nix")`
as the first argument of `callPackage`.

For a local cog, link the repository root as `$STEEL_HOME/cogs/mermaid`.
Load it from Helix's init.scm. The second expression is optional and shows
the defaults.

```scheme
(require "mermaid/mermaid.scm")
(mermaid-configure!
  (hash 'executable "mercat"
        'layout 'auto
        'mode 'inline
        'auto-render #f
        'debounce-ms 400
        'max-width 120))
```

Overrides merge after validation. Use a nonempty executable name or path
without flags. Layout accepts `auto`, `sugiyama`, `tree` or `force`.
Mercat 0.4.0 accepts these as compatibility options with no layout effect.
If upgrading from the popup release, change `'mode 'popup` to `'mode 'inline`
or omit the override. Popup mode opens a scrollable component for manual
render commands and only warms the cache in the background. Auto-render is a
Boolean, debounce is a nonnegative integer in milliseconds and maximum
width is an integer from 20 to 1000.

## Commands

| Command | Action |
| --- | --- |
| `:mermaid-preview` | Open a scrollable popup for the current block, preserving inline hints. |
| `:mermaid-render` | Render the block under the cursor, including either fence line. Keep other rendered diagrams. |
| `:mermaid-render-all` | Show complete blocks below their fences, reusing cached results. |
| `:mermaid-refresh` | Render all again, bypassing the cache. |
| `:mermaid-toggle` | Toggle background rendering for this view and document. |
| `:mermaid-clear` | Remove diagrams, cancel queued updates and disable automatic rendering in this view. |

Inline diagrams use virtual rows. Keep editing normally. An edit clears
manual hints in the active view. Toggle automatic rendering to redraw
after the debounce delay. Manual commands preserve the automatic preference.

In the popup use `j` and `k` to scroll vertically, `h` and `l` horizontally, and Escape
or `q` to close. The component consumes keys while visible. Typing while
a popup is pending cancels presentation and forwards the key.
The plugin installs no editor keys.

## Inline hint limitations

On [Steelix 6be323a8](https://github.com/mattwparas/helix/blob/6be323a8a3f018a13a7809bd922bb21bc0dcb297/helix-term/src/commands/engine/steel/mod.rs#L5577),
a multiline hint displays, but `add-inlay-hint` appends to a shared ordered
collection and returns a line range. Removal ignores the text and removes
every other-kind hint at the offset. ID removal empties the collection.
The plugin tracks anchors per document and split, removes by position
and restores diagrams in ascending order. A hint from another plugin
at the same position can disappear. LSP updates can replace diagrams.
Use `:mermaid-render-all` to restore them. Steel exposes the previous
text without individual edit operations. Cleanup estimates the changed
span as one replacement, so multi-cursor edits or ambiguous repeated text
can leave a displaced hint. Reopening the buffer resets its hints.

## Extraction and rendering

[The adapter](../mermaid.scm) walks the host Markdown syntax tree and
groups delimiter, language, body and continuation children by fence. It
converts UTF-8 byte offsets with `rope-byte->char` before slicing the
snapshot. [The model](../mermaid/model.scm) removes structural prefixes,
preserves relative indentation and computes anchors before CR/LF or at EOF.
Only complete, nonempty fences with the exact language token `mermaid`
(case insensitive) qualify. Backticks and tildes work inside quotes and lists.

[The renderer](../mermaid/renderer.scm) sends bare source to
`mercat --format plain --width N --layout auto` with the selected layout.
It strips leading whitespace for Mercat's header detection. Tested examples
cover graph and flowchart with directions, sequenceDiagram, classDiagram,
stateDiagram, stateDiagram-v2 and erDiagram. Mercat implements a subset
of Mermaid and can accept malformed labels. An unsupported family, parse
diagnostic, unsafe control character, empty result or echoed source produces
a local error in the preview.

- Inline mode reserves seven columns for the default gutter because Steelix
  exposes the full split rectangle. Custom gutters and soft wrapping can
  affect alignment. Widen the split if fewer than 20 columns remain.
- One render runs at a time. A second native thread drains stderr while the
  worker reads stdout. Limits are 4 KiB of UTF-8 input and 256 KiB per output
  stream. GNU `timeout -k 1s -- 3s` launches Mercat directly, sends TERM at
  three seconds and escalates to KILL after another second. Steel waits for
  the supervisor. Cancellation discards pending presentation. The running
  process can finish or reach its deadline. Steel's kill consumes the handle.
- Steelix 6be323a8 exposes no resize hook. While inline diagrams are present
  or automatic rendering is enabled, the plugin samples the focused split
  every 100 ms. After the width settles for `debounce-ms`, manual mode
  redraws just the requested fences, even if the cursor moved. Other splits
  catch up on focus. Widths above `max-width` share a cached layout. Increase
  the default cap of 120 to use more columns on a wide terminal.
  The change hook runs after syntax update. Each request carries view,
  document, generation, width, options and intent. Completion checks the
  current snapshot before display. Only the editor thread touches Helix.
- All-block commands process the first 64 blocks. Identical sources share
  work and retain separate positions. Up to 32 successful results are
  cached by source, width, layout, executable and resolved path. Use refresh
  after an in-place binary upgrade. Closed documents drop preferences.
  Steelix lacks a view-close hook, so split preferences age out of a
  64-entry list. A configuration reload recreates plugin state.

## Troubleshooting

For a scratch buffer or an unrecognized extension such as `.MD`, run
`:lang markdown`. Check for a closing delimiter, a supported header and a
valid direction. For `missing` or `missing-timeout`, check executable
availability in the editor environment. For `renderer`, try the same source
with Mercat's plain output and inspect stderr. Refresh after fixing the issue.

## Verification

Run `bash tests/run.sh` at the checkout root. The launcher creates temporary
cogs and runs Steel once. Model suites use synthetic captures. The Mercat
suite reports a skip when the binary is absent.

Verified on aarch64 Linux with Steel CLI 0.8.2, Mercat 0.4.0 and
Helix 25.07.1 (6be323a8, Cargo.lock lists steel-core 0.8.3 at b4c8eb61).
131 checks passed, including the real Mercat suite, with zero skips.

The local overlay build used the following command from the checkout.
Adjust the flake path for your machine.

```sh
nix build --offline --no-link --print-out-paths --impure --expr 'let inputs = (builtins.getFlake "/home/thatwhichisapple/.config/nix-config").inputs; pkgs = import inputs.nixpkgs { system = builtins.currentSystem; overlays = [ inputs.helix-plugins.overlays.default ]; }; in pkgs.callPackage ./package.nix { inherit (pkgs.helixPlugins) buildHelixPlugin; }'
```

The output contained cog.scm, mermaid.scm and the two nested runtime
modules. In an isolated profile, link that output as the mermaid cog, add
the require above to init.scm and open a disposable Markdown file.

```sh
env XDG_CONFIG_HOME=/tmp/mhx XDG_CACHE_HOME=/tmp/mhx/cache STEEL_HOME=/tmp/mhx/steel TERM=xterm-256color hx -v --log /tmp/mhx/log /tmp/mhx/m.md
```

Steelix checks used the real Markdown grammar and Mercat.

- Rendering the second fence before the first produced ordered inline
  diagrams. Repeating the command kept one copy. Preview dismissal restored
  the inline view. Clear, toggling off and editing removed virtual rows.

- A nested quote/list graph and a tilde sequence diagram rendered together.
  Duplicate graphs appeared twice. A text fence was ignored. Scrolling,
  Escape and q worked. Selection returned to the source and undo reported
  the oldest change on a fresh document.
- Unsaved label edits appeared in the preview. Saving produced exactly
  the intended bytes. A broken graph in a CRLF buffer showed a local error.
  Undo and inserting prose restored both diagrams. Removing the graph left
  the sequence diagram.
- Opening another document during refresh kept focus in that document.
  Closing the split returned to the first buffer. A missing executable
  produced local errors and reconfiguring it restored diagrams.

Live LSP hint collisions, soft wrapping of virtual lines, hard timeout
escalation and deletion precisely during a running child remain unverified.
The standalone tests cover timeout status handling with an injected runner.
