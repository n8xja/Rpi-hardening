# What is left out, and why

The aim is CIS Debian Linux 13, Level 1 (Server). Control numbers follow version 1.0.0 of the
benchmark, as used by the public
[ansible-lockdown role](https://github.com/ansible-lockdown/DEBIAN13-CIS). CIS has since published
1.1.0, so some numbers may differ. This project is not a CIS certification.

| Control | Decision | Reason |
| --- | --- | --- |
| 1.1.1.10 USB storage | Not blocked | The driver is built into the Pi kernel, so the CIS method has no effect. |
| 1.1.2 Separate partitions | Skipped | Splitting an SD card adds risk and wastes space. `/tmp`, shared memory and the boot partition are restricted instead. |
| 1.4.1 Bootloader password | Skipped | It applies to GRUB, which a Pi does not use. |
| 3.1.2 Wireless off | Skipped | Wi-Fi is how the Pi connects. |
| 4.1.4 Outgoing traffic refused | Skipped | Level 2. It can break updates and time synchronisation. |
| 5.2.3 Separate sudo log | Adapted | Sudo already writes to the journal. A second file means more card writes. |
| 5.3 Password quality and history | Skipped | Network logins use keys. The one password is set once, by you, so choose a strong one. |
| 5.3.3.1 Failed-login lockout | Adapted | Same limits as CIS. The CIS layout also clears the counter on every SSH key login, so only a correct password clears it here. |
| 5.3.3.4.1 `nullok` | Skipped | Debian restores it on updates. The check confirms that no account has an empty password. |
| 5.4.1 Password expiry | Skipped | An expired password can lock out someone who only uses a key. |
| 6.2 `auditd` | Skipped | Level 2, and it writes to the card continuously. |
| 6.3 AIDE | Skipped | It rereads the whole card, and its records sit where an intruder could change them. `dpkg --verify` covers packaged files. |

## Not added

- **`fail2ban`:** SSH accepts keys only, and OpenSSH already slows down repeated failures.
- **`rsyslog`:** it would store the journal a second time.

## Risk that remains

Anyone who can take the SD card out can read it. Keep the Pi somewhere safe.

## Raspberry Pi 4 and 5

The playbook does the same on both. The kernel options it depends on are identical, and the
setting that turns Bluetooth off selects the right version for each model by itself.
