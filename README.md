# multiseat-kit

Patches, build scripts and notes for running **one PC as two (or more) workstations** with
systemd-logind multiseat on **Linux Mint 22 / Ubuntu 24.04, LightDM and X11**.

Multiseat mostly works out of the box: logind assigns GPUs and input devices to seats, LightDM
starts one X server and one greeter per seat. What does not work out of the box is the long tail:
display numbers that change on every boot, a machine that never suspends while a seat shows the
login screen, desktop components that assume they own the whole machine. This repository collects
what we needed to fix on a real two-seat machine in daily use, so others don't have to find it all
again.

## What is in here

| | Problem | Fix |
|---|---|---|
| [`patches/lightdm`](patches/lightdm) | X display numbers depend on which seat starts first (`:0`/`:1` swap between boots), so scripts and remote tools hit the wrong screen | New seat option `desired-display-number`. Based on [ubuntu/lightdm#350](https://github.com/ubuntu/lightdm/pull/350), plus a fix so two seats starting at the same time can't get the same number, and Xvnc keeps working |
| [`patches/slick-greeter`](patches/slick-greeter) | A seat showing the greeter never reports idle, so `IdleAction=suspend` in logind never fires and the machine runs all night | slick-greeter reports idle to logind after `idle-hint-timeout` seconds (default 300). Submitted upstream as [linuxmint/slick-greeter#300](https://github.com/linuxmint/slick-greeter/pull/300) |
| [`patches/gvfs`](patches/gvfs) | Every user's file manager offers to mount every USB stick, including the ones plugged into the other seat (and then asks for an admin password) | Backport of the fix in gvfs 1.62 ([MR !221](https://gitlab.gnome.org/GNOME/gvfs/-/merge_requests/221)) to Ubuntu 24.04's gvfs 1.54: the udisks2 volume monitor only shows drives on the seats where the user has an active session. Also backported from gvfs 1.55: mounts of other users under `/media/<user>/` are no longer shown. Plus a small fix for monitors that run inside a session, which the upstream commit left out |
| [`docs/pitfalls.md`](docs/pitfalls.md) | Everything else we ran into | Workarounds, and where the proper fix belongs |
| [`examples`](examples) | | Working configuration for a two-GPU setup |

## Build and install

The scripts build the package your system already has, plus the patch, with `+ms1` appended to the
version. Nothing else changes.

```bash
sudo apt install dpkg-dev devscripts quilt git curl
build/build-lightdm.sh          # Ubuntu's lightdm, source from Launchpad
build/build-slick-greeter.sh    # Linux Mint's slick-greeter, source from GitHub
build/build-gvfs.sh             # Ubuntu's gvfs, source from Launchpad (many build dependencies)
sudo apt install ./out/lightdm_*+ms1_amd64.deb ./out/slick-greeter_*+ms1_amd64.deb
sudo apt install ./out/gvfs*+ms1_*.deb    # all gvfs packages together, same version
```

Prebuilt packages for Linux Mint 22 / Ubuntu 24.04 (amd64) are attached to the
[releases](https://github.com/leistungsverstaerker/multiseat-kit/releases), built from exactly
these scripts. Building yourself is the better choice once your distribution ships a newer version.

If build dependencies are missing, the script prints the `apt install` line. The lightdm and
slick-greeter patches only add an option, so these packages behave exactly like the originals until you use it:

```ini
# /etc/lightdm/lightdm.conf.d/80-multiseat.conf
[Seat:seat0]
desired-display-number=0
[Seat:seat1]
desired-display-number=1
```

```ini
# /etc/lightdm/slick-greeter.conf (optional, default is 300)
[Greeter]
idle-hint-timeout=300
```

**Updates:** when Ubuntu or Mint ship a newer version, apt replaces our package. Nothing breaks: the
option is then ignored and you are back to the stock behaviour. Run the build script again to get
the patch back. To keep our build until you rebuild: `sudo apt-mark hold lightdm slick-greeter`
(remember to `unhold`, or you miss security updates).

**gvfs and your own mounts:** like gvfs 1.55 and later, the patched gvfs only shows direct children
of `/media` and everything under `/media/$USER`. A network share in `/etc/fstab` at e.g.
`/media/nas/files` disappears from the file manager sidebar; add `x-gvfs-show` to its options to
bring it back (no remount needed).

gvfs gets security updates often, so don't hold it: rebuild after each update instead. Until you
do, the stock gvfs is back and shows every drive to everyone again (annoying, not dangerous: mounting
a drive of another seat still needs an admin password).

**Going back:** `sudo apt install --allow-downgrades lightdm=<version>` (same for slick-greeter and the gvfs packages)
with the versions from `apt-cache policy lightdm slick-greeter gvfs`.

## Tested on

Linux Mint 22.3 (Ubuntu 24.04), kernel 6.8, Cinnamon on X11, LightDM 1.30 + slick-greeter 2.2.6.
Two seats: seat0 on a discrete AMD GPU, seat1 on the integrated AMD GPU with a monitor USB hub and
Bluetooth input devices. In daily use since November 2026.

gvfs test: an internal disk on seat0 and a USB stick on either seat, checked with `gio mount -li` in
both users' sessions, with stock gvfs (bug present) and patched gvfs (each user sees only their
seat's drives and mounts). The volume monitor runs as a systemd user service there, so patch 0002
(monitor running inside a session) is built but not exercised.

## How this was made

The code, the tests and most of the text in this repository were written with
[Claude](https://claude.ai) (Anthropic) as a coding assistant. Every change was tested on the
machine described above before it went in here. Issues and pull requests are welcome.

## License

GPL-3.0, same as LightDM and slick-greeter. See [LICENSE](LICENSE).
