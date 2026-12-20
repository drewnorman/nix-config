{
  variant ? "light",
}:

let
  palette = (import ./themes/papercolor.nix).${variant};
  keys = builtins.filter (key: builtins.isString palette.${key}) (builtins.attrNames palette);
  render =
    path:
    let
      output = builtins.replaceStrings (map (key: "@${key}@") keys) (map (key: palette.${key}) keys) (
        builtins.readFile path
      );
    in
    assert builtins.match ".*@[A-Za-z]+@.*" output == null;
    output;
in
palette
// {
  wofiStyle = render ./themes/wofi.css.in;
  agsStyle = render ./themes/ags.scss.in;
  tmuxTheme = render ./themes/tmux.conf.in;
  makoConfig = render ./themes/mako.conf.in;
  yaziTheme = render ./themes/yazi.toml.in;

  alacrittyColors = {
    draw_bold_text_with_bright_colors = true;
    bright = {
      inherit (palette) black;
      blue = palette.accentAlt;
      cyan = palette.brightCyan;
      green = palette.brightGreen;
      magenta = palette.purple;
      red = palette.brightRed;
      inherit (palette) white yellow;
    };
    cursor = {
      cursor = palette.accent;
      text = palette.cursorText;
    };
    normal = {
      inherit (palette)
        black
        blue
        cyan
        green
        magenta
        red
        white
        yellow
        ;
    };
    primary = {
      inherit (palette) background foreground;
    };
    selection = {
      background = palette.selectionBackground;
      text = palette.selectionForeground;
    };
  };
}
