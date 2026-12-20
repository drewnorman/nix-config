local commands = require("config.commands")

local function map(mode, lhs, rhs, desc)
    vim.keymap.set(mode, lhs, rhs, { silent = true, desc = desc })
end

local function find_notes_dir()
    local dir = vim.fn.getcwd()
    local home = vim.env.HOME
    while true do
        if vim.fn.isdirectory(dir .. "/notes") == 1 then
            return dir .. "/notes"
        end
        if dir == home or dir == "/" then
            break
        end
        dir = vim.fn.fnamemodify(dir, ":h")
    end
    return home .. "/notes"
end

-- Notes
map("n", "<leader>ni", function()
    vim.cmd("edit " .. vim.fn.fnameescape(find_notes_dir() .. "/inbox.md"))
end, "Notes inbox")
map("n", "<leader>nt", function()
    vim.cmd("edit " .. vim.fn.fnameescape(find_notes_dir() .. "/todo.md"))
end, "Notes todo")

-- Backslash as fallback comma (comma is leader).
map({ "n", "x", "o" }, "\\", ",")

map("n", "<leader>hl", function()
    if vim.v.hlsearch == 1 and vim.o.hlsearch then
        vim.cmd.nohlsearch()
    else
        vim.o.hlsearch = true
    end
end, "Toggle search highlight")

local function action(lhs, rhs, desc)
    map({ "n", "v", "o" }, lhs, rhs, desc)
end

local function project_script(lhs, name, desc)
    action(lhs, function()
        commands.run_project_script(name)
    end, desc)
end

action("<leader>ss", "<cmd>w<cr>", "Save")
project_script("<leader>bb", "build", "Build project")
project_script("<leader>dd", "deploy", "Deploy project")
project_script("<leader>rr", "run", "Run project")
action("<leader>xx", commands.stop_last_task, "Stop task")
action("<leader>qf", commands.toggle_tasks, "Toggle tasks")

action("<leader>wq", "<cmd>q<cr>", "Close window")
action("<leader>wk", "<cmd>bp|sp|bn|bd|q<cr>", "Close buffer and window")
map("n", "<leader>bp", "<cmd>bp<cr>", "Previous buffer")
map("n", "<leader>bn", "<cmd>bn<cr>", "Next buffer")
map("n", "<leader>bl", "<cmd>buffers<cr>", "List buffers")
map("n", "<leader>bd", "<cmd>bp|sp|bn|bd<cr>", "Delete buffer")
map("n", "<leader>bk", "<cmd>bp|sp|bn|bd!<cr>", "Delete buffer force")

map("n", "<leader>te", commands.open_terminal, "Open terminal")
map("t", "<Esc><Esc>", "<C-\\><C-n>")

-- Cargo shortcuts.
for key, command in pairs({ b = "build", r = "run", t = "test", c = "clean", d = "doc" }) do
    map("n", "<leader>rs" .. key, "<cmd>terminal cargo " .. command .. "<cr>", "Cargo " .. command)
end
