#!/usr/bin/env perl
# WAF rule tests for extras/waf/regex.custom.pm
use strict;
use warnings;
use Test::More;
use FindBin;

our %globlogs = ( CUSTOM1_LOG => { '/var/log/access.log' => 1 }, CUSTOM2_LOG => { '/var/log/other.log' => 1 } );
my $file = "$FindBin::Bin/../extras/waf/regex.custom.pm";
ok( do $file, 'rules file loads' ) or BAIL_OUT("cannot load $file: " . ($@ || $!));

sub l { my ($req, $ua) = @_; $ua //= 'Mozilla/5.0'; return qq{203.0.113.7 - - [20/Dec/2026:18:00:00 +0100] "$req" 200 512 "-" "$ua"}; }
my $log = '/var/log/access.log';

my @bad = (
    [ l('GET / HTTP/1.1', 'sqlmap/1.7')                         , 'wafscanner'   ],
    [ l('GET / HTTP/1.1', 'Mozilla/5.0 (compatible; ARTEX/1.0)'), 'wafscanner'   ],
    [ l('GET /a/../../etc/shadow HTTP/1.1')                     , 'waftraversal' ],
    [ l('GET /%2e%2e/%2e%2e/x HTTP/1.1')                        , 'waftraversal' ],
    [ l('GET /.env HTTP/1.1')                                   , 'wafprobe'     ],
    [ l('GET /.git/config HTTP/1.1')                            , 'wafprobe'     ],
    [ l('GET /wp-config.php.bak HTTP/1.1')                      , 'wafprobe'     ],
    [ l('GET /p?id=1+UNION+SELECT+1,2 HTTP/1.1')                , 'wafsqli'      ],
    [ l('GET /p?id=1%20or%201=1 HTTP/1.1')                      , 'wafsqli'      ],
    [ l('GET /?x=${jndi:ldap://x/a} HTTP/1.1')                  , 'wafrce'       ],
    [ l('GET /vendor/phpunit/phpunit/src/Util/PHP/eval-stdin.php HTTP/1.1'), 'wafrce' ],
    [ l('GET /?q=%3Cscript%3Ealert(1) HTTP/1.1')                , 'wafxss'       ],
);
for my $t (@bad) {
    my @r = main::custom_line($t->[0], $log);
    is( $r[2], $t->[1], "blocks $t->[1]" );
    is( $r[1], '203.0.113.7', '  ... with the right IP' );
}

my @good = (
    l('GET /index.html HTTP/1.1'),
    l('GET /blog/how-to-use-git HTTP/1.1'),
    l('GET /static/app.js?v=3 HTTP/1.1'),
    l('POST /login HTTP/1.1', 'Mozilla/5.0 (X11; Linux x86_64) Firefox/120.0'),
    l('GET /search?q=union+of+states HTTP/1.1'),
    l('GET /GPTBot-guide HTTP/1.1', 'Mozilla/5.0'),
    'garbage line that is not a log entry',
);
for my $g (@good) { is( scalar(main::custom_line($g, $log)), 0, 'allows: ' . substr($g, 0, 60) ); }

# other log file must be ignored
is( scalar(main::custom_line(l('GET /.env HTTP/1.1'), '/var/log/other.log')), 0, 'ignores other logs' );

# a forged IP inside the URL must not become the blocked IP
my @r = main::custom_line(qq{198.51.100.9 - - [20/Dec/2026:18:00:00 +0100] "GET /.env?x=1.2.3.4 HTTP/1.1" 404 0 "-" "x"}, $log);
is( $r[1], '198.51.100.9', 'IP comes from first field only' );

# AI blocking is opt-in
my $ai = l('GET / HTTP/1.1', 'Mozilla/5.0 (compatible; GPTBot/1.3)');
is( scalar(main::custom_line($ai, $log)), 0, 'AI bots allowed by default' );
{ no warnings 'once'; $main::WAF_BLOCK_AI = 1; }
@r = main::custom_line($ai, $log);
is( $r[2], 'wafai', 'AI bots blocked when enabled' );

done_testing();
