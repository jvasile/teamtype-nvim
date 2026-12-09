# Nvim plugin self-test: Nvim <-> Nvim via one Teamtype daemon

Runs one `teamtype share` daemon on dir A plus one `teamtype join`
daemon on dir B, and opens dir A's file in one terminal Nvim and dir
B's file in another (both using this repo's `nvim/` plugin) inside
tmux. The peers use separate on-disk dirs synced only via share/join,
so they can only converge through the editor protocol. Drives edits
from both sides, and checks convergence.

## Run

From the workspace root:

```sh
./nvim/tests/nvim_nvim.sh
./nvim/tests/nvim_nvim.sh --keep   # leave tmux session and temp dir for inspection
```

Requires: `teamtype`, `nvim`, `tmux`.

## Unit tests (no daemon)

`test_apply_edits.sh` runs eight headless cases, judging each result
against file semantics: seven against `apply_text_edits` (mirroring
`emacs/tests/test_apply_edits.el` case-for-case) and one end-to-end
through `changetracker.apply_delta`. The end-to-end case pins the
trailing-newline race: the newline must live in `'eol'`, not as an extra
empty last line. Currently 8/8 pass.

## Known issues

None as of 2026-12-08: the suite passes 17/17, including the
concurrent-edits race check (both peers' dumps byte-identical after
quiescence polling) and `:TeamtypeInfo` with a live peer cursor. Note
both peers run under the same system username here, so cursor names do
not distinguish them.

## What it checks (same 17 checks in all three suites)

1. Share daemon prints join code.
2. Parsed join code.
3. Dir A daemon socket appears.
4. Dir B daemon socket appears.
5. Join populates dir B.
6. Peer A shows initial content.
7. Peer B shows initial content.
8. Peer A ready (managed mode / daemon connection).
9. Peer B ready (managed mode / daemon connection).
10. Peer A edit propagates to peer B (top insert `PEER-A-LINE`).
11. Peer B edit propagates to peer A (bottom append `PEER-B-LINE`).
12. Both buffers dumped for comparison.
13. Concurrent edits converge (dumps identical; quiescence polling).
14. Peer B observes peer A's cursor.
15. Both on-disk dirs contain both edits and agree.
16. Daemons accepted all messages.
17. Both editors stayed connected.

Buffer contents are dumped without using `:w` (disabled by the Nvim
plugin) via `:lua vim.fn.writefile(...)`.

## Files

- `nvim/tests/nvim_nvim.sh` - the self-test harness (executable).
- `nvim/tests/minimal_init.lua` - minimal init: adds `nvim/` to
  runtime path, disables swapfiles (both peers open the same file).
- `nvim/tests/test_apply_edits.sh` + `test_apply_edits.lua` - headless
  trailing-newline unit tests for `apply_text_edits` (exit 1 on
  failure).
