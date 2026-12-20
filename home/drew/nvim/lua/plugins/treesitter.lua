local filetype_languages = {
    bash = "bash",
    c = "c",
    css = "css",
    diff = "diff",
    help = "vimdoc",
    haskell = "haskell",
    html = "html",
    java = "java",
    javascript = "javascript",
    javascriptreact = "javascript",
    json = "json",
    lua = "lua",
    markdown = "markdown",
    nix = "nix",
    php = "php",
    query = "query",
    regex = "regex",
    rust = "rust",
    sh = "bash",
    twig = "twig",
    typescript = "typescript",
    typescriptreact = "tsx",
    vim = "vim",
    vue = "vue",
    xml = "xml",
    yaml = "yaml",
}

vim.api.nvim_create_autocmd("FileType", {
    pattern = vim.tbl_keys(filetype_languages),
    callback = function(args)
        local language = filetype_languages[vim.bo[args.buf].filetype]
        vim.treesitter.start(args.buf, language)

        local ok, indent_query = pcall(vim.treesitter.query.get, language, "indents")
        if ok and indent_query then
            vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
        end
    end,
})

require("nvim-treesitter-textobjects").setup({
    move = {
        set_jumps = true,
    },
    select = {
        lookahead = true,
    },
})

local move = require("nvim-treesitter-textobjects.move")
local select = require("nvim-treesitter-textobjects.select")
local swap = require("nvim-treesitter-textobjects.swap")

local function textobjects(key, name)
    local outer = "@" .. name .. ".outer"
    vim.keymap.set({ "x", "o" }, "a" .. key, function()
        select.select_textobject(outer, "textobjects")
    end)
    vim.keymap.set({ "x", "o" }, "i" .. key, function()
        select.select_textobject("@" .. name .. ".inner", "textobjects")
    end)

    local modes = { "n", "x", "o" }
    vim.keymap.set(modes, "]" .. key, function()
        move.goto_next_start(outer, "textobjects")
    end)
    vim.keymap.set(modes, "[" .. key, function()
        move.goto_previous_start(outer, "textobjects")
    end)
    vim.keymap.set(modes, "]" .. key:upper(), function()
        move.goto_next_end(outer, "textobjects")
    end)
    vim.keymap.set(modes, "[" .. key:upper(), function()
        move.goto_previous_end(outer, "textobjects")
    end)
end

textobjects("f", "function")
textobjects("c", "class")

vim.keymap.set("n", ">f", function()
    swap.swap_next("@function.outer")
end)
vim.keymap.set("n", "<f", function()
    swap.swap_previous("@function.outer")
end)
