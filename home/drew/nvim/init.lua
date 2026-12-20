vim.g.mapleader = ","
vim.g.maplocalleader = ","

local config_dir = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h")
vim.opt.rtp:prepend(config_dir)
package.path = config_dir .. "/lua/?.lua;" .. config_dir .. "/lua/?/init.lua;" .. package.path

vim.keymap.set("n", "<leader>ev", function()
    vim.cmd.vsplit(vim.fn.fnameescape(vim.fs.joinpath(config_dir, "init.lua")))
end, { silent = true, desc = "Edit config" })

require("config.options")
require("config.autocmds")
require("config.commands")
require("config.keymaps")
require("plugins.treesitter")

local recovery = vim.fn.filewritable(config_dir) ~= 2
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
    -- An offline repair session must still open even without the plugin cache.
    if recovery then
        return
    end
    vim.fn.system({
        "git",
        "clone",
        "--filter=blob:none",
        "https://github.com/folke/lazy.nvim.git",
        "--branch=stable",
        lazypath,
    })
end
vim.opt.rtp:prepend(lazypath)

local lockfile = config_dir .. "/lazy-lock.json"
if recovery then
    -- Keep Lazy's writes out of the store and isolate pins by configuration revision.
    local state = vim.fn.stdpath("state")
    local copy = vim.fs.joinpath(state, vim.fs.basename(config_dir) .. "-lazy-lock.json")
    if vim.fn.filereadable(copy) == 0 then
        vim.fn.mkdir(state, "p")
        vim.fn.writefile(vim.fn.readfile(lockfile, "b"), copy, "b")
    end
    lockfile = copy
end

require("lazy").setup(require("plugins"), {
    lockfile = lockfile,
    install = { missing = not recovery },
    change_detection = {
        notify = false,
    },
    performance = {
        reset_packpath = false,
        cache = {
            enabled = false,
        },
        rtp = {
            reset = false,
            disabled_plugins = {
                "gzip",
                "matchparen",
                "netrwPlugin",
                "tarPlugin",
                "tohtml",
                "tutor",
                "zipPlugin",
            },
        },
    },
})
