{ pkgs, home }:

let
  inherit (pkgs) lib;
  profiles = import ../home/drew/modules/firefox.nix;
  personal = ".mozilla/firefox/personal/user.js";
  work = ".mozilla/firefox/work/user.js";
  checkVariant =
    isDark:
    let
      files = (profiles { inherit lib isDark; }).home.file;
      has =
        file: key: value:
        lib.hasInfix "user_pref(${builtins.toJSON key}, ${builtins.toJSON value});" files.${file}.text;
      sessions =
        file:
        has file "ui.systemUsesDarkTheme" (if isDark then 1 else 0)
        && has file "privacy.clearOnShutdown_v2.cookiesAndStorage" false
        && !(lib.hasInfix "privacy.sanitize.pending" files.${file}.text);
    in
    builtins.attrNames files == [
      personal
      work
    ]
    && sessions personal
    && sessions work
    && has personal "dom.security.https_only_mode" true
    && has personal "browser.download.useDownloadDir" false
    && !(lib.hasInfix "privacy.sanitize.sanitizeOnShutdown" files.${personal}.text)
    && has work "privacy.sanitize.sanitizeOnShutdown" true
    && !(lib.hasInfix "dom.security.https_only_mode" files.${work}.text);
  active =
    (profiles {
      inherit lib;
      isDark = import ../home/drew/theme-variant.nix == "dark";
    }).home.file;
in
assert lib.assertMsg (
  checkVariant false && checkVariant true
) "Firefox profile preferences differ from their intended scope";
assert lib.assertMsg (lib.all (path: home.file.${path}.text == active.${path}.text) [
  personal
  work
]) "Home Manager did not install both Firefox configurations";
pkgs.runCommand "firefox-profiles" { } "touch $out"
