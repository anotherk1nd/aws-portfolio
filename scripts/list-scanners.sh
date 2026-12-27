#!/usr/bin/env bash
# Lists addresses that probed the website for secrets or weak spots, using all
# CloudFront logs still in S3 (90 days). Each run saves a new report named
# with the UTC date and time, like logs/scanners_2026-12-24T1831Z.tsv.
#
# Usage: run from the repo root:  bash scripts/list-scanners.sh
# Needs: a tf_login session.
# Leaves out addresses that used your AWS account, plus any that you put in
# logs/my-ips.txt (one per line). Looks up address owners at ipinfo.io.
set -euo pipefail
cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel 2>/dev/null || pwd)"
mkdir -p logs

. scripts/site.env; BUCKET="$LOG_BUCKET"
PREFIX="cloudfront-logs"
AWS_USERS="terraform-deploy josh-admin"
MIN_PROBES=3
OUT="logs/scanners_$(date -u +%Y-%m-%dT%H%MZ).tsv"
KEEP_DAYS=90
MINE="logs/my-ips.txt"

# Things this static site never has, so nobody asks for them by accident.
PROBES='/\.(env|git|aws|ssh|svn|ds_store|htpasswd|vscode)|credentials|id_rsa|\.php|wp-(admin|login|content|includes|config)|xmlrpc|phpmyadmin|/cgi-bin|/actuator|\.(sql|bak|tfstate|tfvars)$'

mkdir -p logs
if ! git check-ignore -q "$OUT"; then
  echo "Stopped: $OUT is not ignored by Git. Add logs/ to .gitignore first." >&2
  exit 1
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# The newest earlier report, used to avoid looking up known owners again.
previous="$(ls -t logs/scanners*.tsv 2>/dev/null | head -n 1 || true)"

echo "Downloading logs..."
mkdir -p "$tmp/logs"
aws s3 sync "s3://$BUCKET/$PREFIX/" "$tmp/logs" --only-show-errors
find "$tmp/logs" -name '*.gz' -exec zcat {} + | { grep -v '^#' || true; } > "$tmp/all.tsv"
echo "Requests checked: $(wc -l < "$tmp/all.tsv")"

echo "Finding your own addresses..."
: > "$tmp/events"
for user in $AWS_USERS; do
  for region in eu-central-1 us-east-1; do
    aws cloudtrail lookup-events --region "$region" --max-items 5000 \
      --lookup-attributes "AttributeKey=Username,AttributeValue=$user" \
      --query 'Events[].CloudTrailEvent' --output text >> "$tmp/events"
  done
done
{ grep -oE '"sourceIPAddress": ?"[0-9a-fA-F.:]+"' "$tmp/events" || true; } | cut -d'"' -f4 > "$tmp/mine"
if [ -f "$MINE" ]; then cat "$MINE" >> "$tmp/mine"; fi

# Columns: probes, address, first day, last day, probes served (200), example
awk -F'\t' -v re="$PROBES" -v min="$MIN_PROBES" -v OFS='\t' '
  FILENAME == ARGV[1] { mine[$1] = 1; next }
  ($5 in mine) || tolower($8) !~ re { next }
  {
    n[$5]++
    if (!($5 in first) || $1 < first[$5]) first[$5] = $1
    if ($1 > last[$5]) last[$5] = $1
    if ($9 == 200) served[$5]++
    example[$5] = $8
  }
  END { for (i in n) if (n[i] >= min) print n[i], i, first[i], last[i], served[i] + 0, example[i] }
' "$tmp/mine" "$tmp/all.tsv" | sort -rn > "$tmp/found"

echo "Looking up $(wc -l < "$tmp/found") owners..."
{
  printf 'probes\taddress\tfirst_seen\tlast_seen\tserved\texample\towner\n'
  while IFS= read -r line; do
    ip="$(cut -f2 <<< "$line")"
    owner=""
    if [ -n "$previous" ]; then owner="$(awk -F'\t' -v i="$ip" '$2 == i {print $7}' "$previous")"; fi
    if [ -z "$owner" ]; then owner="$(curl -sf -m 10 "https://ipinfo.io/$ip/org" || true)"; fi
    printf '%s\t%s\n' "$line" "$owner"
  done < "$tmp/found"
} > "$tmp/out"
mv "$tmp/out" "$OUT"

echo
echo "Saved $(($(wc -l < "$OUT") - 1)) addresses to $OUT. The busiest:"
head -n 16 "$OUT" | cut -f1-5,7
echo
echo "Networks they came from:"
tail -n +2 "$OUT" | cut -f7 | sort | uniq -c | sort -rn | awk 'NR <= 10'
awk -F'\t' 'NR > 1 && $5 > 0 {c++} END {if (c) print "\nCHECK: " c " of them were served something. See the \"served\" column."}' "$OUT"

old="$(find logs -name 'scanners*.tsv' -mtime +"$KEEP_DAYS")"
if [ -n "$old" ]; then printf '\nReports older than %s days, which you may want to delete:\n%s\n' "$KEEP_DAYS" "$old"; fi
