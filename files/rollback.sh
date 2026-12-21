#!/bin/sh
# Undo one risky change. Started by a timer that the playbook cancels once it
# has reconnected successfully. Usage: pi-hardening-rollback ssh|firewall|sudo
set -u
state=/var/lib/pi-hardening
ssh_conf=/etc/ssh/sshd_config.d/00-hardening.conf

case "${1:-}" in
  ssh)
    if [ -f "$state/00-hardening.conf" ]; then
      cp -p "$state/00-hardening.conf" "$ssh_conf"
    else
      rm -f "$ssh_conf"
    fi
    systemctl reload ssh
    ;;
  firewall)
    ufw --force disable
    ;;
  sudo)
    if [ -f "$state/sudo-pam.tar" ]; then
      rm -f /etc/sudoers.d/zz-hardening /usr/share/pam-configs/hardening-faillock \
        /usr/share/pam-configs/hardening-faillock-notify \
        /usr/share/pam-configs/hardening-faillock-success
      tar -xpf "$state/sudo-pam.tar" -C /
    fi
    ;;
  *)
    echo "usage: $0 ssh|firewall|sudo" >&2
    exit 2
    ;;
esac
logger -t pi-hardening "undid the $1 change because it was not confirmed"
