---
title: Web Application Firewall (WAF)
tags:
  - waf
  - lfd
  - security
---

# Web Application Firewall (WAF)

The WAF is a rule set for `lfd` that reads your web server access log and blocks IP addresses sending obvious attack traffic. It uses CSF's existing custom log feature (`CUSTOMx_LOG` and `/etc/csf/regex.custom.pm`), so it needs no changes to CSF itself.

It blocks IPs after the request is logged. It does not stop the first request, so it is not a replacement for ModSecurity or patching.

<br />

## What it detects

| Rule id          | Detects                                                                              | Hits to block |
| ---------------- | ------------------------------------------------------------------------------------ | ------------- |
| `wafscanner`     | Scanner / pentest tool user-agents (sqlmap, nikto, nuclei, ffuf, ARTEX, ...)          | 1             |
| `waftraversal`   | Path traversal (`../`, `%2e%2e/`)                                                    | 1             |
| `wafprobe`       | Probes for `/.env`, `/.git/`, `wp-config.php.bak`, `/etc/passwd`, `phpinfo.php`, ... | 1             |
| `wafsqli`        | SQL injection (`UNION SELECT`, `information_schema`, `sleep()`, `or 1=1`)            | 1             |
| `wafrce`         | Log4Shell, shell / PowerShell strings, phpunit `eval-stdin.php`, `boaform`, `HNAP1`  | 1             |
| `wafxss`         | Script injection in the URL                                                          | 3             |
| `wafai`          | AI crawler user-agents (GPTBot, PerplexityBot, CCBot, ClaudeBot, ...). Off by default | 1             |

!!! note

    ARTEX is matched by the text `ARTEX` in the User-Agent. ARTEX only sends an identifying User-Agent when its opt-in Scanner User-Agent feature is turned on, so this only catches runs that enabled it. Block ranges of known attackers with the `hacking_*` blocklists as well.

<br />

## Install

```bash
cd extras/waf
sudo ./install-waf.sh /var/log/nginx/access.log
```

The script copies `regex.custom.pm` to `/etc/csf/`, sets `CUSTOM1_LOG` in `csf.conf` and restarts CSF. It refuses to overwrite an existing custom rule file unless you pass `--force` (a backup is always made).

Manual install:

1. Copy `extras/waf/regex.custom.pm` to `/etc/csf/regex.custom.pm`
2. Set `CUSTOM1_LOG = "/var/log/nginx/access.log"` (or your Apache log) in `/etc/csf/csf.conf`
3. Run `csf -ra`

Your access log must use the standard `combined` format.

<br />

## Settings

Edit the variables at the top of `regex.custom.pm`:

| Variable            | Default   | Description                                                         |
| ------------------- | --------- | ------------------------------------------------------------------- |
| `$WAF_LOG`          | CUSTOM1_LOG | Which `CUSTOMx_LOG` the WAF scans                                 |
| `$WAF_BLOCK_AI`     | `0`       | Set to `1` to also block AI crawler user-agents                     |
| `$WAF_PORTS`        | `80,443`  | Ports blocked when `LF_SELECT` is enabled                           |
| `$WAF_TEMP_SECONDS` | `3600`    | Temporary block length when `LF_TRIGGER` is disabled                |

Add the IPs of monitoring tools and your own scanners to `/etc/csf/csf.allow` or `/etc/csf/csf.ignore` so they are never blocked.

<br />

## Tests

```bash
prove -v tests/WAF.t
```
