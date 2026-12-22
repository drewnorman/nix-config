# Secrets Bootstrap

The authentication file `secrets/x1c-g9.yaml` and monitor serials in
`secrets/x1c-g9-displays.yaml` share two kinds of SOPS recipient.
For a reinstall or a lost machine key, follow the [installation guide](../INSTALL.md#restore-the-sops-identity-before-installing).

- the machine age recipient for unattended system activation
- the enrolled OpenPGP recipients for human editing, recovery, and
  first-time bootstrap before the machine age key is available

## Age Recipient

The configuration uses a persisted native age key at
`/persist/etc/sops/age/keys.txt` as the machine decryption identity. This is
the only key used by `sops-nix` during non-interactive activation. It does not
need a PIN, touch, GPG agent, or logged-in user session.

This key is separate from the OpenSSH host key at
`/persist/etc/ssh/ssh_host_ed25519_key`. The SSH host key is only the SSH server
identity and is not a SOPS recipient.

Show the public recipient with:

```sh
sudo age-keygen -y /persist/etc/sops/age/keys.txt
```

## YubiKey OpenPGP Recipient

Use the YubiKey OpenPGP encryption subkey as the human SOPS recipient. First
inspect the card. Do not reset the OpenPGP app unless it is empty or you
intentionally want to wipe existing OpenPGP data:

```sh
ykman openpgp info
gpg --card-status
```

If the OpenPGP app already has an encryption-capable key, reuse it and record
the encryption subkey fingerprint:

```sh
gpg --list-keys --with-subkey-fingerprint --keyid-format long
```

If the OpenPGP app is not configured, initialize it interactively:

```sh
gpg --card-edit
```

In `gpg --card-edit`, run:

```text
admin
passwd
name
lang
sex
login
generate
quit
```

Prefer modern ECC choices when prompted, such as `cv25519` for encryption and
`ed25519` for primary/signing keys where supported.

After keys exist, set touch policy:

```sh
ykman openpgp keys set-touch enc on
ykman openpgp keys set-touch sig on
ykman openpgp keys set-touch aut on
```

Export the public key for backup/import on other machines:

```sh
gpg --armor --export YOUR_KEY_FINGERPRINT > yubikey-openpgp-public.asc
```

To enroll an additional recovery key, append its encryption subkey fingerprint
to the existing comma-separated `pgp` value for this host in `.sops.yaml`.
With a current recipient available for decryption, update both encrypted files.

```sh
sops updatekeys secrets/x1c-g9.yaml
sops updatekeys secrets/x1c-g9-displays.yaml
```

## Updating the authentication secrets

The encrypted `secrets/x1c-g9.yaml` contains a `drew-password-hash` and a
`pam-u2f-keys` mapping. To replace either value, open the existing file with
`sops edit secrets/x1c-g9.yaml`.

Generate the values with:

```sh
mkpasswd -m yescrypt
pamu2fcfg -u drew
```

## Verification

Verify smartcard visibility:

```sh
ykman openpgp info
gpg --card-status
```

Verify user editing/recovery access through the YubiKey recipient:

```sh
sops --decrypt secrets/x1c-g9.yaml >/dev/null
```

To verify unattended activation, use the isolated age-key check in the
[installation guide](../INSTALL.md#restore-the-sops-identity-before-installing).
On the installed system, set `machine_key=/persist/etc/sops/age/keys.txt` as root.
