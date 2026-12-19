# link-guard

Keeps your AllStarLink nodes from being flooded by other networks. A node may
connect to yours as usual, but if it brings **other** nodes in with it (it is
itself linked to more nodes), it is disconnected unless you have approved it.
Approved nodes can be given a limit on how many nodes they may bring.

Written for the KR9RK repeater system after a net in which one connected node
bridged in a ~167-node hub, Asterisk's CPU spiked, and links dropped in bursts.

Two tools do the same job in different ways. You can run either or both; they
share one settings file and one allow list.

| | `link-guard` | `link-guard-live` |
|---|---|---|
| Source of truth | AllStarLink's public stats (`stats.allstarlink.org`) | The node list each link sends to your Asterisk |
| How often | Every 2 minutes (systemd timer) | Continuously (systemd service), within seconds |
| Needs internet | Yes | No |
| Sees nodes that hide their stats | No | Yes |
| Cost | Up to 22 stats lookups per run (API limit is 30/min) | About 0.1% CPU, 13 MB RAM |

**Start in watch mode.** Both tools only log who they *would* disconnect until you
set `MODE=enforce`. Run in watch mode for a week or two, read the logs, approve the
nodes you want, announce it to your users, then enforce.

## Requirements

- AllStarLink 3 (ASL3) / app_rpt with `asterisk -rx "rpt lstats <node>"` and
  `rpt fun`. Tested on ASL3 (app_rpt 3.10.x, Debian). **Not tested on HamVoIP.**
- Python 3 (standard library only), systemd, root.
- `link-guard-live` uses a raw packet socket (Linux `AF_PACKET`) with a kernel BPF
  filter, so it must run as root. It only *reads* incoming IAX2 packets.

## Install

```
git clone https://github.com/k9wng/link-guard.git
cd link-guard
sudo ./install.sh
```

Then:

1. Edit `/etc/link-guard/link-guard.conf`:
   - `PROTECTED="000000 000001"`: your node numbers (required; nothing runs without it)
   - `EXEMPT="0000 0001"`: your private nodes and anything permanently linked to your
     nodes, so they're never checked or counted
   - leave `MODE=watch`
2. Start one or both:
   ```
   sudo systemctl enable --now link-guard.timer
   sudo systemctl enable --now link-guard-live
   ```
3. Read the logs (below). Approve nodes in `/etc/link-guard/link-allowlist.txt`.
4. When ready, set `MODE=enforce` in the config. Takes effect on the next run /
   within seconds; no restart.

Uninstall: `sudo ./uninstall.sh` (keeps your settings and logs) or
`sudo ./uninstall.sh --purge`.

## Set it up with an AI assistant

If you use an AI assistant that can run commands on your node (for example Claude
Code over SSH), paste this prompt to have it do the setup with you:

```
I want to install link-guard (https://github.com/k9wng/link-guard) on this AllStarLink
node. Read the README in that repository first, then:

1. Check the requirements: this is ASL3 or app_rpt where `asterisk -rx "rpt lstats <node>"`
   works, Python 3 and systemd are present, and I have root. Tell me if anything is
   missing before going further.
2. Find my nodes: list the nodes in /etc/asterisk/rpt.conf and the current links of each
   with `rpt lstats`. Show me what you found and ask me which nodes to protect (PROTECTED)
   and which are my own private nodes or hubs that should be exempt (EXEMPT). Don't guess.
3. Clone the repository and run `sudo ./install.sh`. Set PROTECTED and EXEMPT in
   /etc/link-guard/link-guard.conf. Keep MODE=watch. Check my IAX port (bindport in
   /etc/asterisk/iax.conf) and set IAX_PORT if it isn't 4569. Check that *1 is the
   "disconnect link" function in my rpt.conf [functions]; if not, set DISCONNECT.
4. Ask me whether to run link-guard (public stats, every 2 minutes), link-guard-live
   (reads the IAX2 node lists, within seconds) or both, then enable them.
5. Confirm they're running (systemctl status, journalctl) and show me
   `sudo link-guard-live --show` if it's enabled.
6. Don't change anything in Asterisk's own configuration, don't restart Asterisk, and
   never set MODE=enforce yourself. When I ask later, read
   /var/log/link-guard.log and /var/log/link-guard-live.log, summarize which nodes would
   have been disconnected and how often, and help me build
   /etc/link-guard/link-allowlist.txt. Only switch to enforce when I explicitly tell you to.
```

## Files

| Path | What |
|---|---|
| `/etc/link-guard/link-guard.conf` | `MODE`, `PROTECTED`, `EXEMPT`, `DISCONNECT`, `IAX_PORT` |
| `/etc/link-guard/link-allowlist.txt` | Approved nodes, optional per-node limit |
| `/usr/local/bin/link-guard`, `/usr/local/bin/link-guard-live` | The tools |
| `/var/log/link-guard.log`, `/var/log/link-guard-live.log` | What they flagged (also in the journal, tags `link-guard` / `link-guard-live`); rotated weekly |
| `/var/lib/link-guard/state.json` | link-guard's stats cache |
| `/run/link-guard-live/links.json` | link-guard-live's current view, rewritten every 10 s |

## The allow list

```
000000          # a friend's hub, may bring any number of nodes
000001 3        # may bring at most 3 nodes
```

The count is the **whole chain** behind that node, including phone/web (callsign)
connections. Over the limit is treated like not approved: logged in watch mode,
the whole link disconnected in enforce mode (AllStar can't drop only the extras).
Log lines for approved nodes over their limit end with `(approved limit N)`.

## Logs

```
2026-12-06 17:02:11 WOULD BLOCK 000002 on 000000: brings 11 other link(s): 000003 000004 ...
2026-12-08 18:21:51 WOULD BLOCK 000001 on 000000: brings 2 other link(s) (approved limit 1): 000005 000006
```

`WOULD BLOCK` in watch mode, `BLOCKED` in enforce mode. Each node is logged once
per connection, and again only after it drops back under its limit and goes over
again.

**Who is bringing what right now:** `sudo link-guard-live --show`, sorted by the
most nodes brought in.

## How link-guard-live works

Every AllStar link sends you its full node list (everything behind it) as an IAX2
TEXT frame (`L T123,R456,...`) every few seconds and right after any change.
app_rpt keeps these per link but has no CLI or AMI command that shows them per
link (`rpt nodes` / `rpt xnode` merge them). link-guard-live reads them passively
from the network: a kernel BPF filter passes only incoming IAX2 TEXT frames on your
IAX port, and each frame is matched to its link by source IP from `rpt lstats`
(refreshed every 15 s). Asterisk itself is never touched except to read
`rpt lstats` and, in enforce mode, to disconnect.

## Limits and blind spots

- **Links that share one IP** (for example several nodes on one server) can't be
  told apart by link-guard-live; it then logs nothing for them. Exempt your own
  local nodes.
- **Hidden stats:** some nodes post no links to AllStarLink's public stats.
  `link-guard` can't see what they bring; `link-guard-live` can.
- **link-guard is slower:** public stats can be about a minute old, and a run checks
  at most 22 nodes, so a large net may take a few runs.
- **Disconnect, not ban:** a disconnected node can reconnect; it will be
  disconnected again as long as it still brings unapproved links. To block a node
  outright, use your node's own access controls.
- **Disconnect command:** enforce mode sends `rpt fun <your node> <DISCONNECT><node>`.
  The default `*1` is ASL's standard "disconnect link" function; change
  `DISCONNECT` if your `[functions]` differ.

## License

MIT. See `LICENSE`.
