{
  home.persistence."/persist" = {
    directories = [
      ".cache/nix"
      ".config/configstore"
      ".config/obs-studio"
      {
        directory = ".config/workstation";
        mode = "0700";
      }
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
