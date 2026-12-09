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

## Known issues

None as of 2026-12-08: the suite passes 18/18, including the
concurrent-edits race check (both peers' dumps byte-identical after
quiescence polling) and `:TeamtypeInfo` with a live peer cursor. Note
both peers run under the same system username here, so cursor names do
not distinguish them.

## What it checks

1. Daemon starts, `.teamtype/socket` appears.
2. Both peers show the initial file content.
3. Both peers connect (`Connected to Teamtype daemon!`).
4. Peer A edit propagates to peer B.
5. Peer B edit propagates to peer A.
6. Concurrent edits from both sides converge byte-for-byte (race check;
   buffer dumps via `:lua vim.fn.writefile(...)`, since `:w` is disabled
   by the plugin).
7. Remote cursor is visible to the peer (`:TeamtypeInfo` reports cursors).
8. `require("teamtype").status()` reports activity.
9. Daemon on-disk state contains both sides' edits.
10. Daemon accepts all messages; both editors stay connected.
