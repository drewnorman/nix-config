{ lib, isDark }:

let
  # Firefox's profile group owns names and paths. Only manage the two user.js files.
  shared = {
    "browser.newtabpage.activity-stream.feeds.section.topstories" = false;
    "browser.newtabpage.activity-stream.feeds.topsites" = false;
    "browser.newtabpage.activity-stream.showSearch" = false;
    "browser.toolbars.bookmarks.visibility" = "always";
    "signon.management.page.breach-alerts.enabled" = false;
    "signon.rememberSignons" = false;
    "ui.systemUsesDarkTheme" = if isDark then 1 else 0;

    # Preserve site sessions, including Slack. Firefox owns its pending cleanup queue.
    "privacy.clearOnShutdown.cookies" = false;
    "privacy.clearOnShutdown.offlineApps" = false;
    "privacy.clearOnShutdown_v2.cookiesAndStorage" = false;
    "privacy.clearOnShutdown_v2.formdata" = true;
  };

  personal = {
    "browser.ctrlTab.sortByRecentlyUsed" = true;
    "browser.download.useDownloadDir" = false;
    "browser.urlbar.suggest.bookmark" = false;
    "browser.urlbar.suggest.engines" = false;
    "browser.urlbar.suggest.openpage" = false;
    "browser.urlbar.suggest.topsites" = false;
    "dom.security.https_only_mode" = true;
    "signon.autofillForms" = false;
    "signon.generation.enabled" = false;
  };

  work = {
    "browser.newtabpage.activity-stream.showSponsored" = false;
    "browser.newtabpage.activity-stream.showSponsoredTopSites" = false;
    "privacy.sanitize.sanitizeOnShutdown" = true;
  };

  userJs =
    settings:
    lib.concatStrings (
      lib.mapAttrsToList (key: value: "user_pref(${builtins.toJSON key}, ${builtins.toJSON value});\n") (
        shared // settings
      )
    );
in
{
  home.file = {
    ".config/firefox-preferences/personal.js".text = userJs personal;
    ".config/firefox-preferences/work.js".text = userJs work;
  };
}
