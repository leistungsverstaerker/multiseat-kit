# Multiseat pitfalls on Mint/Ubuntu with LightDM and X11

What we ran into on a two-seat machine (Linux Mint 22, Cinnamon, LightDM, two AMD GPUs), what we
did about it, and where a proper fix would belong. Most of these are not bugs in a single program:
the program simply has no idea that there is more than one seat.

Short form of each entry: **Symptom** · *workaround* · where it belongs.

## Seat setup

**The other seat's monitor shows my greeter after a cold boot.**
*Never put `Device` sections into `/etc/X11/xorg.conf.d/`. Give each seat its own config via
`xserver-command=X -config /etc/X11/xorg-seatN.conf` with a fixed `BusID` and
`AutoAddGPU`/`AutoBindGPU` off.* Xorg already honours `ID_SEAT` (`-seat`); the trap is that every X
server reads `xorg.conf.d`. See [examples](../examples).

**Display numbers swap between boots (`:0`/`:1`).**
LightDM hands out numbers in start order, and logind announces both seats at once.
*Patched lightdm in this repository, option `desired-display-number`.* Upstream:
[ubuntu/lightdm#350](https://github.com/ubuntu/lightdm/pull/350) (open since 2024).

**A monitor hub or a wireless receiver lands on the wrong seat depending on the USB port.**
`loginctl attach` writes rules by sysfs path, so a different port means a different seat.
*udev rule by vendor:product instead, see `examples/72-seat1.rules`.* Belongs in a setup tool.

**Bluetooth keyboard/mouse always end up on seat0.**
They hang off the Bluetooth adapter via `uhid` and inherit nothing from the USB tree.
*udev rule matching `ATTRS{uniq}` (the device's Bluetooth address).* Matching by vendor would also
catch the other seat's devices of the same brand.

**A group change (e.g. `render`, `audio`) only applies after logging out and in again.**
Normal Linux behaviour, just easy to forget when testing seat1 remotely.

**Changes to `lightdm.conf` need a restart of lightdm.** Restarting only the greeter of one seat
(`dm-tool`, `terminate-session`) can leave that seat with a black screen. *`systemctl restart
lightdm` (ends every session on every seat) or reboot.*

## Power

**The machine never suspends while a seat shows the login screen.**
logind's `IdleAction=` only fires when *all* sessions are idle, and the greeter session never says
it is. *Patched slick-greeter in this repository (`idle-hint-timeout`; the machine then suspends
after `idle-hint-timeout` plus `IdleActionSec`).* Before that we used
autologin on seat1. Upstream: [linuxmint/slick-greeter#300](https://github.com/linuxmint/slick-greeter/pull/300).

**One user's desktop suspends the whole machine** while the other seat is in use.
cinnamon-settings-daemon (and gnome-settings-daemon) suspend on their own idle timer without
looking at other seats. *Disable suspend in the desktop power settings (lock them with dconf) and
let logind do it: `IdleAction=suspend`, `IdleActionSec=30min` in `/etc/systemd/logind.conf.d/`.*
Same issue open in GNOME since 2020 ([gsd#611](https://gitlab.gnome.org/GNOME/gnome-settings-daemon/-/issues/611)).

**A session stuck in state `closing` blocks suspend.**
logind counts it as not idle. *`systemctl stop session-<id>.scope`.* Cause is usually a process
that detached from the session.

**An SSH login keeps the machine awake.** It is a logind session too: with a terminal it counts as
idle only once the terminal has been idle for `IdleActionSec`, without one (`ssh host command`,
scripts, tunnels) it never does. Easy to miss while testing the other seat remotely.

**The desktop's own "don't suspend" settings only cover that user's session.** To keep the whole
machine awake, take a logind inhibitor (`systemd-inhibit --what=idle …`): those apply to all seats.
Check with `systemd-inhibit --list`.

## Storage, phones, cameras

**User A's file manager offers to mount user B's USB stick** (and asks for authentication).
gvfs' udisks2 monitor runs outside the session and treats every drive as local. Fixed upstream in
gvfs 1.62 ([MR !221](https://gitlab.gnome.org/GNOME/gvfs/-/merge_requests/221)); Ubuntu 24.04 ships
1.54 without it. *Patched gvfs in this repository; additionally a polkit rule denying
`org.freedesktop.udisks2.*-other-seat`, so the password dialog never appears.*

**User A's sidebar shows user B's mounted stick** (`/media/B/...`), which A can't open anyway.
gvfs 1.54 shows everything under `/media`. Fixed in gvfs 1.55 (commit `ee1b0ddf`), backported in this
repository. Side effect: shares mounted at `/media/<dir>/<share>` need `x-gvfs-show` in `/etc/fstab`.

**Phones (MTP) and cameras (gphoto2) show up on both seats.** gvfs' MTP and gphoto2 monitors have no
seat filter at all. *udev: give the seat1 devices only `uaccess` (no `plugdev` group for the seat1
user), mask the MTP monitor where not needed.* Belongs in gvfs.

## Bluetooth

**The seat1 user's Bluetooth applet switches the only adapter off for everybody.**
blueman's PowerManager/KillSwitch plugins act system wide. *Disable the plugins
`PowerManager`, `KillSwitch`, `AutoConnect` for that user.* Related:
[blueman#3509](https://github.com/blueman-project/blueman/issues/3509).

**Pairing requests pop up on the wrong seat.** They go to the agent of the session that started
first. BlueZ does not plan seat support ([bluez#957](https://github.com/bluez/bluez/issues/957)).
Pair from the seat that registered the agent.

## Audio

**seat1's PipeWire grabs seat0's HDMI audio.** Membership in group `audio` gives access to every
sound card, bypassing seat assignment. *Remove the seat users from `audio`;* `uaccess` via the seat
rule is enough.

## Graphics

**Render offload (PRIME) silently falls back to the integrated GPU.** Without access to the other
GPU's `renderD12x`, Mesa picks what it can open. *Seat user needs group `render`.*

**Chrome with PRIME: H.264 videos stay white, sound plays.** On X11 Chrome takes its buffer device
from the X server (seat GPU) but renders on the offload GPU, and VA-API decodes on a third choice.
*chrome://flags → "Hardware-accelerated video decode" → Disabled* (decoding on the CPU; WebGL stays
on the fast GPU). Similar: [crbug 559592117](https://issues.chromium.org/issues/559592117).

**Small integrated GPU + 4K monitor + Chrome = stalls.** Hardware limit, not multiseat. Offload
Chrome to the bigger GPU (`DRI_PRIME`, or `device_id` in `~/.drirc`).

## Hardware, not multiseat

These looked like seat problems and were not: a USB 3 hub in a monitor dropping its SuperSpeed half
(signal/contact problem, `error -71` at enumeration); a card reader detected only every fourth try
(defective); a Bluetooth stick unknown to the kernel (USB ID missing in `btusb`). Rule of thumb:
if the device misbehaves the same way on seat0, it is not the seat.
