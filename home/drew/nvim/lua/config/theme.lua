-- The persisted selection also reflects changes made after login.
local state = vim.env.XDG_STATE_HOME or vim.fs.joinpath(vim.env.HOME, ".local/state")
local file = io.open(vim.fs.joinpath(state, "drew-theme"), "r")
if file then
    local value = vim.trim(file:read("*l") or "")
    file:close()
    if value == "light" or value == "dark" then
        return value
    end
end

return vim.env.DREW_THEME_VARIANT == "dark" and "dark" or "light"
