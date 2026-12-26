# Oracle Always Free Guard

A tiny shell guard for running an AI agent (or anything else) on an
**Oracle Cloud Always Free** VPS without ever drifting past free limits.

It logs disk, memory, and outbound-transfer usage, and stops your agent's
systemd service before thresholds are crossed. It never creates, resizes,
upgrades, or buys anything — it only watches and stops.

> Defaults assume Always Free allowances of 200 GB total storage and
> 10 TB/month outbound transfer, with wide safety margins (stop at 90%
> disk, 9 TB sent since boot). **Verify the current limits on your own
> account** and tune the thresholds — cloud free tiers change.

## Quick test (dry run, stops nothing)

```bash
git clone https://github.com/<GITHUB_USERNAME>/oracle-always-free-guard.git
cd oracle-always-free-guard
bash -n free-limit-guard.sh
DRY_RUN=1 LOG_FILE=/tmp/free-limit-guard.log STATE_DIR=/tmp/free-limit-guard \
  bash free-limit-guard.sh
cat /tmp/free-limit-guard.log
```

## Install on the VPS

```bash
sudo install -m 0755 free-limit-guard.sh /usr/local/bin/free-limit-guard
sudo mkdir -p /var/lib/free-limit-guard
sudo touch /var/log/free-limit-guard.log
```

### Option A: cron (every 15 minutes)

```cron
*/15 * * * * AGENT_SERVICE=ai-agent.service /usr/local/bin/free-limit-guard
```

### Option B: systemd timer

`/etc/systemd/system/free-limit-guard.service`:

```ini
[Unit]
Description=Stop the agent before free-tier limits are crossed

[Service]
Type=oneshot
Environment=AGENT_SERVICE=ai-agent.service
Environment=DISK_THRESHOLD_PCT=90
Environment=OUTBOUND_LIMIT_TB=9
ExecStart=/usr/local/bin/free-limit-guard
```

`/etc/systemd/system/free-limit-guard.timer`:

```ini
[Unit]
Description=Run free-limit-guard every 15 minutes

[Timer]
OnBootSec=5min
OnUnitActiveSec=15min
Unit=free-limit-guard.service

[Install]
WantedBy=timers.target
```

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now free-limit-guard.timer
```

## Configuration

| Env var | Default | Meaning |
|---|---|---|
| `LOG_FILE` | `/var/log/free-limit-guard.log` | Usage log path |
| `STATE_DIR` | `/var/lib/free-limit-guard` | State directory |
| `DISK_THRESHOLD_PCT` | `90` | Stop agent at this root-disk % |
| `OUTBOUND_LIMIT_TB` | `9` | Stop agent at this many TB sent since boot |
| `AGENT_SERVICE` | `ai-agent.service` | systemd unit to stop |
| `DRY_RUN` | `0` | `1` = log only, never stop anything |

## Honest limitations

- Outbound transfer is counted **since boot** from `/proc/net/dev`, so it
  resets on reboot. Against a monthly limit that errs on the safe side,
  but it is not a billing meter.
- This guard complements — never replaces — keeping the account on the
  free tier, fixing the instance shape inside free allowances, and
  checking the cloud console's own usage reports.
- Pair it with systemd resource caps (`CPUQuota=`, `MemoryMax=`) on the
  agent service itself.

## License

MIT — see [LICENSE](LICENSE).
