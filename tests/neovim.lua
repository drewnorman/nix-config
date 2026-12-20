local function check()
    assert(vim.v.errmsg == "", vim.v.errmsg)
    local config = require("nix-info").settings.config_directory
    local options = assert(_G.lazy_options)
    local lock = options.lockfile
    assert(vim.fn.filewritable(lock) == 1)
    if vim.env.MODE == "editable" then
        assert(config == vim.env.HOME .. "/code/personal/nix-config/home/drew/nvim")
        assert(lock == config .. "/lazy-lock.json" and options.install.missing)
    else
        assert(vim.startswith(config, "/nix/store/") and not options.install.missing)
        assert(vim.fs.dirname(lock) == vim.fn.stdpath("state"))
        if vim.env.MODE == "recovery" then
            assert(vim.deep_equal(vim.fn.readfile(lock), vim.fn.readfile(config .. "/lazy-lock.json")))
            vim.fn.writefile({ "{}" }, lock)
        else
            assert(vim.fn.readfile(lock)[1] == "{}")
        end
    end
    vim.fn.maparg(",ev", "n", false, true).callback()
    assert(vim.api.nvim_buf_get_name(0) == config .. "/init.lua")
end

local ok, err = pcall(check)
if not ok then
    print(err)
    vim.cmd.cquit()
end
