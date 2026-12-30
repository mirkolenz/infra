<!-- markdownlint-disable MD033 -->

# Infra

NixOS, nix-darwin and Home Manager configurations, managed with `flakectl`.

```shell
nix run github:mirkolenz/infra -- --help
```

## Layout

`import-tree` loads every file in `modules/` into `flake.modules.<class>.<bucket>`, grouped by the option path it configures.

- `options/` declares options.
- `modules/` holds stateless config shared by all hosts, a rollback reverts it.
- `modules/hosts/` holds stateful config that a rollback cannot undo: disks, accounts, LUKS unlocking, 1Password items and backups.
  Hosts set it explicitly, shared modules never default it.

The state versions in [identity.nix](modules/core/identity.nix) are the shared exception.

## NixOS

### Deployment

Builds and activates on the host of the same name, sudo uses the forwarded SSH agent or `--ask-sudo-password`.

```shell
nix run . -- deploy MACHINE [--operation boot] [--host ADDRESS]
```

### Installation

**Check the device ID first, disko erases the disk.**

```shell
ls -l /dev/disk/by-id  # must match disk.nix
nix run github:mirkolenz/infra -- disko MACHINE --mode destroy,format,mount
nixos-generate-config --no-filesystems --show-hardware-config  # compare with hardware.nix
nix run github:mirkolenz/infra -- passwd --root /mnt MACHINE USER  # per password file
nix run github:mirkolenz/infra -- install nixos MACHINE
```

On [low-memory hosts](https://nixos.org/manual/nixos/stable/#sec-installation-manual-installing), create the swapfile at its `swapDevices` path with `mkswap --file /mnt/SWAPFILE --size 8G && swapon /mnt/SWAPFILE` and remove it afterwards.
Hosts with `custom.initrdSsh.enable` unlock LUKS via `ssh-once -p 2222 root@HOST`, their host key is new on every boot.

### Boot Recovery

New generations get two boot attempts.
Unattended hosts also reboot if SSH fails or booting exceeds five minutes.
Hold **Space** at boot to pick a generation, on the Raspberry Pi wait for U-Boot.

```shell
sudo nixos-rebuild boot --rollback  # permanent
sudo systemctl reboot --boot-loader-menu=10s  # needs writable EFI variables
```

### Secure Boot

[Lanzaboote](https://github.com/nix-community/lanzaboote) works on UEFI hosts with a Setup Mode, not on Macs.
Choose **Reset to Setup Mode** in the firmware, switch with the config below, and verify with `sudo sbctl verify`.

```nix
boot.lanzaboote = {
  enable = true;
  pkiBundle = "/var/lib/sbctl";
  autoGenerateKeys.enable = true;
  autoEnrollKeys = { enable = true; autoReboot = true; };
};
```

For TPM2 unlocking, set `measuredBoot.enable = true` and the disko `luks` entry's `settings.crypttabExtraOpts = [ "tpm2-device=auto" ]`, then enroll.
Unattended hosts omit the PIN, the passphrase stays for recovery.

```shell
sudo systemd-cryptenroll --tpm2-device=auto --tpm2-with-pin=true --tpm2-pcrlock=/var/lib/systemd/pcrlock.json /dev/DEVICE
```

### Tang Unlocking

Without a TPM, a host can unlock LUKS at boot through the Tang server of the Raspberry Pi ([tang.nix](modules/hosts/raspi/tang.nix)), so its disks stay locked outside of the LAN.
It keeps trying until the Pi is up, and the passphrase still works at the console and via SSH.

```nix
custom.initrdSsh.enable = true;
boot.initrd.clevisLuksAskpass = { enable = true; useTang = true; };
```

The address is stored in the LUKS header, so reserve a fixed one for the Pi in the router, then bind every disk that is unlocked at boot.
This also works in the installer, so the first boot already unlocks itself.
The key only exists on the SD card of the Pi, so bind the disks again after replacing it.

```shell
xh http://RASPI_IP:7654/adv  # check that the server answers
sudo nix run nixpkgs#clevis -- luks bind -d /dev/disk/by-partlabel/disk-main-luks tang '{"url": "http://RASPI_IP:7654"}'
```

### Tailscale

Use a [single-use auth key](https://login.tailscale.com/admin/settings/keys), tagged `tag:server` for servers.

```fish
echo -n (read -sP "Auth key: ") | sudo tailscale up --auth-key=file:/dev/stdin
sudo systemctl restart tailscaled  # applies extraSetFlags
```

### Troubleshooting

- A world-readable `/boot` [fixes itself on reboot](https://discourse.nixos.org/t/nixos-install-with-custom-flake-results-in-boot-being-world-accessible/34555).
- For `too many open files`, run `ulimit -n 65535` or pass `--max-jobs 2`.
- For missing store paths, run `nix-store --verify --check-contents --repair`.

## macOS

### Installation

Run `xcode-select --install`, [install Nix](https://docs.determinate.systems), sign in to the App Store, grant the terminal Full Disk Access, and enable the 1Password SSH agent.

```shell
# keep the packages of an existing Homebrew, Nix pins its own
git -C /opt/homebrew rm -r --force --quiet .
rm -rf /opt/homebrew/{.git,Library,completions,manpages}
find -L /opt/homebrew/{etc,share} -type l -exec rm {} +
sudo rm -f /etc/paths.d/homebrew

sudo nix run github:mirkolenz/infra -- rebuild
sudo reboot
```

### Backups

With `custom.restic.enable`, a machine backs up to its own repository on the REST server of the homelab (`local`) and in an S3 bucket (`offsite`).
Every noon, it prunes and checks both repositories itself, so no other machine needs its password.
Delete the repositories of a machine by hand once it has been off for 30 days, since nothing else expires them (see the README of the homelab).
Local backups only contain the listed directories of the home directory, offsite ones only the projects.
Both leave out `custom.backupIgnores`.
Restic runs through the signed shell of `custom.fullDiskAccess`, which needs Full Disk Access once, the grant survives rebuilds.
Drag the revealed file into the list of the opened settings and enable it.

```shell
open -R /private/var/lib/full-disk-access/nixos-bash
open "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
sudo launchctl kickstart -k system/org.nixos.restic-backups-offsite
tail -f /var/log/restic-backups-offsite.log
```

### Uninstallation

```shell
# keep Homebrew packages, then reinstall Homebrew
rm -f /opt/homebrew/{bin/brew,Library}
# or remove them while the pinned Homebrew still works
brew uninstall --zap --cask $(brew list --cask)
sudo rm -rf /opt/homebrew /etc/paths.d/homebrew ~/Library/{Caches,Logs}/Homebrew ~/.config/homebrew

chsh -s /bin/zsh
sudo nix run github:mirkolenz/infra#darwin-uninstaller
sudo /nix/nix-installer uninstall
```

### Macs without Nix

Copies the files of [remote-config.nix](modules/hosts/mirkos-macbook/remote-config.nix) over SSH.

```shell
nix run .#mirkos-macbook-rsync -- USER@HOST
```

### Manual Settings

<details>
<summary>Checklist</summary>

- Restore `~/.local/share/fish/fish_history`.
- Set the name in `General > About`, a black wallpaper, and disable wallpaper tinting.
- In `Keyboard > Keyboard Shortcuts`, map Caps Lock to Option and disable the App and Spotlight shortcuts.
- In Raycast, import the settings in `Advanced > Import/Export`, schedule exports, and add Kagi as fallback.
- In Default Folder X, enable `Settings > Options > Sync settings via iCloud`.

**Zotero** with [Better BibTeX](https://github.com/retorquere/zotero-better-bibtex/releases) and [Open PDF](https://github.com/retorquere/zotero-open-pdf/releases)

| Setting                             | Value                                                                                     |
| ----------------------------------- | ----------------------------------------------------------------------------------------- |
| General > File Renaming             | `{{ creators max="1" case="hyphen" }}-{{ year }}-{{ title truncate="50" case="hyphen" }}` |
| General > Reader > Tabs             | Creator - Year - Title                                                                    |
| Export > Item Format                | Better BibTeX Citation Key Quick Copy                                                     |
| Better BibTeX > Citation Key Format | `auth.capitalize + year + shorttitle(3,3)`                                                |
| Better BibTeX > Fields > Omit       | `file, keywords`                                                                          |

**Arq Backup** wildcard exclusions

```txt
.cache
.devenv
.direnv
.orbstack
.venv
__pycache__
node_modules
*/OrbStack
*/Library/CloudStorage
*/Library/Application Support/
```

</details>

## Standalone Home Manager

[Authorize your SSH key](#ssh-keys) and reconnect after installing Nix.

```shell
sudo /nix/var/nix/profiles/default/bin/nix upgrade-nix
nix run github:mirkolenz/infra -- rebuild
sudo locale-gen en_US.UTF-8  # Ubuntu, if the forwarded LC_ALL is missing
```

For the binary cache, append to `/etc/nix/nix.custom.conf` and restart `nix-daemon`.

```ini
extra-trusted-substituters = https://mirkolenz.cachix.org
extra-trusted-public-keys = mirkolenz.cachix.org-1:R0dgCJ93t33K/gncNbKgUdJzwgsYVXeExRsZNz5jpho=
```

## Secrets

OpNix renders secrets from the 1Password vault `NixOS` with a read-only service account.
Its token lives in `/etc/opnix-token`.
Unset `fish_trace` before entering secrets, it would print them.

```fish
echo (read -sP "OpNix token: ") | sudo opnix token set
sudo systemctl restart opnix-secrets  # NixOS
sudo launchctl kickstart -k system/org.nixos.opnix-secrets  # macOS
```

- **GitHub** reads a fine-grained, read-only token from `op://NixOS/GitHub/credential`.
  It becomes `GITHUB_TOKEN` of the sandboxed agents with `custom.features.agents.enable` and the [Nix access token](https://nix.dev/manual/nix/stable/command-ref/conf-file.html#conf-access-tokens) of the host.
- **Restic** encrypts both repositories of a machine with the field `credential` of its item `Restic HOSTNAME`.
  All machines share the item `Restic` with the `rest-password` of the REST server and the `s3-access-key-id` and `s3-secret-access-key` of the bucket.
- **Heartbeats** take a secret URL in `custom.visiturl.NAME.urlFile` or a public one in `url`.

```fish
# provision a local secret file
sudo install -Dm 0600 /dev/null /etc/credstore/NAME
echo -n (read -sP "Secret: ") | sudo tee /etc/credstore/NAME > /dev/null
```

## Manual Backup Access

This works on any computer with restic, even if Nix, OpNix or the scheduled jobs are broken.
The values are in the 1Password items `Restic HOSTNAME` and `Restic`.

```bash
# needs bash, `nix shell nixpkgs#restic` provides restic
read -rsp "Password: " RESTIC_PASSWORD # credential
export RESTIC_PASSWORD

# offsite
read -rp "S3 key ID: " AWS_ACCESS_KEY_ID
read -rsp "S3 secret: " AWS_SECRET_ACCESS_KEY
export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY
export RESTIC_REPOSITORY=s3:https://s3.eu-central-2.wasabisys.com/mirkolenz-restic/HOSTNAME

# or local
read -rsp "REST password: " RESTIC_REST_PASSWORD
export RESTIC_REST_PASSWORD RESTIC_REST_USERNAME=mirkolenz
export RESTIC_REPOSITORY=rest:https://restic.lenz.casa/mirkolenz/HOSTNAME

restic snapshots
restic restore latest --target DIRECTORY
restic unlock # removes stale locks
restic forget --prune --group-by host --keep-within-hourly 24h --keep-within-daily 7d --keep-within-weekly 42d --max-unused 0
restic check
```

If `restic check` reports errors, do not prune, and follow the [troubleshooting guide](https://restic.readthedocs.io/en/stable/077_troubleshooting.html).

If the homelab is down, connect its backup disk to another Linux computer and use the folder `restic/mirkolenz/HOSTNAME` as `RESTIC_REPOSITORY`, which only needs the restic password.
After changes, run `sudo chown -R restic:restic /mnt/backup/restic/mirkolenz` on the homelab, since the REST server cannot read the new files otherwise.

Without the restic passwords, all backups are lost, so keep the 1Password Emergency Kit or a printout of them outside of all devices.

### Replace a Machine

A reinstalled machine with the same hostname continues its old repositories.
Restore a snapshot from before the reinstall while its backup jobs are still off, since new snapshots of an empty system soon replace the last good ones.
If the old machine was lost or stolen, first revoke its OpNix token, which reads the whole vault, then rotate all secrets in it.

### Rotate Credentials

After changing a value in 1Password, restart `opnix-secrets` on every machine that uses it (see [Secrets](#secrets)).

- **S3 key**: create a second one, switch all machines, then delete the first one.
- **REST password**: change `rest-password` and `rest-htpasswd`, and switch the homelab first.
- **Restic password**: add the new one to both repositories, switch the machine, then remove the old one.

```shell
sudo restic-local key add # same for restic-offsite
sudo restic-local key list # marks the current one
sudo restic-local key remove OLD_ID
```

A new restic password does not protect a repository whose old one leaked, since the key behind it stays the same.
In that case, switch the machine to the new password and delete its backups, the next run creates new repositories.

### Delete Backups of a Machine

Turn off its backup jobs first, or make sure that none is running if they should start over.

```shell
# local, on the homelab
sudo rm -r /mnt/backup/restic/mirkolenz/HOSTNAME

# offsite, with the S3 key from above
export RCLONE_S3_PROVIDER=Wasabi RCLONE_S3_ENV_AUTH=true
export RCLONE_S3_REGION=eu-central-2 RCLONE_S3_ENDPOINT=s3.eu-central-2.wasabisys.com
rclone delete :s3:mirkolenz-restic/HOSTNAME
```

The bucket keeps the deleted files for another 14 days.
To delete them right away, such as after a leak, use a temporary access key of the main Wasabi account.
Never leave out `HOSTNAME`, that deletes the backups of all machines for good.

```shell
rclone ls --s3-versions :s3:mirkolenz-restic/HOSTNAME # check what will be gone
rclone purge :s3:mirkolenz-restic/HOSTNAME
```

## Recipes

```shell
# installer images, also installer-apple-t2
nix build github:mirkolenz/infra#legacyPackages.x86_64-linux.installer-default.iso-installer
sudo caligula burn --hash skip --compression auto result/iso/*.iso

# Raspberry Pi SD card, grows on first boot, about 15 minutes without /dev/kvm
nix build github:mirkolenz/infra#nixosConfigurations.raspi.config.system.build.diskoImages
sudo caligula burn --hash skip --compression auto result/main.raw.zst
sudo rpi-eeprom-update -a && sudo reboot  # EEPROM updates are manual

# password hash, also re-encrypts the GNOME keyring of a running session
sudo nix run github:mirkolenz/infra -- passwd MACHINE USER

# MakeMKV needs sg to find the drive
sudo modprobe sg && nix run github:mirkolenz/infra#makemkv

sudo podman run --rm --subuidname=$USER ubuntu cat /proc/self/uid_map
zellij web --create-token
```

### SSH Keys

Keys live in the 1Password vault `Mirko`, long-lived ones also in [identity.nix](modules/core/identity.nix) and [op.nix](modules/programs/op.nix).

```shell
ssh -t USER@HOST "umask 077; mkdir -p ~/.ssh; vim ~/.ssh/authorized_keys"  # paste the public key
ssh-keygen -t ed25519 -a 128 -C "USER@HOST" -f ~/.ssh/id_ed25519
```

### S3 Binary Cache

`flakectl` can replace Cachix with an S3 bucket such as Cloudflare R2.

1. Create a bucket with a public domain and a write token, and a signing key with `nix key generate-secret --key-name DOMAIN-1`.
2. Add the repository secrets `CACHE_SIGNING_KEY`, `CACHE_ACCESS_KEY_ID`, `CACHE_SECRET_ACCESS_KEY` and variables `CACHE_BUCKET`, `CACHE_ENDPOINT`.
3. Replace the Cachix substituter in `flake.nix` and `*.cachix.org` in the agent sandbox.
4. In `checks.yaml`, set `secret-key-files`, export the AWS keys, push with the command below, and run `cache gc` with the same arguments on `main`.

```shell
nix run . -- --cache "s3://$CACHE_BUCKET?endpoint=$CACHE_ENDPOINT&region=auto&compression=zstd" check build
```