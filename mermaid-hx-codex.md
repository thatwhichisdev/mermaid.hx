# Implement mermaid.hx in Steel Scheme

## Assignment for local Codex

Work in the mermaid.hx checkout. Implement, test and document a working Steelix plugin that displays Mercat’s Unicode diagrams immediately below Mermaid fences in Markdown. Run the checks and report the results. This is an implementation task. Start by reading the target repository’s instructions and inspecting its current contents. Preserve existing work.

The user already installed Mercat. Use the executable on PATH. Keep all plugin logic and all automated tests in Steel Scheme. Use the existing Markdown grammar. Leave the Markdown document, file, selection, undo history and dirty flag untouched by rendering. Work with unsaved text. Do not install tools globally, change the user's Nix configuration, publish, commit or push unless asked.

## Reference implementation and layout

Use [thatwhichisdev/tree.hx](https://github.com/thatwhichisdev/tree.hx) as the template. Inspect a sibling checkout if available. The reference reviewed was master, version 0.2.0-dev. Read its [development guide](https://github.com/thatwhichisdev/tree.hx/blob/master/AGENTS.md), [adapter](https://github.com/thatwhichisdev/tree.hx/blob/master/tree.scm), [model](https://github.com/thatwhichisdev/tree.hx/blob/master/tree/model.scm), [Nix package](https://github.com/thatwhichisdev/tree.hx/blob/master/package.nix) and [test runner](https://github.com/thatwhichisdev/tree.hx/blob/master/tests/run.scm). Follow its small modules, explicit inputs, naming and documentation style. Leave tree.hx unchanged.

| Path | Responsibility |
|---|---|
| README.md | Short overview, preview when real, one usage example and a link to the reference |
| docs/README.md | Installation, commands, options, architecture, supported diagrams, tests, troubleshooting and verified versions |
| AGENTS.md | Short guide to module boundaries, invariants and running checks |
| cog.scm | Package name 'mermaid, initial version 0.1.0-dev for a new repo, empty Scheme dependencies unless genuinely needed |
| package.nix | buildHelixPlugin with filtered runtime sources |
| mermaid.scm | Public commands, Helix imports, Tree-sitter, hooks, per-view state, scheduling and presentation |
| mermaid/model.scm | Pure block normalization, coordinate handling, configuration, render keys, state transitions and cache decisions |
| mermaid/renderer.scm | Mercat argument construction, process I/O, output normalization and structured results. No Helix imports |
| tests/run.sh | Isolated environment and launcher only |
| tests/run.scm | Explicitly require and invoke each suite, then print the total |
| tests/test-support.scm | Shared assertions, sample inputs, fake runner and deterministic event helpers |
| tests/test-*.scm | Focused suites listed below |

Match tree.hx’s root adapter and subdirectory. The adapter uses local imports such as `(require "mermaid/model.scm")`. Installed users load `(require "mermaid/mermaid.scm")`. Standalone tests use `(require "mermaid/mermaid/model.scm")`. Confirm these three paths from a clean cog installation. Skip tree-specific file watchers, scratch languages, Git operations, highlighting queries and keymaps. No custom native library or new standalone flake is needed.

## 1. Prove the editor and process APIs first

Record the actual Steel CLI, embedded Steel/Steelix revision if available, Mercat version and platform. Inspect the local bindings and `mercat --help`. Earlier research used [Steelix 6be323a8](https://github.com/mattwparas/helix/tree/6be323a8a3f018a13a7809bd922bb21bc0dcb297/helix-term/src/commands/engine/steel) and [Mercat v0.4.0](https://github.com/tawago/mercat/tree/v0.4.0). Treat these as references. Confirm signatures, event arguments, offset units and return types against the installed versions. Never invent a missing API.

Use an isolated editor configuration and disposable Markdown file. Keep any executable probe or test in Steel. Remove temporary public probe commands before delivery.

1. Insert a fixed multiline virtual hint at the end of the closing fence, just before its real line ending. Start the hint with one newline. Check the next prose line, EOF with and without a final newline, CRLF, Unicode, scrolling, soft wrapping, redraw and removal. Check a second hint and a split showing the same document. Compare buffer text, dirty flag, selection and undo history before and after. Confirm that hints survive long enough and can be removed selectively.
2. Inspect `add-inlay-hint`, `remove-inlay-hint` and the formatter. On the reference revision, removal matches the character index and ignores the supplied text. A returned line range is not a unique plugin handle. Check for conflicting hints, ordering constraints and LSP refresh behavior. Never clear the full hint collection, remove a foreign annotation or change global LSP settings. If safe ownership cannot be established, use the fallback below.
3. Prove a Steel process can pass literal UTF-8 stdin, close it, collect stdout and stderr separately and observe completion without blocking the editor. Use a small valid graph and an invalid example. Check how Mercat reports unsupported input, including successful exits that echo source. Verify cancellation and cleanup support.
4. Verify Tree-sitter access to the outer Markdown tree, the current view’s usable text width and stable document/view identity. Inspect the actual tree for nested fences. Check if a version counter or change event is available. Use a plugin generation counter when needed.

**Fallback decision.** Inline is the primary deliverable. If virtual lines are unsafe or unusable, implement a read-only, dismissible Steelix component using the same rendered data. Use the component API, clip to the available rectangle, allow scrolling, close on Escape or q and restore focus. Never insert generated text into the real document. Identify the exact limitation and report inline as incomplete. If interactive checks cannot run, label them unverified and still complete all testable layers. Avoid claiming a limitation based only on the absence of a local TUI.

## 2. Public behavior

Export commands using the same top-level provide pattern as tree.hx. Scope visibility and pending work to the document/view pair. Do not bind keys by default.

| Command | Behavior |
|---|---|
| :mermaid-toggle | Enable or disable automatic previews for this view. Disabling clears owned previews and invalidates pending results |
| :mermaid-render | Render the block containing the primary cursor, including either fence line. Give a short message outside a block |
| :mermaid-render-all | Reconcile all complete Mermaid blocks in this view, reusing valid cached results |
| :mermaid-clear | Remove owned previews and cancel pending updates. Stay clear until a manual render or explicit re-enable |
| :mermaid-refresh | Bypass cached results and render all current blocks once |
| :mermaid-preview | Open a scrollable preview of the current block without changing inline state |

Implement manual inline rendering first, then automatic refresh and the component. Manual commands work while automatic rendering is off and leave that preference unchanged. A manual preview must disappear when its source becomes stale. Repeated operations must be idempotent. Keep source visible. Source concealment, PNG, whole-document Markdown viewing, alternate backends and standalone .mmd support are outside this first release.

Support configuration through an exported Steel function. Example intended for init.scm after the require:

```scheme
(require "mermaid/mermaid.scm")
(mermaid-configure!
  (hash 'executable "mercat"
        'layout 'auto
        'mode 'inline
        'auto-render #t
        'debounce-ms 400
        'max-width 120))
```

Use these as proposed defaults once inline works. Merge partial overrides, validate before changing live state and reject unknown keys. Accept a nonempty executable path/name as one argument, layouts auto/sugiyama/tree/force as supported by the installed CLI, mode inline or popup, a Boolean flag, nonnegative integer delay and width 20–1000. Popup mode opens only on demand. Never steal focus on edit. Reconfiguration invalidates affected work without duplicating hooks. Document any differences.

## 3. Extract and place blocks

Use buffer language identity so .md, .MD and unsaved Markdown buffers work. Ignore unrelated languages. Query the host syntax tree. Start from [Helix’s Markdown injections](https://github.com/mattwparas/helix/blob/6be323a8a3f018a13a7809bd922bb21bc0dcb297/runtime/queries/markdown/injections.scm) and adapt this candidate to the actual Steel query interface.

```scheme
(fenced_code_block
  (info_string (language) @language)
  (code_fence_content) @body) @block
```

- Group captures by block. Filter the language token case-insensitively for an exact mermaid match. Confirm a matching closing fence actually exists. Handle tildes, long fences, info strings, CRLF, multiple adjacent blocks and nested Markdown containers. Skip incomplete, empty and unrelated blocks. Never capture examples inside a longer literal fence.
- Split editor-specific capture acquisition from pure processing. Pass a snapshot and explicit candidate ranges into the model. Represent each complete block with a source range, normalized payload and insertion anchor. Use half-open ranges consistently. Keep cursor containment separate from the render cache key.
- Tree-sitter commonly reports UTF-8 bytes. Helix hint positions are character indices. Verify the wrapper’s units and convert once against the original snapshot. Never compute anchors using normalized strings or display widths. Test Cyrillic, emoji and combining marks before the block.
- Anchor immediately after the closing delimiter line’s content and before its CR/LF, or at EOF. Preserve whitespace inside labels and relative indentation. Remove Markdown container prefixes and structural indentation only. Normalize line endings for the renderer after deriving original offsets.
- Reconcile obsolete anchors before painting. Render duplicates at every location while computing each unique result once. If the API requires sorted annotations, apply them in increasing order. Never use a stale offset to delete an unrelated hint.

## 4. Mercat process contract

Use [Mercat’s CLI](https://github.com/tawago/mercat/blob/v0.4.0/src/cli/help.zig), [input detection](https://github.com/tawago/mercat/blob/v0.4.0/src/core/mermaid/detect.zig) and [plain serializer](https://github.com/tawago/mercat/blob/v0.4.0/src/export/plain.zig). The installed binary is the runtime dependency. Do not invoke Nix per render.

Example process invocation for an 88-column view:

```text
mercat --format plain --width 88 --layout auto
```

- Spawn the executable directly with an argument vector. Feed only the diagram via stdin. No shell interpolation, command substitution, temporary diagram files, TUI or pager. Close stdin to signal EOF. Capture streams separately, drain both without deadlock and reap children. Bound input, output and runtime. Document the chosen limits and verified cancellation mechanism. Never pretend that dropping a callback terminates a child.
- Calculate width from usable text columns excluding gutters and reserved UI, capped by max-width. Below 20 columns defer preview and give a brief manual-command explanation. Recompute on resize. Avoid relying on the subprocess terminal size.
- Prefer bare Mermaid for recognized headers. Mercat checks indentation and direction for flowcharts. Verify whether wrapping ambiguous input in a safely sized Mermaid fence works better. Reject unsupported families cleanly. Validate graph/flowchart, sequenceDiagram, classDiagram, stateDiagram including -v2, and erDiagram against the installed version. Detection alone does not establish syntax coverage.
- Return a structured success or failure. Separate missing executable, usage error, renderer failure, timeout, oversize, unsupported input and empty or echoed output. Never show stderr as diagram content. Preserve box drawing, leading spaces and internal blank lines. Strip only the final record terminator as needed for placement. Reject unsafe control sequences. Do not trim diagram geometry.
- Keep failures local to a block. Remove obsolete output on invalid edits. Only retain a prior preview if it can be visibly marked stale and safely associated with that block. Avoid repeated notifications on each keystroke. A missing Mercat must leave Helix and other plugins usable.

## 5. Scheduling and state

Follow tree.hx’s native worker and delayed polling approach where supported. Inspect its `spawn-native-thread`, `thread-finished?`, `thread-join!` and `enqueue-thread-local-callback-with-delay` usage. The worker receives immutable data and runs the renderer. Only the editor thread reads or mutates Helix state. Join completed jobs only. Never run Mercat on the UI thread.

1. On eligible open or focus, reconcile the active view. On edits, immediately invalidate old generations and debounce a rescan for 400 ms by default. Check whether hooks run before or after the syntax tree updates. Use a delayed callback if necessary. A selection change alone should never spawn Mercat.
2. Keep a bounded in-memory cache keyed by normalized source, effective width, layout, renderer identity/version and other output-affecting options. Use structural equality or confirm the payload on hash hits. Keep placements separate from the shared output. Reuse unchanged results when surrounding prose moves. Coalesce duplicate in-flight work. Use one worker initially and replace obsolete queued work.
3. Tag each request with document ID, view ID, generation, source identity, width and options. Before painting verify all of them against current state, including focus and enabled/manual intent. Discard stale completions after edits, clear, disable, switch, close or reload. Reconcile on return to a view. Never paint into whichever buffer happens to have focus.
4. Handle resize through an available hook or lightweight active-view width check. Avoid repeating timers for inactive views. Bound queues and caches, clean closed views and stop polling completed jobs. Register hooks once. Keep an explicit distinction between redraw from cache and forced refresh.

## 6. Tests are written exclusively in Steel Scheme

Follow [tests/run.sh](https://github.com/thatwhichisdev/tree.hx/blob/master/tests/run.sh), [test-support.scm](https://github.com/thatwhichisdev/tree.hx/blob/master/tests/test-support.scm) and [test-render.scm](https://github.com/thatwhichisdev/tree.hx/blob/master/tests/test-render.scm). Bash may only create an isolated temporary STEEL_HOME, link cogs, change into a clean fixture directory, invoke Steel and clean up. No test logic, fixtures, fake executables or assertions in Bash, Python, Zig, Rust, Nix or another language. Use Steel strings for test data. Use injected Steel functions for fakes. Keep the standalone suite independent of Helix.

Link the repository root as `$STEEL_HOME/cogs/mermaid` and its tests directory as `$STEEL_HOME/cogs/tests`. Run `steel "$repo/tests/run.scm"` once. Every module exports a zero-argument test function. Explicitly require and invoke it in run.scm. Reuse the reference conventions for check, check-error and check-count. Fail on assertion errors with a nonzero status. Print the count and report any skipped integration checks separately.

Example suite structure for a proposed model function:

```scheme
(require "mermaid/mermaid/model.scm")
(require "tests/test-support.scm")
(provide test-width)

(define (test-width)
  (check (effective-width 150 120) 120 "cap at configured width")
  (check (effective-width 80 120) 80 "follow the active split")
  (check (effective-width 20 120) 20 "accept Mercat minimum")
  (check (effective-width 19 120) #f "defer in a narrow split"))
```

| Suite | Required checks |
|---|---|
| test-blocks.scm | Captured ranges, language filtering, delimiter variants, nested prefixes, incomplete fences, cursor boundaries, no accidental matching of examples |
| test-placement.scm | Unicode byte/character offsets, CRLF, EOF, adjacent blocks, duplicate source at different anchors, sorted cleanup and collision refusal |
| test-width.scm | Width limits, changed gutters, split resize, invalid config and unchanged state after rejected overrides |
| test-renderer.scm | Inject a runner recording executable, argv and exact stdin. Exercise spaces in paths, quotes, dollar signs, backticks, Unicode, plain output geometry, control bytes, failure kinds and output limits |
| test-cache.scm | Duplicate work coalesces, prose edits move anchors without rerender, option changes invalidate, failed output is never cached as success, forced refresh and eviction |
| test-lifecycle.scm | Drive pure transitions with a fake clock and explicit completions. Cover debounce, stale replies, two views, reload, focus loss, clear, toggle, manual commands and out-of-order completion. No wall-clock sleeps |
| test-mercat.scm | Use the production Steel process adapter with real Mercat. Exercise the recognized families, malformed and unsupported source, two widths, UTF-8 and literal stdin. Validate meaningful labels, actual transformation and absence of ANSI. Avoid brittle full snapshots of external layouts |

Run `bash tests/run.sh` from the repository root. The default run should exercise real Mercat when available. Allow the pure suite to run without it with an explicit skip report. For this user’s acceptance run, verify real Mercat was exercised. Do not silently pass a failed renderer as a skip. Distinguish model tests using synthetic captures from actual Tree-sitter integration.

## 7. Packaging and documentation

Mirror tree.hx’s `package.nix` with `{ buildHelixPlugin }:`, pname mermaid and the same version as cog.scm. Filter the source so only runtime Scheme modules and cog metadata are shipped. Verify the output contains the root adapter and both nested modules and excludes tests. Keep dependencies aligned with actual imports. Mercat is a PATH executable, not a Forge cog.

Document local Home Manager usage alongside existing plugins. In a module with pkgs in scope:

```nix
programs.helix.plugins.mermaid =
  pkgs.callPackage /absolute/path/to/mermaid.hx/package.nix {
    inherit (pkgs.helixPlugins) buildHelixPlugin;
  };
```

Explain how to replace the checkout path and how to use a pinned source. Use the existing helix-plugins-nix overlay. Show the init.scm require and optional configuration. Mention [Numtide’s Mercat package](https://github.com/numtide/llm-agents.nix/blob/main/packages/mercat/package.nix) for new users. Do not reinstall Mercat or overwrite other plugin entries. Verify package evaluation and build with the available overlay when possible. No system activation.

## 8. Acceptance and handoff

Perform a separate hands-on Steelix check in an isolated profile. Keep any automated editor checks in Steel. Record observations rather than presenting this checklist as executed tests.

- Open Markdown containing prose, two identical graphs, a sequence diagram, another language and Cyrillic before a fence. Render, repeat, clear and toggle. Check correct placement, no duplicates, no source changes and no foreign hint removal.
- Edit an unsaved graph rapidly, break and fix its syntax, move it by inserting prose and delete it while rendering. Confirm the latest result wins and the editor stays responsive.
- Resize a split, switch documents while a job runs, close a view and reopen the file. Verify independent widths, no leaked previews or focus jumps. Check popup dismissal and cursor restoration.
- Save and reopen. Compare on-disk bytes against the intended edits alone. Check dirty flag, undo, selection, scroll and LSP behavior. Exercise an unavailable executable and recovery.
- Run the Steel suite, inspect the Nix output and review the final diff. Keep docs and code in English. Follow Conventional Commits if the user separately requests commits.

Finish with a short summary of implemented commands, tested versions, exact verification commands, pass and skip counts, manual observations, installation lines and unresolved limitations. Distinguish an inline success from a component fallback. Never claim an unrun check passed.
