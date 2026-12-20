{
  home.persistence."/persist" = {
    directories = [
      ".cache/nix"
      ".config/configstore"
      ".config/obs-studio"
      ".local/share/password-store"
      ".local/state"
      ".password-store"
      ".sbw"
      "documents"
      "downloads"
      "pictures"
      "code"
    ];
    files = [
      ".mbsyncrc"
      ".wget-hsts"
    ];
  };
}
