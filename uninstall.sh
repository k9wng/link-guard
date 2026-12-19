#!/bin/bash
# Remove link-guard. Keeps /etc/link-guard (your settings and allow list) and the logs
# unless you pass --purge.
set -eu
[[ $EUID -eq 0 ]] || { echo "run as root (sudo ./uninstall.sh)"; exit 1; }
systemctl disable --now link-guard.timer link-guard-live.service 2>/dev/null || true
rm -f /etc/systemd/system/link-guard.service /etc/systemd/system/link-guard.timer \
      /etc/systemd/system/link-guard-live.service /usr/local/bin/link-guard \
      /usr/local/bin/link-guard-live /etc/logrotate.d/link-guard
rm -rf /var/lib/link-guard /run/link-guard-live
systemctl daemon-reload
if [[ "${1:-}" == "--purge" ]]; then
  rm -rf /etc/link-guard /var/log/link-guard.log* /var/log/link-guard-live.log*
  echo "Removed, including settings and logs."
else
  echo "Removed. Settings kept in /etc/link-guard; logs kept in /var/log."
fi
