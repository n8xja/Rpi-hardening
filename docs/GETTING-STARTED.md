# Step-by-step guide

You need about an hour, most of it waiting. You do not need to know Linux.

**How to read this guide.** Text in a grey box is a command. Copy it, paste it into the terminal
window and press Enter. Replace the parts in CAPITALS with your own values.
When you type a password in a terminal, nothing appears on the screen. That is normal.

| Word | Meaning |
| --- | --- |
| Terminal | The window where you type commands. |
| SSH | A secure way to control the Pi from your computer. |
| SSH key | A pair of files that proves who you are. The *public* half goes on the Pi. The *private* half never leaves your computer. |
| IP address | The Pi's number on your network, such as `192.168.1.50`. |
| `sudo` | Runs one command as the administrator. |
| Ansible | The program that reads this playbook and carries it out. |

## What you need

- A Raspberry Pi 4 or 5, its power supply and a microSD card (16 GB or more).
- A computer with an SD card reader, on the same network as the Pi.
- Your Wi-Fi name and password.

## Step 1. Open a terminal on your computer

- **Mac:** open the app called Terminal.
- **Linux:** open your terminal app.
- **Windows:** Ansible needs a small Linux system inside Windows, called WSL.
  1. Right-click the Start button and open **Terminal (Admin)** or **PowerShell (Admin)**.
  2. Run `wsl --install`, then restart the computer.
  3. Open **Ubuntu** from the Start menu and choose a user name and password when asked.

  Use the Ubuntu window for every command in this guide.

## Step 2. Install Ansible

- **Mac:** install [Homebrew](https://brew.sh) if you do not have it, then:

  ```
  brew install ansible git
  ```

- **Windows (in the Ubuntu window) and Ubuntu or Debian Linux:**

  ```
  sudo apt update
  sudo apt install -y pipx git
  pipx install ansible-core
  pipx ensurepath
  ```

  Close the window and open it again.

Check that it worked:

```
ansible --version
```

The first line should show `core 2.18` or a higher number.

## Step 3. Create an SSH key

First see whether you already have one:

```
ls ~/.ssh/id_ed25519.pub
```

If it says "No such file", create one. Press Enter to accept the suggested location.
A passphrase is optional but safer.

```
ssh-keygen -t ed25519
```

Now show the public half. You need this line in the next step.

```
cat ~/.ssh/id_ed25519.pub
```

> Never share the file *without* `.pub` in its name. That is the private half.

## Step 4. Prepare the SD card

This erases everything on the card.

1. Install [Raspberry Pi Imager](https://www.raspberrypi.com/software/) and put the card in your computer.
2. Choose your Pi model.
3. For the operating system, choose **Raspberry Pi OS (other)**, then **Raspberry Pi OS Lite (64-bit)**.
4. Choose your SD card.
5. When asked about settings, fill in:
   - a **host name**, such as `mypi`
   - a **user name and a strong password**. Write both down, because you need them later.
   - your **Wi-Fi** name, password and country
   - **SSH**: turn it on, choose public key login and paste the line from Step 3.
6. Write the card. Put it in the Pi, connect the power and wait five minutes.

The exact wording in Imager can differ slightly between versions.

## Step 5. Find the Pi's IP address

Open your router's page or app and look for a list of connected devices. Find the host name you
chose and note its IP address.

While you are there, look for a setting called **DHCP reservation**, **static lease** or
**reserve IP** and turn it on for the Pi. Otherwise its address may change later.

## Step 6. Log in once by hand

```
ssh USERNAME@IP_ADDRESS
```

For example, `ssh pi@192.168.1.50`. The first time, it asks whether you want to continue
connecting. Type `yes`.

You are now typing on the Pi. Check that your password works:

```
sudo -k
sudo true
```

- If it asks for your password and then shows nothing, all is well.
- If it does not ask, or you have no password, set one by running `sudo passwd USERNAME`.

Leave the Pi with:

```
exit
```

## Step 7. Download this playbook

```
cd ~
git clone https://github.com/n8xja/Rpi-hardening.git rpi-hardening
cd rpi-hardening
```

> On Windows, keep the folder inside Ubuntu, as above. Under `/mnt/c`, Ansible ignores
> this playbook's settings.

## Step 8. Tell it about your Pi

```
cp inventory.example.ini inventory.ini
nano inventory.ini
```

Change the last line so that it has your Pi's IP address and your user name:

```
mypi ansible_host=192.168.1.50 ansible_user=pi
```

Press **Ctrl+O** and Enter to save, then **Ctrl+X** to close.

Test the connection. It asks for a **BECOME password**, which is your Pi user's password.

```
ansible all -m ping
```

You should see `SUCCESS` and `pong`. Do not go on until this works.

## Step 9. Run it

```
ansible-playbook harden.yml
```

Enter the Pi password again. Then leave the window open and keep the computer awake.

- `ok` and `changed` are good. `skipping` is normal.
- The Pi restarts once or twice. Long pauses are normal.
- `failed=0` on the last lines means it worked.

At the end it shows a list of checks. **PASS** is good. **EXCEPTION** is something left out on
purpose. **INFO** is something to know, not a problem. **FAIL** needs attention. The list is also saved in the `reports` folder.

You can run the playbook again at any time. It changes only what is not already right.

## Step 10. Keep these in mind

- Keep your private SSH key and your Pi password safe. **Back up the key**, because without it
  you cannot log in over the network.
- Log in as before, with `ssh USERNAME@IP_ADDRESS`.
- The Pi installs updates every night and restarts around 04:00 when it needs to.
- Shut the Pi down with `sudo poweroff` before you unplug it. Pulling the plug can lose up to a day of logs.
- To check the Pi again later, run `ansible-playbook check.yml`. Do this about once a month.
  The part called **Update health** shows when updates last succeeded and whether a restart is waiting.
  Right after the first run it says "not yet", because the first automatic update happens overnight.

## Opening the firewall for something new

Only SSH is allowed in. If you later install a web server, for example, open its port on the Pi:

```
sudo ufw allow 80/tcp
```

The check then reports that something other than SSH accepts connections, which is correct.

Planning to use Docker? Remove `overlay` from `harden_blocked_modules` in `group_vars/all.yml`,
run the playbook again, and read about how Docker handles `ufw`. Ports that Docker publishes
bypass the firewall rules.

## Troubleshooting

**The playbook stops with "unreachable" or a login error.**
Wait six minutes, then try to log in by hand as in Step 6. Changes to SSH, the firewall and
`sudo` undo themselves if the playbook could not log back in. Then run the playbook again.

**"Permission denied (publickey)".**
The Pi does not have your key, or the user name is wrong. Check the user name in `inventory.ini`.

**"Incorrect sudo password" or "Missing sudo password".**
Use the password of the Pi user, not your computer's password. After five wrong attempts the
account is locked for 15 minutes.

**"REMOTE HOST IDENTIFICATION HAS CHANGED".**
This is expected if you have just reinstalled the Pi. Remove the old record and log in again:
`ssh-keygen -R IP_ADDRESS`. If you did not reinstall it, find out why before you continue.

**"needs both a password (for sudo) and an SSH key".**
Do Step 6 again and set a password.

**The Pi does not start again.**
1. Unplug the Pi and put the card in your computer. A drive called `bootfs` appears.
2. On it, delete `cmdline.txt` and rename `cmdline.txt.before-hardening` to `cmdline.txt`.
3. Put the card back and start the Pi. In `group_vars/all.yml`, change `harden_apparmor` to `false`
   before you run the playbook again.

**The check says updates are old, or a restart has been waiting for days.**
Updates run between 02:00 and 03:30, so the Pi must be on, or it catches up soon after it starts.
If the Pi was off, leave it on overnight and check again. Otherwise log in to the Pi and look at the reason:

```
sudo tail -n 30 /var/log/unattended-upgrades/unattended-upgrades.log
```

- "Last download of the update list" is old: the Pi cannot reach the internet. Check your Wi-Fi and router.
- "Last successful automatic update" is old: the log usually names the package that failed.
- A restart is waiting: run `sudo reboot`.

**You lost your SSH key.**
Connect a screen and keyboard to the Pi and log in with your user name and password.

**Start over.**
Write the SD card again from Step 4. This erases everything on it.
