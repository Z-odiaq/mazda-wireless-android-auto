# Wireless Android Auto for Mazda Connect

Adds Android Auto to older Mazda Connect systems, over the USB cable or over Wi-Fi. Copy it to a USB stick, plug it in and press YES. The car needs no other tweak, and everything is on the stick.

If your car already has the Android Auto app from MZD-AIO, this replaces it and fixes its stutters, pauses and slow Wi-Fi.

**Used in one car only:** Mazda 2 (2017), Mazda Connect 56.00.240B-ADR, Pixel 8 Pro. That car already had MZD-AIO. The installer and remover were tested on a copy of the car's files, with and without MZD-AIO, but not yet from a real USB stick. Changing system files can break the car's screen. Use this at your own risk, and only while parked.

## Will it work in my car?

Look in Settings > System > About on the car's screen.

| Car software | Installer |
|---|---|
| 56.00.x | Yes. Tested on 56.00.240B |
| 55.00.x, 58.00.x, 59.00.x, 70.00.000 to 70.00.335 | Installs after a warning. Not tested in a car |
| Older than 55, or newer than 70.00.335 | Refuses, and changes nothing |

Newer software may block scripts from USB sticks (reported from 59.00.502 on). Nothing happens then when you plug in the stick. You would need SSH access first.

## Install

1. Format a USB stick as FAT32 and copy everything **inside** the `usb` folder to it. `tweaks.sh` must be at the top of the stick, not in a folder.
2. Park, start the car and wait until the screen is ready. Plug in the stick. A question appears after a minute or so. Choose YES.
3. Remove the stick when the screen says so. The screen restarts by itself.
4. Android Auto is now in the car's Applications list.

## Prepare your phone, once

1. For the cable, plug the phone in. Nothing else is needed.
2. For Wi-Fi, open the Android Auto settings on the phone and tap the version number until developer mode turns on.
3. Turn on the phone's hotspot (use 2.4 GHz if it offers a choice). In the car, open the Wi-Fi settings, choose the hotspot and type its password.

## Every drive over Wi-Fi

1. Turn on the hotspot. The car turns on its Wi-Fi and joins by itself.
2. On the phone, open the Android Auto settings, tap the three dots and choose **Start head unit server**.
3. Android Auto opens in the car. If it does not, open Android Auto in the Applications list. It shows what is missing and has Start and Stop buttons.

If the car knows several networks that are in range together, write your hotspot's name in `settings.txt` on the stick before you install. The car then prefers it.

## If you changed things yourself

The installer does not compare your files with known versions. It adds and removes its own lines in the car's start script, app list and settings, and leaves your other lines alone. Only the Android Auto app itself (its programs and its page) is replaced. Your copy of it is kept and comes back when you remove this one. You can also edit any file on the stick before you install.

## Remove it

Put an empty file named `UNINSTALL` on the same stick and plug it in. The car goes back to how it was. If it had an older Android Auto app from MZD-AIO, that one comes back.

## What is different from the MZD-AIO app

| Problem | Cause | Fix |
|---|---|---|
| Music stutters over Wi-Fi | Late packets left gaps, and the phone waited after every packet | A 750 ms music buffer (`aabuf.so`), and the phone may send 8 packets ahead |
| Sometimes music plays about 5 seconds, then pauses | The app is force-closed when Wi-Fi appears and leaves two sound sessions open | The start script closes them |
| Black picture after a forced restart | A leftover video lock | The start script removes it when no program uses it |
| Wi-Fi takes minutes to turn on | The firewall step ran at the lowest priority | Higher priority. On the test car that step went from 125 s to 3 s |
| The car asks for the hotspot password again | Phones change the hotspot's address at every start, and the car remembers the address | `aa-wifi.sh` finds it by name |
| The AIO Speedometer slows the car all the time | It reads data from startup | The installer edits the speedometer (if installed) that is in the car, so your own changes to it stay. It reads data only while it is open. The small status bar speedometer is off. Set `SPEEDOMETER_ON_DEMAND=no` to skip this |

## What the installer changes

- The programs go to `/tmp/mnt/data_persist/dev/bin`, and the app page to `/jci/gui/apps/_androidauto`.
- `stage_wifi.sh` starts the app with the car. `start_network.sh` gets the firewall priority.
- If the car has no loader for extra apps, it adds the one from MZD-AIO. That needs changes in `opera.ini`, and on 59 and 70 in `systemApp.js`.
- It turns off the screen's watchdog in `sm.conf`, as MZD-AIO does, so that a fault cannot restart the screen forever.
- Originals are kept in `/tmp/mnt/data_persist/dev/bin/aa/orig` and `applist-orig`.

It writes no growing logs to the car's storage. The firewall stays on, and the status page only accepts connections from the car itself.

## If something goes wrong

- `install-log.txt` on the stick shows each step.
- `/tmp/headunit.log` in the car is the app's log, kept in memory only.
- `/tmp/aa-audio.stat` counts music gaps and connection stalls.
- `/tmp/mnt/data_persist/dev/bin/aa/wifi.log` shows how the car joined the network. It starts again at every start.

With SSH access, you can also copy the `usb` folder to the car's `/tmp` and run `sh install.sh` or `sh uninstall.sh`, then `reboot`.

## Building

- `src/build.sh` builds `aabuf.so` with clang and lld.
- `src/patch-headunit.py` makes the changed app from the original one.

## Credits and licenses

This project is GPL-3.0 (`LICENSE`). It includes work by others:

- **Claude AI**
- **Android Auto app** (`headunit`): [gartnera/headunit](https://github.com/gartnera/headunit), commit 9cadfdc, AGPL-3.0, with the two changes in `src/patch-headunit.py`. Originally by Mike Reid; Mazda version by its contributors.
- **App page, app loader, speedometer, USB start method:** [MZD-AIO](https://github.com/Trevelopment/MZD-AIO) by Trevelopment and contributors, GPL-3.0. The app page is by Herko ter Horst.
- **websocketd** by Joe Walnes, BSD-2-Clause.
- **libunwind**, MIT. **libgsth264parse** (GStreamer) and **libmfw_gst_isink** (Freescale), LGPL.
- `cmu_dataretrieval.up` is the car maker's own diagnostic package, as used by MZD-AIO to start scripts from a stick.

This project has no connection with Mazda or Google.
