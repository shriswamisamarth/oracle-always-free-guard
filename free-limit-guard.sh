#!/usr/bin/env bash
# free-limit-guard: keep an agent on a free-tier VPS inside free limits.
#
# Logs disk / memory / outbound-transfer usage and stops the agent's
# systemd service before thresholds are crossed. It never creates,
# resizes, upgrades, or buys anything in any cloud console.
#
# Defaults are tuned for Oracle Cloud Always Free (200 GB total storage,
# 10 TB/month outbound) with wide safety margins. Verify current limits
# for your account and adjust via environment variables:
#
#   LOG_FILE             usage log path        (default /var/log/free-limit-guard.log)
#   STATE_DIR            state directory       (default /var/lib/free-limit-guard)
#   DISK_THRESHOLD_PCT   stop at disk % used   (default 90)
#   OUTBOUND_LIMIT_TB    stop at TB sent       (default 9, since boot)
#   AGENT_SERVICE        systemd unit to stop  (default ai-agent.service)
#   DRY_RUN              1 = log only, never stop anything (default 0)
set -u

LOG_FILE="${LOG_FILE:-/var/log/free-limit-guard.log}"
STATE_DIR="${STATE_DIR:-/var/lib/free-limit-guard}"
DISK_THRESHOLD_PCT="${DISK_THRESHOLD_PCT:-90}"
OUTBOUND_LIMIT_TB="${OUTBOUND_LIMIT_TB:-9}"
AGENT_SERVICE="${AGENT_SERVICE:-ai-agent.service}"
DRY_RUN="${DRY_RUN:-0}"

mkdir -p "$STATE_DIR" 2>/dev/null || true
ts="$(date -Is)"

log() {
  echo "$ts $*" >> "$LOG_FILE" 2>/dev/null || echo "$ts $*"
}

# Disk usage of the root filesystem, as an integer percent.
disk_pct="$(df --output=pcent / 2>/dev/null | tail -1 | tr -dc '0-9')"
disk_pct="${disk_pct:-0}"

# Outbound bytes since boot (resets on reboot, so the threshold errs on
# the safe side for a monthly limit).
tx_bytes="$(awk 'NR>2 {gsub(":","",$1); s+=$10} END {printf "%.0f", s}' /proc/net/dev 2>/dev/null)"
tx_bytes="${tx_bytes:-0}"
tx_tb="$(awk -v b="$tx_bytes" 'BEGIN {printf "%.3f", b/1000000000000}')"

mem_used_pct="$(awk '/MemTotal/{t=$2} /MemAvailable/{a=$2} END {if (t>0) printf "%d", (t-a)*100/t; else print 0}' /proc/meminfo 2>/dev/null)"
mem_used_pct="${mem_used_pct:-0}"

log "disk=${disk_pct}% tx_since_boot=${tx_tb}TB mem_used=${mem_used_pct}%"

stop_agent() {
  if [ "$DRY_RUN" = "1" ]; then
    log "DRY_RUN would stop ${AGENT_SERVICE}: $1"
    return 0
  fi
  log "STOP ${AGENT_SERVICE}: $1"
  systemctl stop "$AGENT_SERVICE" 2>/dev/null || true
}

# Hard stops well before free limits.
if [ "$disk_pct" -ge "$DISK_THRESHOLD_PCT" ] 2>/dev/null; then
  stop_agent "disk ${disk_pct}% >= ${DISK_THRESHOLD_PCT}%"
fi
if awk -v t="$tx_tb" -v limit="$OUTBOUND_LIMIT_TB" 'BEGIN {exit !(t >= limit)}'; then
  stop_agent "outbound ${tx_tb}TB approaching ${OUTBOUND_LIMIT_TB}TB limit"
fi

exit 0
