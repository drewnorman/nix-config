{ theme, ... }:

{
  # The theme activation handles reloads together with the other desktop components.
  xdg.configFile."mako/config".text = theme.makoConfig;
}
