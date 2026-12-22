# Secrets and authentication

For a reinstall or a lost machine key, follow the
[installation guide](../INSTALL.md#restore-the-sops-identity-before-installing).
Three encrypted files share the same SOPS recipients.

- `secrets/x1c-g9.yaml` contains the password hash and PAM U2F mapping.
- `secrets/x1c-g9-displays.yaml` contains the external monitor serials.
- `secrets/x1c-g9-workstation.yaml` contains the manual Gammastep coordinates,
  Bluetooth address and Firefox directory basenames. Edit with
  `sops edit secrets/x1c-g9-workstation.yaml`. Keep all five values as strings,
  without trailing newlines. Use a single directory name per profile, never
  an absolute path. Keep the two profiles distinct.

Each file supports unattended activation and independent recovery.

- The machine age recipient allows unattended decryption during activation.
- Enrolled OpenPGP recipients allow editing and recovery without the machine key.

The YubiKey has independent roles. Its OpenPGP key can decrypt SOPS files.
PAM U2F can authenticate `login`, `sudo`, `swaylock` and `swaylock-effects`
with a password fallback. Optional [FIDO2 disk unlock](../INSTALL.md#optional-fido2-disk-unlock)
works in the initrd. Enrolling one does not configure the others. See the
[NixOS policy](../modules/nixos/yubikey-sops.nix).

Keep private identities, decrypted files, hashes, mappings and private
workstation values out of Git, the Nix store and logs. Use a private terminal and a
trusted editor without persistent plaintext backups. Do not share card
status, key listings or rendered display configurations.

## Age Recipient

The configuration uses a persisted native age key at
`/persist/etc/sops/age/keys.txt` as the machine decryption identity. This is
the only key used by `sops-nix` during non-interactive activation. It does not
need a PIN, touch, GPG agent, or logged-in user session.

This key is separate from the OpenSSH host key at
`/persist/etc/ssh/ssh_host_ed25519_key`. The SSH host key is only the SSH server
identity and is not a SOPS recipient.

To inspect the public recipient as root, run

```sh
sudo age-keygen -y /persist/etc/sops/age/keys.txt
```

## YubiKey OpenPGP Recipient

Use the YubiKey OpenPGP encryption subkey as the human SOPS recipient.
Inspect the card as the user who manages the keys. Resetting the OpenPGP
application destroys its keys. Recovery does not require a reset.

```sh
ykman openpgp info
gpg --card-status
```

If the OpenPGP app already has an encryption-capable key, reuse it and record
the encryption subkey fingerprint.

```sh
gpg --list-keys --with-subkey-fingerprint --keyid-format long
```

**New, empty OpenPGP application only.** The following enrollment steps
modify the card. Skip them for an existing recipient. Initialize a new
card interactively.

```sh
gpg --card-edit
```

In `gpg --card-edit`, review each prompt before proceeding. Stop if an
existing key would be overwritten.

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

These commands change the card's touch policies.

```sh
ykman openpgp keys set-touch enc on
ykman openpgp keys set-touch sig on
ykman openpgp keys set-touch aut on
```

Export the public key to a new file outside the checkout for import on
other machines. A public export alone cannot recover encrypted data.

```sh
gpg --armor --export YOUR_KEY_FINGERPRINT > yubikey-openpgp-public.asc
```

To enroll an additional recovery key, append its encryption subkey fingerprint
to the existing comma-separated `pgp` value for this host in `.sops.yaml`.
With a current recipient available for decryption and all recipient public
keys imported, review and apply the recipient change to all three encrypted files.
Preserve the machine recipient and existing recovery keys. Verify both
recovery and unattended decryption before relying on the new setup.

```sh
sops updatekeys secrets/x1c-g9.yaml
sops updatekeys secrets/x1c-g9-displays.yaml
sops updatekeys secrets/x1c-g9-workstation.yaml
```

## Updating the authentication secrets

The encrypted `secrets/x1c-g9.yaml` contains a `drew-password-hash` and a
`pam-u2f-keys` mapping. To replace either value, open the existing file with
`sops edit secrets/x1c-g9.yaml`.

Users are declarative. A local password change is not a durable replacement
for the encrypted hash. Keep a working authentication method and recovery
access throughout the change. Generate only the value you need, privately
on `x1c-g9`. The first command prompts for a password and prints its hash.
The second registers a U2F credential and prints the mapping. Preserve
existing credentials when adding a device.

```sh
mkpasswd -m yescrypt
pamu2fcfg -u drew
```

## Verification

As the recovery user, check all three files in an environment where only the
intended OpenPGP recipient can decrypt them. A successful decrypt with
other identities available does not establish which key worked. These
checks discard the plaintext and may require a PIN or touch.

```sh
sops decrypt secrets/x1c-g9.yaml >/dev/null
sops decrypt secrets/x1c-g9-displays.yaml >/dev/null
sops decrypt secrets/x1c-g9-workstation.yaml >/dev/null
```

To verify unattended activation, use the isolated age-key check in the
[installation guide](../INSTALL.md#restore-the-sops-identity-before-installing).
On the installed system, set `machine_key=/persist/etc/sops/age/keys.txt` as root.
