#!/bin/bash
# Read-only check of the hardening. Changes nothing. Exit code 1 if anything fails.
# Usage: check.sh USER [apparmor: yes|no]
user=${1:?usage: check.sh USER [yes|no]}
apparmor=${2:-yes}
export LC_ALL=C PATH=/usr/sbin:/usr/bin:/sbin:/bin
pass=0 fail=0 excepted=0
# Updates run every night, so these limits allow for a night or two when the Pi was off.
update_max_days=3 restart_max_days=2
update_conf=/etc/apt/apt.conf.d/52-hardening-updates

result() { printf '%-9s %-14s %s\n' "$1" "$2" "$3"; }
check() { # id, description, command...
  local id=$1 text=$2
  shift 2
  if "$@" >/dev/null 2>&1; then
    result PASS "$id" "$text"; pass=$((pass + 1))
  else
    result FAIL "$id" "$text"; fail=$((fail + 1))
  fi
}
accept() { result EXCEPTION "$1" "$2"; excepted=$((excepted + 1)); }

mount_has() { # path, option...
  local options path=$1
  options=",$(findmnt -no OPTIONS --target "$path"),"
  [ "$(findmnt -no TARGET --target "$path")" = "$path" ] || return 1
  shift
  for option in "$@"; do [[ $options == *",$option,"* ]] || return 1; done
}
module_blocked() { modprobe -n -v "$1" 2>&1 | grep -q 'install /bin/false' && ! grep -qw "^$1" /proc/modules; }
kernel_is() { [ "$(sysctl -n "$1" 2>/dev/null)" = "$2" ]; }
ssh_is() { grep -qixF -- "$1" <<<"$ssh_settings"; }
absent() { ! dpkg-query -W -f='${db:Status-Status}' "$1" 2>/dev/null | grep -qx installed; }
installed() { ! absent "$1"; }
mode_max() { # path, highest mode allowed
  local mode
  mode=$(stat -c %a "$1") || return 1
  [ "$(stat -c %U "$1")" = root ] && (( (8#$mode & ~8#$2) == 0 ))
}
journal_is() { systemd-analyze cat-config systemd/journald.conf | grep -E "^$1=" | tail -n1 | grep -qx "$1=$2"; }
apt_has() { apt-config dump | grep -qF -- "$1"; }
no_output() { local found; found=$("$@" 2>/dev/null); [ -z "$found" ]; }
age_days() { echo $(( ($(date +%s) - $(stat -c %Y "$1")) / 86400 )); }
recent() { # id, description, file whose date is the last success
  local days when
  if [ -e "$3" ]; then
    days=$(age_days "$3")
    when=$(date -r "$3" '+%Y-%m-%d %H:%M')
    if [ "$days" -lt "$update_max_days" ]; then
      result PASS "$1" "$2: $when"; pass=$((pass + 1))
    else
      result FAIL "$1" "$2: $when, $days days ago"; fail=$((fail + 1))
    fi
  elif [ -e "$update_conf" ] && [ "$(age_days "$update_conf")" -lt "$update_max_days" ]; then
    result INFO "$1" "$2: not yet, automatic updates were set up recently"
  else
    result FAIL "$1" "$2: never"; fail=$((fail + 1))
  fi
}
restart_state() {
  local flag=/run/reboot-required days packages
  if [ ! -e "$flag" ]; then
    result PASS 1.2.2.1 "No restart is waiting"; pass=$((pass + 1))
    return
  fi
  days=$(age_days "$flag")
  packages=$(sort -u "$flag.pkgs" 2>/dev/null | paste -sd ' ')
  if [ "$days" -lt "$restart_max_days" ]; then
    result INFO 1.2.2.1 "A restart is waiting and should happen tonight (${packages:-no package named})"
  else
    result FAIL 1.2.2.1 "A restart has been waiting for $days days (${packages:-no package named})"
    fail=$((fail + 1))
  fi
}
only_ssh_listens() {
  # Ignores loopback, the DHCP client and mDNS-free link-local DHCPv6.
  ss -H -lntu | awk '{print $1, $5}' \
    | grep -vE ' (127\.|\[::1\])' | grep -vE '^udp .*:(68|546)$' | grep -vqE '^tcp .*:22$' && return 1
  return 0
}

ssh_settings=$(sshd -T 2>/dev/null)

echo "Model:  $(tr -d '\0' </proc/device-tree/model 2>/dev/null || echo unknown)"
echo "Kernel: $(uname -r)"
echo

echo "1. Initial setup"
for m in cramfs freevxfs hfs hfsplus jffs2 squashfs udf firewire_core; do
  check 1.1.1 "Kernel module $m is blocked" module_blocked "$m"
done
check 1.1.2.1 "/tmp is in RAM and cannot run programs" mount_has /tmp nodev nosuid noexec
check 1.1.2.2 "Shared memory cannot run programs" mount_has /dev/shm nodev nosuid noexec
check 1.4.2 "Boot partition is readable by root only" mode_max /boot/firmware 700
check 1.2.2.1 "Automatic updates are on" apt_has 'APT::Periodic::Unattended-Upgrade "1"'
check 1.2.2.1 "Automatic updates include the Raspberry Pi repository" apt_has 'site=archive.raspberrypi.com'
check 1.2.2.1 "Automatic restart after updates is on" apt_has 'Unattended-Upgrade::Automatic-Reboot "true"'
if [ "$apparmor" = yes ]; then
  check 1.3.1.2 "AppArmor is running" aa-enabled
  check 1.3.1.2 "AppArmor has loaded its rules" test -s /sys/kernel/security/apparmor/profiles
  check 1.5.3 "Programs cannot inspect each other's memory" kernel_is kernel.yama.ptrace_scope 1
else
  accept 1.3.1 "AppArmor is switched off in the settings"
  accept 1.5.3 "Yama is switched off along with AppArmor"
fi
check 1.5 "Core dumps from privileged programs are off" kernel_is fs.suid_dumpable 0
check 1.5 "Kernel log is restricted" kernel_is kernel.dmesg_restrict 1
check 1.5 "Kernel addresses are hidden" kernel_is kernel.kptr_restrict 2
check 1.5 "Memory layout is randomised" kernel_is kernel.randomize_va_space 2
check 1.5 "Hard links are protected" kernel_is fs.protected_hardlinks 1
check 1.5 "Symbolic links are protected" kernel_is fs.protected_symlinks 1
check 1.6 "Login banner is set" grep -q 'Authorized use only' /etc/issue.net

echo; echo "2. Services"
for p in avahi-daemon bluez rpcbind nfs-common rpi-connect-lite; do
  check 2.1 "Package $p is not installed" absent "$p"
done
check 2.1.23 "Only SSH accepts connections" only_ssh_listens
check 2.3.2 "Clock synchronisation is running" systemctl is-active systemd-timesyncd
check 2.4.1 "Scheduled jobs file is private" mode_max /etc/crontab 600
check 2.4.1 "Only root can schedule jobs" grep -qx root /etc/cron.allow

echo; echo "3. Network"
check 3.1.3 "Bluetooth is blocked" module_blocked bluetooth
for m in atm can dccp rds sctp tipc; do
  check 3.2 "Kernel module $m is blocked" module_blocked "$m"
done
for setting in ip_forward=0 conf.all.send_redirects=0 conf.default.send_redirects=0 \
  conf.all.accept_redirects=0 conf.default.accept_redirects=0 conf.all.secure_redirects=0 \
  conf.all.accept_source_route=0 conf.all.rp_filter=1 conf.all.log_martians=1 \
  icmp_echo_ignore_broadcasts=1 icmp_ignore_bogus_error_responses=1 tcp_syncookies=1; do
  check 3.3.1 "net.ipv4.${setting%=*} is ${setting#*=}" kernel_is "net.ipv4.${setting%=*}" "${setting#*=}"
done
if [ -d /proc/sys/net/ipv6 ]; then
  for setting in forwarding=0 accept_redirects=0 accept_source_route=0 accept_ra=0; do
    check 3.3.2 "net.ipv6.conf.all.${setting%=*} is ${setting#*=}" kernel_is "net.ipv6.conf.all.${setting%=*}" "${setting#*=}"
  done
fi

echo; echo "4. Firewall"
ufw_status=$(ufw status verbose 2>/dev/null)
check 4.1.2 "Firewall is on" grep -q 'Status: active' <<<"$ufw_status"
check 4.1.2 "Firewall starts at boot" systemctl is-enabled ufw
check 4.1.3 "Incoming connections are refused by default" grep -q 'deny (incoming)' <<<"$ufw_status"
check 4.1.2 "SSH is allowed" grep -qE '^22/tcp .*ALLOW IN' <<<"$ufw_status"

echo; echo "5. Access"
for setting in "permitrootlogin no" "passwordauthentication no" "kbdinteractiveauthentication no" \
  "permitemptypasswords no" "hostbasedauthentication no" "ignorerhosts yes" "permituserenvironment no" \
  "disableforwarding yes" "usepam yes" "banner /etc/issue.net" "loglevel VERBOSE" "logingracetime 60" \
  "maxauthtries 4" "maxsessions 10" "maxstartups 10:30:60" "clientaliveinterval 15" \
  "clientalivecountmax 3" "allowusers $user"; do
  check 5.1 "SSH: $setting" ssh_is "$setting"
done
check 5.1.1 "SSH settings file is private" mode_max /etc/ssh/sshd_config 600
check 5.2 "Sudo rules are valid" visudo -c
check 5.2.4 "Sudo always asks for a password" bash -c '! grep -rqE "^[^#]*NOPASSWD" /etc/sudoers /etc/sudoers.d'
check 5.2.6 "Sudo approval expires and stays in one terminal" grep -q 'timestamp_type=tty' /etc/sudoers.d/zz-hardening
check 5.2.7 "Nobody but root can use su" grep -qE '^auth required pam_wheel.so use_uid group=nosu' /etc/pam.d/su
check 5.3.3.1 "Repeated failed logins are locked out" bash -c 'grep -q "pam_faillock.so authfail" /etc/pam.d/common-auth && grep -q "pam_faillock.so preauth" /etc/pam.d/common-auth && grep -q "pam_faillock.so authsucc" /etc/pam.d/common-auth'
check 5.4.2.1 "Root is the only administrator account" test "$(awk -F: '$3 == 0 {print $1}' /etc/passwd)" = root
check 5.4.2.4 "Root has no usable password" bash -c 'passwd -S root | grep -qE "^root (L|LK) "'
check 5.4.3 "Idle shells close and new files are private" grep -q TMOUT /etc/profile.d/60-hardening.sh

echo; echo "6. Logs"
check 6.1.1.1.5 "Logs are kept across restarts" journal_is Storage persistent
check 6.1.1.1.4 "Logs are not duplicated" journal_is ForwardToSyslog no
check 6.1 "Logs are held in RAM by log2ram" bash -c 'findmnt -no SOURCE,FSTYPE /var/log | grep -qE "log2ram|tmpfs"'
check 6.1 "Logs are saved to the card daily" systemctl is-enabled log2ram-daily.timer
check SD "Swap does not use the card" bash -c '! swapon --show=NAME --noheadings | grep -qv zram'

echo; echo "7. Files and accounts"
for f in passwd:644 passwd-:644 group:644 group-:644 shadow:640 shadow-:640 gshadow:640 gshadow-:640 shells:644; do
  [ -e "/etc/${f%:*}" ] && check 7.1 "/etc/${f%:*} has safe permissions" mode_max "/etc/${f%:*}" "${f#*:}"
done
check 7.1.11 "No files can be changed by everyone" no_output find / -xdev -type f -perm -0002 -print -quit
check 7.1.11 "Shared folders are protected" no_output find / -xdev -type d -perm -0002 ! -perm -1000 -print -quit
check 7.1.12 "Every file has an owner" no_output find / -xdev \( -nouser -o -nogroup \) -print -quit
check 7.2.2 "No account has an empty password" no_output awk -F: '$2 == "" {print $1}' /etc/shadow
for field in passwd:3 group:3 passwd:1 group:1; do
  check 7.2 "No duplicates in /etc/${field%:*} field ${field#*:}" no_output bash -c "cut -d: -f${field#*:} /etc/${field%:*} | sort | uniq -d"
done
check PI "No first-boot secrets on the boot partition" bash -c '[ ! -e /boot/firmware/user-data ] && [ ! -e /boot/firmware/network-config ]'
check PI "First-boot setup is off" bash -c '[ -e /etc/cloud/cloud-init.disabled ] || [ ! -d /etc/cloud ]'

echo; echo "8. Update health"
recent 1.2.2.1 "Last download of the update list" /var/lib/apt/periodic/hardening-lists-stamp
recent 1.2.2.1 "Last successful automatic update" /var/lib/apt/periodic/upgrade-stamp
restart_state

echo; echo "Accepted exceptions (reasons are in docs/EXCEPTIONS.md)"
accept 1.1.1.10 "USB storage stays available"
accept 1.1.2 "No separate partitions for /home and /var"
accept 1.4.1 "No bootloader password"
accept 3.1.2 "Wi-Fi stays on"
accept 5.2.3 "Sudo writes to the journal, not its own file"
accept 5.3 "No password quality or history rules"
accept 5.3.3.1 "Failed logins are cleared by a correct password, not by an SSH login"
accept 5.3.3.4.1 "Debian's nullok option stays"
accept 5.4.1 "Passwords do not expire"
accept 6.2 "No auditd (Level 2)"
accept 6.3 "No AIDE"

echo; echo "Result: $pass passed, $fail failed, $excepted accepted exceptions"
[ "$fail" -eq 0 ]
