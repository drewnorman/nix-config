local nix = require(vim.g.nix_info_plugin_name)
local ok, blink = pcall(require, "blink.cmp")
local php_stubs = require("config.php_stubs")

if vim.lsp.config == nil or vim.lsp.enable == nil then
    return
end

vim.diagnostic.config({
    virtual_text = true,
    underline = true,
    severity_sort = true,
    float = { border = "rounded" },
    signs = true,
})

local capabilities = ok and blink.get_lsp_capabilities() or vim.lsp.protocol.make_client_capabilities()

local on_attach = function(_, bufnr)
    local map = function(mode, lhs, rhs, desc)
        vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, silent = true, noremap = true, desc = desc })
    end

    map("n", "gd", vim.lsp.buf.definition, "Go to definition")
    map("n", "gy", vim.lsp.buf.type_definition, "Go to type definition")
    map("n", "gi", vim.lsp.buf.implementation, "Go to implementation")
    map("n", "gr", vim.lsp.buf.references, "Go to references")
    map("n", "[d", vim.diagnostic.goto_prev, "Previous diagnostic")
    map("n", "]d", vim.diagnostic.goto_next, "Next diagnostic")
    map("n", "gl", vim.diagnostic.open_float, "Line diagnostic")
    map("n", "K", vim.lsp.buf.hover, "Hover")
    map("n", "<leader>sh", vim.lsp.buf.signature_help, "Signature help")
    map("n", "<leader>rn", vim.lsp.buf.rename, "Rename symbol")
    map({ "n", "v" }, "<leader>ca", vim.lsp.buf.code_action, "Code action")
    map("n", "<leader>ci", "<cmd>LspInfo<cr>", "LSP info")
    map("n", "<leader>cr", "<cmd>LspRestart<cr>", "Restart LSP")
    map("n", "<leader>fI", function()
        require("fzf-lua").lsp_incoming_calls()
    end, "Incoming calls")
    map("n", "<leader>fO", function()
        require("fzf-lua").lsp_outgoing_calls()
    end, "Outgoing calls")
    map("n", "<leader>ih", function()
        local enabled = vim.lsp.inlay_hint.is_enabled({ bufnr = bufnr })
        vim.lsp.inlay_hint.enable(not enabled, { bufnr = bufnr })
    end, "Toggle inlay hints")
end

local servers = {}
local function server(feature, name, config)
    if nix(false, "info", "lsp", feature) then
        vim.lsp.config(
            name,
            vim.tbl_extend("force", { on_attach = on_attach, capabilities = capabilities }, config or {})
        )
        table.insert(servers, name)
    end
end

server("emmet", "emmet_language_server")
server("haskell", "hls")
server("jdtls", "jdtls")
server("intelephense", "intelephense", {
    settings = {
        intelephense = {
            environment = { phpVersion = "8.2" },
            stubs = php_stubs,
        },
    },
})
server("lua", "lua_ls", {
    settings = { Lua = { diagnostics = { globals = { "vim" } } } },
})
-- nixd expects an object, even when there are no workspace overrides.
server("nix", "nixd", { settings = { nixd = vim.empty_dict() } })
server("tailwind", "tailwindcss", {
    settings = { tailwindCSS = { colorDecorators = false } },
})
server("typescript", "ts_ls", {
    filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact", "vue" },
    init_options = {
        plugins = {
            {
                name = "@vue/typescript-plugin",
                location = nix(nil, "info", "lsp", "vuePluginLocation"),
                languages = { "vue" },
                configNamespace = "typescript",
            },
        },
    },
})
server("typescript", "vue_ls")
server("vscode", "cssls", {
    settings = {
        css = { colorDecorators = false },
        scss = { colorDecorators = false },
        less = { colorDecorators = false },
    },
})
server("vscode", "html")
server("vscode", "jsonls")

vim.lsp.enable(servers)
