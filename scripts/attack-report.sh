#!/usr/bin/env bash
# Sorts requests to the website into types of attack, using the CloudFront logs.
#
# Usage: bash attack-report.sh [first day] [last day]     (default: all logs)
#        bash attack-report.sh 2026-12-20 2026-12-26
# Needs: a login that can read the logs bucket (tf_login, or CloudShell).
# Skips addresses listed in logs/my-ips.txt. The report contains no addresses.
# Patterns are based on Sigma's web server rules and Elastic's prebuilt rules.
set -euo pipefail
cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel 2>/dev/null || pwd)"
mkdir -p logs

. scripts/site.env; BUCKET="$LOG_BUCKET"
PREFIX="cloudfront-logs"
from="${1:-0000-00-00}"
to="${2:-9999-99-99}"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/logs"
aws s3 sync "s3://$BUCKET/$PREFIX/" "$tmp/logs" --only-show-errors
touch "$tmp/mine"
if [ -f logs/my-ips.txt ]; then cp logs/my-ips.txt "$tmp/mine"; fi

cat > "$tmp/report.pl" <<'PERL'
use strict; use warnings;
my ($mine_file, $from, $to) = splice @ARGV, 0, 3;
my %mine; open my $m, '<', $mine_file or die; while (<$m>) { s/\s+//g; $mine{$_} = 1 if length } close $m;

# where: p = path, q = path and query, a = tool name (user agent), r = also referrer
my @types = (
  ['Secret files',        'p', qr{/\.(?:env|git|aws|ssh|svn|hg|ds_store|htpasswd|npmrc|vscode|s3cfg|boto)|credentials|id_rsa|\.(?:tfstate|tfvars|pem|key)$}i],
  ['Backups and configs', 'p', qr{\.(?:sql|bak|old|swp|zip|tar|gz|7z|rar|map|log)$|/config\.(?:json|ya?ml|js)$|/appsettings|database\.yml|docker-compose}i],
  ['CMS and admin pages', 'p', qr{\.(?:php\d?|aspx?|jsp|cgi)(?:/|$)|/wp-|xmlrpc|phpmyadmin|/admin|/manager/html|/actuator|/solr/|/cgi-bin|/hnap1|/boaform|/owa/|/graphql|/swagger}i],
  ['SQL injection',       'r', qr{union\s+(?:all\s+)?select|information_schema|\@\@version|\bor\s+'?1'?\s*=\s*'?1|sleep\s*\(|benchmark\s*\(|waitfor\s+delay|group_concat\s*\(|xp_cmdshell}i],
  ['Cross-site scripting','r', qr{<\s*script|javascript:|on(?:error|load|mouseover)\s*=|<\s*(?:svg|img|iframe)\b|alert\s*\(|document\.cookie}i],
  ['File access',         'q', qr{\.\.[/\\]|/etc/(?:passwd|shadow)|win\.ini|/proc/self|php://|file://}i],
  ['Running commands',    'r', qr{\$\{jndi:|\$\{|\{\{.*\}\}|/bin/(?:ba)?sh|cmd\.exe|powershell|(?:;|\||`|&&|\$\()\s*(?:wget|curl|cat|id|whoami|nc|ping)\b|eval-stdin|pearcmd|allow_url_include|auto_prepend_file}i],
  ['Fetching other URLs', 'q', qr{169\.254\.169\.254|=\s*(?:https?|ftp|gopher|dict)://}i],
  ['Known attack tools',  'a', qr{sqlmap|nikto|nuclei|nmap|masscan|zgrab|gobuster|dirbuster|dirsearch|feroxbuster|wpscan|ffuf|wfuzz|acunetix|nessus|openvas|hydra|w3af|arachni|skipfish|burp|\bzap\b|auditsentinel}i],
  ['Unusual methods',     'm', qr{^(?!GET$|HEAD$|OPTIONS$)}],
);
# For these, a 200 means that the file itself was handed out.
my %file_type = map { $_ => 1 } ('Secret files', 'Backups and configs', 'CMS and admin pages');

sub decode { my $s = shift; for (1 .. 2) { $s =~ s/%([0-9a-f]{2})/chr hex $1/gie } $s }
sub show { my $s = substr shift, 0, 70; $s =~ s/[^\x20-\x7e]/?/g; $s }

my (%n, %who, %last, %served, %ex, %served_ex, %refused, %day1, %all, $total);
while (<STDIN>) {
  next if /^#/; chomp; my @f = split /\t/, $_, -1; next if @f < 12;
  my ($day, $ip, $method, $status) = @f[0, 4, 5, 8];
  next if $day lt $from or $day gt $to or $mine{$ip};
  $total++; $all{$ip} = 1;
  $day1{first} = $day if !$day1{first} or $day lt $day1{first};
  $day1{last}  = $day if !$day1{last}  or $day gt $day1{last};
  my $path  = decode($f[7]);
  my $query = $f[11] eq '-' ? '' : '?' . decode($f[11] =~ tr/+/ /r);
  my $agent = decode($f[10]); my $ref = $f[9] eq '-' ? '' : decode($f[9]);
  my %text = (p => $path, q => "$path$query", a => $agent, m => $method, r => "$path$query $agent $ref");
  for my $t (@types) {
    my ($name, $where, $re) = @$t; next unless $text{$where} =~ $re;
    $n{$name}++; $who{$name}{$ip} = 1;
    $last{$name} = $day if !$last{$name} or $day gt $last{$name};
    $ex{$name} //= $where eq 'a' ? $agent : $where eq 'm' ? "$method $path" : "$path$query";
    $ex{$name} = $agent if $where eq 'r' and "$path$query" !~ $re and $ex{$name} eq "$path$query";
    if ($file_type{$name} and $status =~ /^(?:200|206|304)$/) { $served{$name}++; $served_ex{$path}++ }
  }
  $refused{$ip}{$path} = 1 if $status =~ /^4/;
}
die "No requests found for those days.\n" unless $total;

printf "Website attack report, %s to %s\n%d requests from %d visitors\n\n", $day1{first}, $day1{last}, $total, scalar keys %all;
printf "%-22s %8s %9s %7s  %-10s  %s\n", 'Type', 'Requests', 'Visitors', 'Served', 'Last seen', 'Example';
for my $t (@types) {
  my $name = $t->[0];
  if (!$n{$name}) { printf "%-22s %8d\n", $name, 0; next }
  printf "%-22s %8d %9d %7s  %-10s  %s\n", $name, $n{$name}, scalar keys %{$who{$name}},
    $file_type{$name} ? ($served{$name} // 0) : '-', $last{$name}, show($ex{$name});
}
my @sweep = grep { keys %{$refused{$_}} >= 20 } keys %refused;
my %typed; $typed{$_} = 1 for map { keys %{$who{$_}} } keys %who;
printf "\nVisitors who tried 20 or more pages that don't exist: %d", scalar @sweep;
printf " (%d of them match none of the types above)\n", scalar grep { !$typed{$_} } @sweep;
if (%served_ex) {
  print "\nCHECK: these were served, so make sure they are meant to be public:\n";
  printf "  %5d  %s\n", $served_ex{$_}, show($_) for sort keys %served_ex;
} else { print "\nNo secret, backup or admin file was served.\n" }
PERL

run() { find "$tmp/logs" -name '*.gz' -exec zcat {} + | perl "$tmp/report.pl" "$tmp/mine" "$from" "$to"; }
if [ -d logs ] && git check-ignore -q logs/x 2>/dev/null; then
  out="logs/$(date -u +%Y-%m-%dT%H%MZ)_attack-report.txt"
  run | tee "$out"
  echo; echo "Saved to $out"
else
  run
fi
