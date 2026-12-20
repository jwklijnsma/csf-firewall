#!/usr/bin/perl
# #
#   @app                ConfigServer Security & Firewall (CSF)
#                       Login Failure Daemon (LFD)
#   @summary            WAF rule set for lfd. Drop-in replacement for /etc/csf/regex.custom.pm.
#                       Scans a web server access log (Apache / Nginx "combined" format) and blocks
#                       IPs that send obvious attack traffic: vulnerability scanners, path traversal,
#                       SQL injection, remote code execution probes and sensitive file probing.
#   @license            GPLv3
#
#   @setup              1. copy this file to /etc/csf/regex.custom.pm
#                       2. in /etc/csf/csf.conf set CUSTOM1_LOG to your access log, e.g.
#                              CUSTOM1_LOG = "/var/log/nginx/access.log"
#                          CUSTOM1_LOG = "/var/log/apache2/access.log"
#                       3. csf -ra
#
#   @security           Log lines contain attacker-controlled text (URL, User-Agent). Every rule below
#                       takes the IP only from the first field of the line, which the web server writes,
#                       and the attacker-controlled part is matched only inside the quoted fields.
# #

# #
#   settings
#       $WAF_LOG            which CUSTOMx_LOG this WAF scans
#       $WAF_BLOCK_AI       1 = also block known AI crawler user-agents (GPTBot, PerplexityBot, ...)
#       $WAF_PORTS          ports the offending IP is blocked from (only used if LF_SELECT is enabled)
#       $WAF_TEMP_SECONDS   temporary block length (only used if LF_TRIGGER is disabled)
# #

our $WAF_LOG          = "CUSTOM1_LOG";
our $WAF_BLOCK_AI     = 0;
our $WAF_PORTS        = "80,443";
our $WAF_TEMP_SECONDS = "3600";

sub custom_line
{
	my $line = shift;
	my $lgfile = shift;

	# only scan the log configured for the WAF
	return 0 unless ($globlogs{$WAF_LOG}{$lgfile});

	# combined log format:  IP ident user [date] "METHOD URI PROTO" status bytes "referer" "user-agent"
	return 0 unless ($line =~ /^((?:\d{1,3}\.){3}\d{1,3}|[0-9A-Fa-f:]*:[0-9A-Fa-f:]+) \S+ \S+ \[[^\]]+\] "([A-Z]+) ([^" ]*)[^"]*" \d{3} \S+ "[^"]*" "([^"]*)"/);
	my ($ip, $method, $uri, $ua) = ($1, $2, $3, $4);

	# decode %xx once so encoded payloads are matched too
	my $dec = $uri;
	$dec =~ s/\+/ /g;
	$dec =~ s/%([0-9A-Fa-f]{2})/chr(hex($1))/ge;

	# vulnerability scanners and pentest tools identified by user-agent
	if ($ua =~ /(sqlmap|nikto|nessus|openvas|acunetix|netsparker|w3af|wpscan|nuclei|masscan|zgrab|dirbuster|gobuster|feroxbuster|ffuf|havij|jaeles|arachni|ARTEX)/i) {
		return ("WAF scanner from", $ip, "wafscanner", "1", $WAF_PORTS, $WAF_TEMP_SECONDS, "0");
	}

	# path traversal
	if ($uri =~ /(\.\.\/|\.\.%2f|%2e%2e[\/%]|\.\.\\|%2e%2e%5c)/i) {
		return ("WAF path traversal from", $ip, "waftraversal", "1", $WAF_PORTS, $WAF_TEMP_SECONDS, "0");
	}

	# sensitive file and secret probing
	if ($dec =~ m{(/\.env(?:\.|/|$|\?)|/\.git/|/\.svn/|/\.aws/|/\.ssh/|/\.DS_Store|/wp-config\.php(?:\.|~|_|-)\w*|/etc/passwd|/proc/self/environ|/phpinfo\.php|/server-status|/\.htpasswd)}i) {
		return ("WAF sensitive file probe from", $ip, "wafprobe", "1", $WAF_PORTS, $WAF_TEMP_SECONDS, "0");
	}

	# SQL injection
	if ($dec =~ /(union\s+(all\s+)?select|information_schema|sleep\s*\(\s*\d+\s*\)|benchmark\s*\(|load_file\s*\(|into\s+outfile|or\s+1\s*=\s*1|'\s*or\s*'1'\s*=\s*'1)/i) {
		return ("WAF SQL injection from", $ip, "wafsqli", "1", $WAF_PORTS, $WAF_TEMP_SECONDS, "0");
	}

	# remote code execution and known exploit paths
	if ($dec =~ m{(\$\{jndi:|/bin/(?:ba)?sh\b|cmd\.exe|powershell|eval\s*\(\s*base64_decode|php://input|allow_url_include|/vendor/phpunit/.*eval-stdin\.php|/boaform/|/HNAP1|/actuator/(?:env|heapdump)|/cgi-bin/.*\.cgi.*(?:;|\|)\s*(?:wget|curl|sh))}i) {
		return ("WAF exploit attempt from", $ip, "wafrce", "1", $WAF_PORTS, $WAF_TEMP_SECONDS, "0");
	}
	if ($ua =~ /\$\{jndi:/i) {
		return ("WAF exploit attempt from", $ip, "wafrce", "1", $WAF_PORTS, $WAF_TEMP_SECONDS, "0");
	}

	# cross-site scripting: lower confidence, so it takes 3 hits
	if ($dec =~ /(<\s*script|javascript:|onerror\s*=|onload\s*=)/i) {
		return ("WAF XSS attempt from", $ip, "wafxss", "3", $WAF_PORTS, $WAF_TEMP_SECONDS, "0");
	}

	# optional: AI crawler user-agents (off by default)
	if ($WAF_BLOCK_AI and $ua =~ /(GPTBot|ChatGPT-User|OAI-SearchBot|PerplexityBot|Perplexity-User|CCBot|ClaudeBot|Claude-User|anthropic-ai|Bytespider|Amazonbot|meta-externalagent|cohere-ai|Diffbot|ImagesiftBot|Omgilibot)/i) {
		return ("WAF AI crawler from", $ip, "wafai", "1", $WAF_PORTS, $WAF_TEMP_SECONDS, "0");
	}

	return 0;
}

1;
