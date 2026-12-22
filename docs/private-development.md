# Private development settings

Git and SSH read the existing `~/.gitconfig.local` and `~/.ssh/config.local`
first. The workstation also reads private files under
`~/.config/workstation`. Back up this directory and both existing includes
privately. Keep the files outside the checkout and the Nix store.

## Before the first switch from the old configuration

From the checkout, run the [preparation helper](../scripts/prepare-development.py)
as the regular user while the pre-migration revision is still available.
Replace both example arguments. Use the exact GitHub-provided noreply email
from your account settings and a trusted local revision containing the
original Git and SSH modules.

```fish
python3 -I scripts/prepare-development.py OLD_REVISION 123+example@users.noreply.github.com
```

The helper reads two source files from that revision without evaluating them.
It creates `/persist$HOME/.config/workstation` with mode `0700` and files with
mode `0600`. It refuses an existing destination and leaves the two existing
includes untouched. If interrupted, inspect the private directory and complete
the files manually. Review the resulting settings privately before switching.

The new generation mounts the directory at `~/.config/workstation`. On first
activation, confirm the mount with `findmnt --mountpoint ~/.config/workstation`.
If the mount is pending until boot, use the normal boot and recovery procedure
before relying on these settings. The previous generation ignores these files.

## Fresh installation or manual recovery

Restore the directory from a private backup, or create the following five
files in the mounted directory as the regular user with `umask 077`. Replace
the sample roots and identities. The same files can be prepared under
`/persist$HOME/.config/workstation` before activation.

- `project-roots` lists immediate children of `~/code`, one per line. For
  example, enter `personal` and `work` on separate lines. The launcher uses
  these exact roots and leaves the actual directories in place.
- `gitconfig` selects the identity files relative to itself.

```gitconfig
[includeIf "gitdir:~/code/personal/"]
  path = personal.gitconfig
[includeIf "gitdir:~/code/work/"]
  path = work.gitconfig
```

- `personal.gitconfig` and `work.gitconfig` each need their own `[user]`
  section with `name` and `email`. Use the GitHub noreply address for public
  personal commits and the appropriate work identity for work repositories.
- `ssh` holds the wildcard rule. Keep host-specific exceptions together with
  it because matching SSH identity files accumulate. Include every host or
  suffix that uses another identity. The following example uses synthetic hosts.

```sshconfig
Host * !github.com !ssh.bitbucket.org !special !*.internal.example
  IdentityFile ~/.ssh/%r@%h
```

## Verify privately

Inspect `git var GIT_AUTHOR_IDENT` and `git var GIT_COMMITTER_IDENT` in both
a personal and a work repository. Outside configured roots Git requires an
explicit identity. Review any global user defaults in other includes and
repository-specific overrides, which can supply an identity independently
of these rules. Check linked worktrees separately because Git can resolve
their Git directory under the main checkout.

Use `ssh -G HOST` to inspect the effective identity files for each public
service, private exception and ordinary host without connecting. Check the
existing local include for other matching wildcard rules. Keep all output
private. Verify the picker shows both intended project roots when the new
generation is active.
