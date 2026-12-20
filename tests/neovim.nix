{ pkgs, drew }:

pkgs.runCommand "neovim-startup" { nativeBuildInputs = [ drew.wrappers.neovim.wrapper ]; } ''
  export HOME="$TMPDIR/home"
  checkout="$HOME/code/personal/nix-config/home/drew/nvim"
  mkdir -p "$HOME"

  # A repair session must work without the checkout, plugins or network.
  nvim --headless -n -i NONE '+lua if vim.v.errmsg ~= "" or vim.g.mapleader ~= "," or package.loaded.lazy then vim.cmd.cquit() end' +qa!
  test ! -e "$HOME/.local/share/nvim/lazy"

  # Capture the options passed to Lazy without installing third-party plugins.
  lazy="$HOME/.local/share/nvim/lazy/lazy.nvim/lua"
  mkdir -p "$lazy"
  echo 'return { setup = function(_, opts) _G.lazy_options = opts end }' > "$lazy/lazy.lua"
  check() {
    MODE="$1" nvim --headless -n -i NONE "+luafile ${./neovim.lua}" +qa!
  }
  check recovery
  mkdir -p "$checkout"
  cp -r ${../home/drew/nvim}/. "$checkout/"
  chmod -R u+w "$checkout"
  check editable
  DREW_NVIM_RECOVERY=1 check forced
  touch "$out"
''
