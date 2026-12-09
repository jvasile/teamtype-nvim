-- Minimal init for the nvim<->nvim cross test. Adds this repo's plugin to rtp.
-- The plugin itself (plugin/teamtype.lua) reads TEAMTYPE_BINARY from env.
local test_dir = debug.getinfo(1, "S").source:match("@(.*/)") or "./nvim/tests/"
local plugin_dir = vim.fn.fnamemodify(test_dir .. "../", ":p")
vim.opt.runtimepath:prepend(plugin_dir)

-- Both peers open the same on-disk file. A swapfile would make the
-- second peer stop at the ATTENTION prompt, so disable it (test only).
vim.opt.swapfile = false
