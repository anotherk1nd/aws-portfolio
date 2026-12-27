#!/usr/bin/env bash
# Shows the busiest visitors to the website on one day and whether their
# address also used your AWS account around that time.
#
# Usage: bash who-scanned.sh 2026-12-09 [number of visitors, default 5]
# Needs: a tf_login session. Works for the last 90 days.
# Looks up address owners at ipinfo.io. Downloads are deleted at the end.
set -euo pipefail
cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel 2>/dev/null || pwd)"
mkdir -p logs

. scripts/site.env; BUCKET="$LOG_BUCKET"
PREFIX="cloudfront-logs"
AWS_USERS="terraform-deploy josh-admin"

day="${1:?Usage: bash who-scanned.sh YYYY-MM-DD [number of visitors]}"
count="${2:-5}"
date -d "$day" +%F >/dev/null
next="$(date -d "$day + 1 day" +%F)"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

echo "Downloading logs for $day..."
aws s3 sync "s3://$BUCKET/$PREFIX/" "$tmp/logs" --only-show-errors \
  --exclude "*" --include "*.$day-*" --include "*.$next-0*"
mkdir -p "$tmp/logs"
find "$tmp/logs" -name '*.gz' -exec zcat {} + |
  awk -F'\t' -v d="$day" '$1 == d' > "$tmp/day.tsv"

if [ ! -s "$tmp/day.tsv" ]; then
  echo "No requests found for $day."
  exit 0
fi

echo "Reading which addresses used your AWS account..."
: > "$tmp/events"
for user in $AWS_USERS; do
  for region in eu-central-1 us-east-1; do
    aws cloudtrail lookup-events --region "$region" --max-items 1000 \
      --start-time "$(date -d "$day - 4 days" +%F)" \
      --end-time "$(date -d "$day + 4 days" +%F)" \
      --lookup-attributes "AttributeKey=Username,AttributeValue=$user" \
      --query 'Events[].CloudTrailEvent' --output text >> "$tmp/events"
  done
done
{ grep -oE '"sourceIPAddress": ?"[0-9a-fA-F.:]+"' "$tmp/events" || true; } |
  cut -d'"' -f4 | sort -u > "$tmp/aws-ips"

echo
echo "Requests on $day: $(wc -l < "$tmp/day.tsv")"
echo "Addresses that used your AWS account within 4 days: $(wc -l < "$tmp/aws-ips")"

cut -f5 "$tmp/day.tsv" | sort | uniq -c | sort -rn > "$tmp/visitors"
head -n "$count" "$tmp/visitors" | while read -r n ip; do
  match="no"
  if grep -qxF -- "$ip" "$tmp/aws-ips"; then match="YES"; fi
  owner="$(curl -s -m 10 "https://ipinfo.io/$ip/org" || true)"

  echo
  echo "$ip: $n requests"
  echo "  Owner:            ${owner:-unknown}"
  echo "  Used your AWS:    $match"
  awk -F'\t' -v i="$ip" '
    $5 == i {
      if (first == "" || $2 < first) first = $2
      if ($2 > last) last = $2
      if ($8 ~ /\.env|\.git|credentials/) probes++
      if ($9 == 200) ok++
      agent = $11
    }
    END {
      printf "  Active (UTC):     %s to %s\n", first, last
      printf "  Secret probes:    %d\n", probes
      printf "  Pages served:     %d\n", ok
      printf "  Tool:             %s\n", substr(agent, 1, 90)
    }' "$tmp/day.tsv"
done
