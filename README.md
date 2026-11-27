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

Each script takes the newest version of the package in your apt sources, applies the patch and
builds it with our revision appended (`+ms1` for lightdm and slick-greeter, `+ms2` for gvfs). Nothing
else changes. Source packages (`.dsc` + tarballs) land in `out/source/`.

```bash
sudo apt install dpkg-dev quilt git curl
build/build-lightdm.sh          # Ubuntu's lightdm, source from Launchpad
build/build-slick-greeter.sh    # Linux Mint's slick-greeter, source from GitHub
build/build-gvfs.sh             # Ubuntu's gvfs, source from Launchpad (many build dependencies)
```

If build dependencies are missing, the script stops and prints the `apt install` line. At the end it
prints the exact install command for what it built, e.g.:

```bash
sudo apt install ./out/lightdm_1.30.0-0ubuntu14+ms1_amd64.deb
sudo apt install ./out/gvfs_*+ms2_amd64.deb ./out/gvfs-*+ms2_*.deb   # all gvfs packages together
```

**Prebuilt packages** for Linux Mint 22 / Ubuntu 24.04 (amd64) are attached to the
[releases](https://github.com/leistungsverstaerker/multiseat-kit/releases), built with the scripts of
that release, with the source packages next to them. Use them only if `apt-cache policy lightdm gvfs`
shows exactly the version they are based on (see the release notes). If your distribution already
has a newer version, installing them would be a downgrade (apt asks), and you would lose its security
fixes: build yourself instead. Download with `gh release download <tag>` or a browser; GitHub shows
`~` in version numbers as `.` in file names, that does not matter to apt.

### Configuration

lightdm only changes behaviour when you set the option:

```ini
# /etc/lightdm/lightdm.conf.d/80-multiseat.conf
[Seat:seat0]
desired-display-number=0
[Seat:seat1]
desired-display-number=1
```

slick-greeter reports idle to logind **by default** after 300 seconds without input. That only has an
effect if logind is configured to act on idle (`IdleAction=` in `/etc/systemd/logind.conf.d/`); then
the machine can also suspend while a seat shows the login screen, which is the point. The actual
delay is `idle-hint-timeout` plus `IdleActionSec`. To switch it off:

```ini
# /etc/lightdm/slick-greeter.conf
[Greeter]
idle-hint-timeout=0
```

gvfs: like gvfs 1.55 and later, the patched gvfs only shows direct children of `/media` and
everything under `/media/$USER`. A network share in `/etc/fstab` at e.g. `/media/nas/files`
disappears from the file manager sidebar; add `x-gvfs-show` to its options to bring it back (no
remount needed). The gvfs patch only hides other seats' drives from the file manager, it is not a
security boundary: `udisksctl` still sees everything, and mounting another seat's drive asks for
authentication as before (for a member of the `sudo` group that is their own password).

### Updates

Run `build/check.sh` after system updates. It tells you whether our packages are still installed and
whether the distribution has a newer version than the one ours is based on.

- **A normal update** (security fix, new upstream version) has a higher version than ours, so apt
  replaces our package. Nothing breaks, you are back to stock behaviour until you rebuild. gvfs gets
  such updates often.
- **A no-change rebuild** by Ubuntu (version like `1.30.0-0ubuntu14build0.24.04.1`) sorts *below*
  ours (`1.30.0-0ubuntu14+ms1`), so apt keeps ours and never installs it. `build/check.sh` reports this
  as REBUILD.
- `apt-mark hold` keeps our packages through updates, but also blocks security fixes. Don't use it
  for gvfs.

### Going back

Install the stock versions again, with the version numbers from `apt-cache policy <package>`:

```bash
sudo apt install --allow-downgrades lightdm=1.30.0-0ubuntu14
sudo apt install --allow-downgrades slick-greeter=2.2.6+zena
sudo apt install --allow-downgrades gvfs=V gvfs-backends=V gvfs-common=V gvfs-daemons=V gvfs-fuse=V gvfs-libs=V
```

(for gvfs, replace `V` with the version, e.g. `1.54.4-0ubuntu1~24.04.5`, and list every gvfs package
you have installed in one command).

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
machine described above before it went in here, except where noted: gvfs patch 0002 (see above) and
the Xvnc part of the lightdm fix, which is covered by lightdm's own test suite (all tests pass on
upstream `main` with the fix) but was not run on real hardware. An independent review found no
critical problems; its findings are fixed in v0.2.1. Issues and pull requests are welcome.

## License

Scripts and documentation: GPL-3.0, see [LICENSE](LICENSE). Each patch is under the license of the
project it applies to: LightDM and slick-greeter GPL-3.0, gvfs LGPL-2.0-or-later (patches 0001 and
0003 are unchanged upstream commits). The source for every package in a release is attached to that
release.
