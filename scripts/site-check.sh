#!/usr/bin/env bash
# Records how the live site answers, so you can compare before and after a change.
#
# Usage: bash scripts/site-check.sh before
#        bash scripts/site-check.sh after      (also shows what changed)
# Needs: a tf_login session, to list the files in the bucket.
set -euo pipefail
cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel 2>/dev/null || pwd)"
mkdir -p logs

SITE="https://joshuafenech.de"
. scripts/site.env; BUCKET="$SITE_BUCKET"
label="${1:?Usage: bash scripts/site-check.sh before|after}"
out="logs/$(date -u +%Y-%m-%dT%H%M%SZ)_site-check-$label.txt"

pages="/ /about /about/ /contact /projects /blog /privacy/"
private="/.env /.git/config /%2egit/config /logs/ /docs/ /scripts/site-check.sh /README.md /main.tf
/terraform.tfstate /terraform.tfvars.example /setup.sh /Dockerfile /x.tar.gz /x.zip /new.xyz /block-test.zip"

# Prints: status, who answered, group, path
check() {
  local code by body
  body="$(mktemp)"
  code="$(curl -s -o "$body" -w '%{http_code}' --retry 2 -m 20 "$SITE$2" || true)"
  by="-"
  if [ "$code" = 403 ]; then
    if grep -q '<Error>' "$body"; then by="by-S3"; else by="by-CloudFront"; fi
  fi
  rm -f "$body"
  printf '%s  %-13s  %-7s  %s\n' "$code" "$by" "$1" "$2"
}

{
  for p in $pages; do check page "$p"; done
  aws s3api list-objects-v2 --bucket "$BUCKET" --query 'Contents[].Key' --output text | tr '\t' '\n' | sort |
    { grep -v '^block-test' || true; } | while read -r key; do check file "/$key"; done
  for p in $private; do check private "$p"; done
} > "$out"

echo "Pages and files that work: $(grep -cE '^200 .* (page|file) ' "$out" || true)"
echo "Pages and files that don't:"; grep -E ' (page|file) ' "$out" | grep -v '^200' || echo "  none"
echo "Private addresses that were served:"; grep ' private ' "$out" | grep '^200' || echo "  none"
echo "Private addresses refused by CloudFront: $(grep -c 'by-CloudFront .* private ' "$out" || true), by S3: $(grep -c 'by-S3 .* private ' "$out" || true)"
echo "Saved to $out"

if [ "$label" = after ]; then
  before="$(ls -t logs/*_site-check-before.txt 2>/dev/null | head -n 1 || true)"
  if [ -n "$before" ]; then
    echo; echo "What changed (< before, > after):"
    diff "$before" "$out" || true
  fi
fi
