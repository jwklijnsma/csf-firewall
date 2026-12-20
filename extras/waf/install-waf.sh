#!/bin/bash
# #
#   @summary    installs the CSF WAF rules (extras/waf/regex.custom.pm) and points CUSTOM1_LOG at your web access log
#   @usage      ./install-waf.sh /var/log/nginx/access.log [--force]
# #

set -euo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG="${1:-}"
FORCE="${2:-}"
DEST="/etc/csf/regex.custom.pm"
CONF="/etc/csf/csf.conf"

if [[ $EUID -ne 0 ]]; then echo "run as root"; exit 1; fi
if [[ -z "$LOG" || ! -f "$LOG" ]]; then echo "usage: $0 /path/to/access.log [--force]"; exit 1; fi
if [[ ! -f "$CONF" ]]; then echo "csf is not installed ($CONF not found)"; exit 1; fi

# never silently replace the user's own custom rules
if [[ -s "$DEST" ]] && ! cmp -s "$SRC_DIR/regex.custom.pm" "$DEST"; then
    if grep -qE '^\s*(if|return) ' <(sed -n '/Do not edit before/,/Do not edit beyond/p' "$DEST") && [[ "$FORCE" != "--force" ]]; then
        echo "$DEST already contains custom rules. Merge by hand or re-run with --force (a backup is made)."
        exit 1
    fi
    cp -a "$DEST" "$DEST.bak.$(date +%Y%m%d%H%M%S)"
fi

install -m 0644 "$SRC_DIR/regex.custom.pm" "$DEST"
perl -c "$DEST"

cp -a "$CONF" "$CONF.bak.$(date +%Y%m%d%H%M%S)"
sed -i -E "s|^CUSTOM1_LOG = .*|CUSTOM1_LOG = \"${LOG}\"|" "$CONF"

csf -ra
echo "WAF installed. Scanning $LOG. Blocks are reported by lfd as wafscanner, waftraversal, wafprobe, wafsqli, wafrce, wafxss, wafai."
