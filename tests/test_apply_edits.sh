#!/usr/bin/env bash
# Focused regression tests for trailing-newline handling in
# teamtype.lsp_util.apply_text_edits.
#
# No daemon, no tmux: each case builds a buffer, applies one LSP-style
# edit, and judges the result against FILE SEMANTICS (the edit applied
# to the file text). Any mismatch means the apply step is unfaithful
# for that op shape, which is exactly what the cross-editor race check
# in nvim_nvim.sh tripped over (spurious trailing blank line).
#
# Run: ./nvim/tests/test_apply_edits.sh   (exit 1 on any failure)
set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

exec nvim --clean --headless -l "$SCRIPT_DIR/test_apply_edits.lua"
