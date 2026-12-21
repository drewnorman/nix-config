{ pkgs, wordpress }:

pkgs.runCommand "wordpress-shell"
  {
    nativeBuildInputs = wordpress.nativeBuildInputs ++ [ pkgs.jq ];
  }
  ''
    set -o pipefail
    export HOME="$TMPDIR"
    test "$(php -r 'echo PHP_VERSION;')" = "${pkgs.php.version}"

    # WP-CLI can exit successfully while printing deprecations before the payload.
    wp --version > version
    printf 'WP-CLI %s\n' '${pkgs.wp-cli.version}' | diff -u - version
    wp cli info --format=json | jq -es 'length == 1 and .[0].wp_cli_version == "${pkgs.wp-cli.version}"'
    wp cli cmd-dump | jq -es 'length == 1 and .[0].name == "wp"'
    touch "$out"
  ''
