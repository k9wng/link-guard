#!/bin/bash
# Install link-guard and link-guard-live. Run as root from the repository folder.
# Installs files only; does not touch Asterisk's configuration. Starts nothing until
# you have set PROTECTED in /etc/link-guard/link-guard.conf (see README).
set -eu
cd "$(dirname "$0")"
[[ $EUID -eq 0 ]] || { echo "run as root (sudo ./install.sh)"; exit 1; }
command -v asterisk >/dev/null || { echo "asterisk not found"; exit 1; }
command -v python3 >/dev/null || { echo "python3 not found"; exit 1; }

install -m 755 link-guard link-guard-live /usr/local/bin/
install -d -m 755 /etc/link-guard /var/lib/link-guard
[[ -e /etc/link-guard/link-guard.conf ]] || install -m 644 link-guard.conf.example /etc/link-guard/link-guard.conf
[[ -e /etc/link-guard/link-allowlist.txt ]] || install -m 644 link-allowlist.txt.example /etc/link-guard/link-allowlist.txt
install -m 644 systemd/link-guard.service systemd/link-guard.timer systemd/link-guard-live.service /etc/systemd/system/
install -m 644 logrotate/link-guard /etc/logrotate.d/link-guard
systemctl daemon-reload

cat <<MSG
Installed. Next:
  1. Edit /etc/link-guard/link-guard.conf: set PROTECTED (your nodes) and EXEMPT (your private nodes). Leave MODE=watch.
  2. Start one or both:
       systemctl enable --now link-guard.timer        # public-stats checker, every 2 minutes
       systemctl enable --now link-guard-live         # live checker (IAX2 node lists)
  3. Watch the logs for a week or two: /var/log/link-guard.log, /var/log/link-guard-live.log
  4. Add approved nodes to /etc/link-guard/link-allowlist.txt, then set MODE=enforce.
MSG
