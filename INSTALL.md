# Fresh Install

Two ways in:

- **Quick install (experimental):** boot the NixOS *minimal* ISO, get
  online, run one command, answer a few questions. It erases one disk and
  does everything else, with two reboots. See "Quick install" below.
- **Manual:** partition by hand in the graphical installer, install a
  minimal system, then one `nix run` pulls this repo and builds the real
  config. Sections 1 to 4.

## Quick install (no Calamares)

Needs UEFI firmware, a disk you're happy to erase (80 GB+, see "Disk
space"), and internet.

1. Boot the NixOS **minimal** ISO (or the custom one: `nix build
   .#installer-iso`, which has `nixed-install` built in).
2. Wi-Fi only: run `nmtui` and connect. Wired just works.
3. Run:

   ```
   nix --extra-experimental-features 'nix-command flakes' \
     run github:DanielTallon/nixed#install
   ```

   (`nixed-install` on the custom ISO.)
4. Answer the questions: host (`nixos` or `nixos-stable`), username,
   password. Timezone, language and keyboard are guessed from your IP and
   shown on a review screen where you can change any of them.
5. Pick the disk. The ISO's own disk isn't offered, and a disk with Windows
   or NTFS on it is refused. Type the disk's name to confirm.
6. It erases the disk with disko (3 GB FAT32 `/boot`, btrfs `/` with
   zstd compression), installs a small base system, and asks to reboot.
   Remove the ISO.
7. **Stage 2 runs by itself** on the first boot (auto-login on tty1): it
   runs the same bootstrap as the manual path below (clone to
   `~/.dotfiles`, hardware config, NVIDIA and Windows detection, your
   timezone/language/keyboard into `hosts/<host>/locale.nix`,
   `nixos-rebuild boot`), then reboots into the real config.
8. Run `nh os switch` once. The install leaves out the few apps that no
   binary cache has (Flow, and RustDesk and LocalSend on unstable), so
   the first build is nearly all downloads; this adds them. See "Apps left
   out of the first build" below.

If stage 2 fails, fix the cause and run `bash /etc/nixos/nixed-stage2.sh`
(it also retries at the next tty1 login). Logs: `/var/log/nixed-install.log`
for stage 1; stage 2 prints to the screen.

The base system's tty1 auto-login and passwordless sudo exist only so
stage 2 can run unattended. Neither is in the real config.

Testing a branch or a fork: `NIXED_REF=<branch>` (and `NIXED_REPO=<git
url>` for a fork) before the command, and run that branch's installer, e.g.
`NIXED_REF=installer nix run 'github:DanielTallon/nixed/installer#install'`.
Stage 2 builds whatever those point at.

The rest of this file is the manual path.

## 1. Before you start

- **Firmware must be UEFI**, not legacy BIOS (check virt-manager's
  Firmware setting on a VM). The layout below uses a FAT32 ESP, and a
  BIOS install fails at the bootloader step.
- **Desktop:** Windows lives on a separate disk. Confirm with `lsblk`
  which disk is which before touching anything, and leave Windows' disk
  alone.

## Disk space (measured on a VM install, Sept 2026)

- **`/` needs 80 GB minimum; 100 GB recommended.** The first build peaks at
  about 64 GB used. A 47 GB disk ran out partway through. After reboot and
  `sudo nix-collect-garbage -d` it settles around 44 GB.
- **`/boot`:** each distinct kernel set (default + `lts` specialisation,
  with initrds) takes about 500 MB. A 1 GB ESP holds the first install plus
  roughly one kernel update, so you'll need to prune with Boot Gardener. 3 GB
  holds about five, which is what I run.

## 2. Graphical installer (Calamares)

At the partitioning step choose **Manual Partitioning** and create, on the
target disk (GPT):

| Partition | Size      | Filesystem | Mount   | Flags     |
|-----------|-----------|------------|---------|-----------|
| ESP       | 3 GB (1 GB min) | FAT32 | `/boot` | boot, esp |
| root      | remaining | btrfs      | `/`     |           |

See "Disk space" above for why 3 GB.

- Pick the lightest or no desktop environment. The real one comes from
  the rebuild.
- Set the hostname to `nixos` (both configs use it; the next step's
  argument picks stable or unstable).
- Create your user with the username you want to keep.

Finish, reboot, and remove the ISO.

## 3. One command

Log in as your normal user (not root) and run:

```
nix --extra-experimental-features 'nix-command flakes' \
  run github:DanielTallon/nixed -- nixos     # or: nixos-stable
```

This clones the repo to `~/.dotfiles`, copies in this machine's
`/etc/nixos/hardware-configuration.nix`, sets `username` in `flake.nix` to
your login name, builds the system with a live dependency tree
(nix-output-monitor), and then runs `sudo nixos-rebuild boot` to install
the boot entry. It asks for your sudo password once, at the start. The
build takes a while, so you can walk away. Details are in
`modules/bootstrap.nix`.

It deliberately uses `boot`, not `switch`: the real kernel and NVIDIA
driver differ from the installer's defaults, so nothing is activated in the
live session. (`test` isn't enough either. It doesn't survive a reboot.)

## 4. Reboot

Reboot into the new generation. From here on, use `switch` (or
`nh os switch`) for normal rebuilds.

### Apps left out of the first build

The bootstrap builds `<host>-firstboot`, not `<host>`: the same config
minus the apps that would compile from source because no binary cache has
them (they're wrapped in `lib.optionals (!config.custom.firstBoot)`; see
`firstBoot` in `modules/hosts.nix`). Your first `nh os switch` builds the
full host and adds them. Expect that one to take a while. To build
everything during the install instead, run the bootstrap with `NIXED_FULL=1`.

## Afterwards

- External monitors get their fastest refresh rate, and VRR
  (G-Sync/FreeSync) in games, by themselves. Set scale and position in
  NiriMod or `modules/desktop/niri/outputs.kdl` (NiriMod saves there). A
  mode you set there wins, and updates never overwrite the file.
  `niri-auto-refresh --dry-run` shows what was detected. Built-in laptop
  screens keep their default rate to save battery.
- Set your git identity and SSH signing key in `modules/dev/git.nix`.
  The public copy has placeholders there, and `commit.gpgsign = true`
  will block commits until it's filled in.
- Want to clone to a different path or repo? Set `NIXED_DEST=<path>` or
  `NIXED_REPO=<git url>` before `nix run`. If you change the path, `nh`
  won't find the flake by itself (`programs.nh.flake` points at
  `~/.dotfiles`), so pass the path: `nh os switch <path>`.

## Making it your own

This repo is meant to be a starting point, so feel free to change anything.
Your `~/.dotfiles` is a clone of *this* repo, though, so its `origin` still
points here. You can pull updates from it, but you can't push to it. To
keep your changes under version control:

1. **Fork this repo on GitHub** (or create an empty repo of your own).
2. **Point your clone at your fork**, and keep this repo as `upstream` so
   you can still pull updates from it later:

   ```
   cd ~/.dotfiles
   git remote rename origin upstream
   git remote add origin https://github.com/<you>/<your-repo>.git
   ```

3. **Commit what the installer changed.** The bootstrap writes your
   username to `username.nix` and your machine's files to `hosts/<host>/`,
   then tells git to ignore local changes to them, so pulls from this repo
   never overwrite them. That also keeps them out of commits, so undo it
   before committing them to your fork. Fill in `modules/dev/git.nix`
   first (see above), then:

   ```
   git update-index --no-skip-worktree username.nix hosts/*/*.nix \
     modules/desktop/niri/outputs.kdl
   git add -A
   git commit -m "Initial setup for my machine"
   git push -u origin main
   ```

4. **Make the one-command install yours too** (optional). In your fork,
   change the default `repo=` URL in `modules/bootstrap.nix` to your
   repo. Then this installs *your* config on a fresh machine:

   ```
   nix --extra-experimental-features 'nix-command flakes' \
     run github:<you>/<your-repo> -- nixos
   ```

   The host names (`nixos`, `nixos-stable`) and their `hosts/` folders are
   defined in `modules/hosts.nix` and the `case` block in `bootstrap.nix`.
   Rename or add hosts in both places.

To pull in later changes from this repo: `git pull upstream main`. You may
need to resolve conflicts in files you've customized.
