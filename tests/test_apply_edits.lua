-- Focused regression tests for trailing-newline handling in
-- teamtype.lsp_util.apply_text_edits.
--
-- No daemon, no tmux: each case builds a buffer, applies one LSP-style
-- edit, and judges the result against FILE SEMANTICS (the edit applied
-- to the file text). Run via test_apply_edits.sh.
local script_dir = debug.getinfo(1, "S").source:match("@(.*/)")
vim.opt.runtimepath:prepend(script_dir .. "../")

local LU = require("teamtype.lsp_util")

local failures = 0
local total = 0

local function run(name, lines, eol, edits, expected)
    total = total + 1
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].eol = eol
    local ok, err = pcall(LU.apply_text_edits, edits, buf, "utf-32")
    local got = vim.api.nvim_buf_get_lines(buf, 0, -1, true)
    vim.api.nvim_buf_delete(buf, { force = true })
    if ok and vim.deep_equal(got, expected) then
        print("PASS: " .. name)
    else
        failures = failures + 1
        print("FAIL: " .. name)
        if not ok then
            print("  error: " .. tostring(err))
        end
        print("  expected: " .. vim.inspect(expected))
        print("  got:      " .. vim.inspect(got))
    end
end

local function ins(line, char, text)
    return {
        range = {
            start = { line = line, character = char },
            ["end"] = { line = line, character = char },
        },
        newText = text,
    }
end

local function run_seq(name, lines, eol, edits, expected)
    total = total + 1
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].eol = eol
    local ok, err = pcall(function()
        for _, e in ipairs(edits) do
            LU.apply_text_edits({ e }, buf, "utf-32")
        end
    end)
    local got = vim.api.nvim_buf_get_lines(buf, 0, -1, true)
    vim.api.nvim_buf_delete(buf, { force = true })
    if ok and vim.deep_equal(got, expected) then
        print("PASS: " .. name)
    else
        failures = failures + 1
        print("FAIL: " .. name)
        if not ok then
            print("  error: " .. tostring(err))
        end
        print("  expected: " .. vim.inspect(expected))
        print("  got:      " .. vim.inspect(got))
    end
end

-- 1. Past-end insert with trailing newline.
-- File "a\n" + insert "B\n" after EOF = "a\nB\n".
run(
    "past-end insert with trailing newline",
    { "a" },
    true,
    { ins(1, 0, "B\n") },
    { "a", "B" }
)

-- 2. In-bounds end-of-content insert with trailing newline.
-- File "a\n" + insert "B\n" at end of "a" = "aB\n\n".
run(
    "in-bounds insert with trailing newline",
    { "a" },
    true,
    { ins(0, 1, "B\n") },
    { "aB", "" }
)

-- 3. Multi-line insert ending with newline at past-end.
-- File "a\n" + insert "B\nC\n" after EOF = "a\nB\nC\n".
run(
    "past-end multi-line insert with trailing newline",
    { "a" },
    true,
    { ins(1, 0, "B\nC\n") },
    { "a", "B", "C" }
)

-- 4. Past-end insert without trailing newline (control).
-- File "a\n" + insert "B" after EOF = "a\nB".
run(
    "past-end insert without trailing newline",
    { "a" },
    true,
    { ins(1, 0, "B") },
    { "a", "B" }
)

-- 5. Peer-typed line plus Enter at EOF (cross-editor race shape).
-- File "line two\n" + insert "RACE-EMACS \n" after EOF.
run(
    "past-end line plus newline at EOF",
    { "line two" },
    true,
    { ins(1, 0, "RACE-EMACS \n") },
    { "line two", "RACE-EMACS " }
)

-- 6. Same text inserted at end of content instead of past-end.
-- File "line two\n" + insert at end of "line two".
run(
    "in-bounds line plus newline at end of content",
    { "line two" },
    true,
    { ins(0, 8, "RACE-EMACS \n") },
    { "line twoRACE-EMACS ", "" }
)

-- 7. Exact op stream the daemon broadcast to Nvim during a failed
-- cross-editor race (logged 2026-12-08). Applied in order to Nvim's
-- pre-receive buffer, file semantics says the result keeps a trailing
-- empty line -- which is what Nvim produced, and which the daemon's
-- own persisted truth does NOT contain. So apply_text_edits is
-- faithful here; the non-convergence is in the daemon's broadcast
-- content, not in either plugin's apply path. This test pins the
-- faithfulness; the harness race test tracks the incident.
run_seq(
    "logged cross-editor race stream applies faithfully",
    { "PEER-A-LINE", "line one", "line two", "PEER-B-LINE", "RACE-B ", "" },
    true,
    {
        ins(6, 0, "R"),
        ins(6, 1, "AC"),
        ins(6, 3, "E"),
        ins(6, 4, "-A"),
        ins(6, 6, " "),
        ins(6, 6, "\n"),
        {
            range = {
                start = { line = 7, character = 0 },
                ["end"] = { line = 7, character = 1 },
            },
            newText = "",
        },
    },
    { "PEER-A-LINE", "line one", "line two", "PEER-B-LINE", "RACE-B ", "", "RACE-A", "" }
)

-- 8. End-to-end apply_delta: the daemon's trailing-newline race stream
-- must leave the buffer representing the daemon's content exactly. The
-- trailing newline belongs in 'eol'; an explicit empty last line would
-- add one newline too many. This is the regression test for the extra
-- blank line seen in the cross-editor race.
local changetracker = require("teamtype.changetracker")

local function tt_ins(line, char, text)
    return {
        range = {
            start = { line = line, character = char },
            ["end"] = { line = line, character = char },
        },
        replacement = text,
    }
end

local function file_text(buf)
    local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    local text = table.concat(lines, "\n")
    if vim.bo[buf].eol then
        text = text .. "\n"
    end
    return text
end

total = total + 1
do
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(
        buf,
        0,
        -1,
        false,
        { "PEER-A-LINE", "line one", "line two", "PEER-B-LINE", "RACE-B ", "" }
    )
    vim.bo[buf].eol = true
    local deltas = {
        tt_ins(6, 0, "R"),
        tt_ins(6, 1, "AC"),
        tt_ins(6, 3, "E"),
        tt_ins(6, 4, "-A"),
        tt_ins(6, 6, " "),
        tt_ins(6, 6, "\n"),
        {
            range = {
                start = { line = 7, character = 0 },
                ["end"] = { line = 7, character = 1 },
            },
            replacement = "",
        },
    }
    local ok, err = pcall(function()
        for _, d in ipairs(deltas) do
            changetracker.apply_delta(buf, { d })
        end
    end)
    local got = file_text(buf)
    vim.api.nvim_buf_delete(buf, { force = true })
    local expected = "PEER-A-LINE\nline one\nline two\nPEER-B-LINE\nRACE-B \n\nRACE-A\n"
    if ok and got == expected then
        print("PASS: apply_delta keeps the trailing newline in eol")
    else
        failures = failures + 1
        print("FAIL: apply_delta keeps the trailing newline in eol")
        if not ok then
            print("  error: " .. tostring(err))
        end
        print("  expected: " .. vim.inspect(expected))
        print("  got:      " .. vim.inspect(got))
    end
end

-- 9. Applying a past-end edit to a non-current buffer must clear 'eol' on
-- that buffer, not on the current buffer.
total = total + 1
do
    local previous_buf = vim.api.nvim_get_current_buf()
    local current_buf = vim.api.nvim_create_buf(true, false)
    vim.api.nvim_buf_set_lines(current_buf, 0, -1, false, { "current" })
    vim.bo[current_buf].eol = true
    vim.api.nvim_set_current_buf(current_buf)

    local target_buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(target_buf, 0, -1, false, { "a" })
    vim.bo[target_buf].eol = true

    local ok, err = pcall(LU.apply_text_edits, {
        {
            range = {
                start = { line = 0, character = 0 },
                ["end"] = { line = 1, character = 0 },
            },
            newText = "",
        },
    }, target_buf, "utf-32")

    local target_eol = vim.bo[target_buf].eol
    local current_eol = vim.bo[current_buf].eol
    vim.api.nvim_set_current_buf(previous_buf)
    vim.api.nvim_buf_delete(current_buf, { force = true })
    vim.api.nvim_buf_delete(target_buf, { force = true })

    if ok and not target_eol and current_eol then
        print("PASS: past-end edit clears only the target buffer eol")
    else
        failures = failures + 1
        print("FAIL: past-end edit clears only the target buffer eol")
        if not ok then
            print("  error: " .. tostring(err))
        end
        print("  expected target eol: false, current eol: true")
        print("  got target eol: " .. tostring(target_eol) .. ", current eol: " .. tostring(current_eol))
    end
end

-- 10. apply_delta must clean up 'eol' and clear ignore_edits if applying the
-- edit throws.
total = total + 1
do
    local changetracker = require("teamtype.changetracker")
    local lsp_util = require("teamtype.lsp_util")
    local original_apply = lsp_util.apply_text_edits

    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "a" })
    vim.bo[buf].eol = true

    local sent = {}
    changetracker.track_changes(buf, { "a", "" }, function(delta)
        table.insert(sent, delta)
    end)

    lsp_util.apply_text_edits = function()
        error("intentional test failure")
    end
    local ok = pcall(changetracker.apply_delta, buf, {
        {
            range = {
                start = { line = 1, character = 0 },
                ["end"] = { line = 1, character = 0 },
            },
            replacement = "x",
        },
    })
    lsp_util.apply_text_edits = original_apply

    local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    local eol = vim.bo[buf].eol

    -- If ignore_edits was not restored, this user edit sends no delta.
    vim.api.nvim_buf_set_text(buf, 0, 0, 0, 0, { "z" })
    local got_lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    vim.api.nvim_buf_delete(buf, { force = true })

    if
        not ok
        and vim.deep_equal(lines, { "a" })
        and eol
        and #sent == 1
        and vim.deep_equal(got_lines, { "za" })
    then
        print("PASS: apply_delta cleans up after an apply error")
    else
        failures = failures + 1
        print("FAIL: apply_delta cleans up after an apply error")
        print("  expected failed apply, lines { 'a' }, eol true, one outgoing delta, lines { 'za' }")
        print(
            "  got failed apply="
                .. tostring(not ok)
                .. ", lines="
                .. vim.inspect(lines)
                .. ", eol="
                .. tostring(eol)
                .. ", deltas="
                .. #sent
                .. ", final lines="
                .. vim.inspect(got_lines)
        )
    end
end

print(string.format("---\nRESULT: %d failed of %d", failures, total))
os.exit(failures == 0 and 0 or 1)
