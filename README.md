# Raspberry Pi hardening playbook

This makes a freshly installed Raspberry Pi much harder to break into. It follows the
[CIS Benchmark for Debian 13](https://www.cisecurity.org/benchmark/debian_linux), Level 1,
adjusted for a Pi that runs from an SD card.

You run it from your own computer. It connects to the Pi, makes the changes, restarts the Pi
and then checks its own work. Allow 15 to 45 minutes, most of it waiting for updates.

> **Status: not yet tested on a real Raspberry Pi.** It has been run on simulated Debian 13 systems.
> Try it on a spare SD card first.

**New to this?** Follow [the step-by-step guide](docs/GETTING-STARTED.md). It assumes no experience.

## What it works with

- Raspberry Pi 4 and Raspberry Pi 5. The steps are the same for both.
- Raspberry Pi OS **Lite, 64-bit**, based on Debian 13 ("trixie").
- A fresh install, with nothing else set up on it yet.

## What it changes

- **Login:** SSH keys only, one named user, no root login, and `sudo` always asks for a password.
- **Network:** a firewall refuses everything except SSH. Bluetooth is off.
- **Software:** unused packages are removed. Four are added: `ufw`, `unattended-upgrades`, `log2ram` and `apparmor`.
- **Updates:** installed every night. The Pi restarts itself around 04:00, only when an update needs it.
- **SD card:** logs are kept in RAM and saved to the card once a day and at shutdown. Swap stays in RAM.

What it leaves out, and why, is in [docs/EXCEPTIONS.md](docs/EXCEPTIONS.md).

## Before you run it

- Names ending in `.local` (such as `raspberrypi.local`) stop working. Use the Pi's IP address.
- Raspberry Pi Connect, Bluetooth, camera tools, Windows file sharing, NTFS support and compilers are removed.
  To keep one, delete its name from the list in `group_vars/all.yml` first.
- Your Pi user needs a password as well as an SSH key.

## Quick start

For people who already use Ansible (ansible-core 2.18 or newer, on Linux, macOS or WSL):

```
cp inventory.example.ini inventory.ini   # then edit the address and user name
ansible all -m ping
ansible-playbook harden.yml
```

Run only the check, changing nothing: `ansible-playbook check.yml`

The check also reports the last successful automatic update and whether a restart is waiting.

## If something goes wrong

A risky change to SSH, the firewall or `sudo` undoes itself after five minutes unless the
playbook manages to log in again. Wait, then see
[Troubleshooting](docs/GETTING-STARTED.md#troubleshooting).

## Licence

[MIT](LICENSE)
