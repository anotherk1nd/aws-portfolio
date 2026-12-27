#!/usr/bin/env bash
# Checks the live site after a deploy. Exits with an error if anything is wrong.
#
# 1. Pages work.
# 2. The CloudFront allow list is active. A plain 403 isn't enough, because S3
#    also answers 403 for files that don't exist. S3 sends an XML error, the
#    allow list an empty answer, so this checks who refused the request.
# 3. The bucket contains only file types that the site publishes.
# 4. Security headers have the expected values.
#
# What it can't tell you: whether a page or script has a secret inside it,
# whether a page's content is right, or anything about the contact form.
#
# By hand:  bash scripts/deploy-check.sh   (part 3 needs a tf_login session)
set -euo pipefail

SITE="${SITE:-https://joshuafenech.de}"
here="$(cd "$(dirname "$0")" && pwd)"
if [ -z "${SITE_BUCKET:-}" ] && [ -f "$here/site.env" ]; then . "$here/site.env"; fi

PAGES="/ /about /contact /projects /blog /privacy/ /custom.css /assets/js/main.js /images/favicon.ico"
BLOCKED="/.env /%2egit/config /.git/config /.aws/credentials /terraform.tfstate /terraform.tfvars.example /main.tf
/README.md /credentials.json /backup.zip /archive.tar.gz /setup.sh /unknown.xyz /logs/ /docs/ /scripts/ /_old_html/index.html"

# Keep in step with ALLOWED_TYPES in cloudfront-allowlist.tf. The .scss files
# are leftovers from the template; CloudFront refuses them.
EXPECTED='\.(html|css|js|png|jpe?g|gif|webp|svg|ico|woff2?|ttf|eot|webmanifest|scss)$|^(robots\.txt|sitemap\.xml|feed\.xml|\.well-known/security\.txt)$'

failed=0
body="$(mktemp)"
trap 'rm -f "$body"' EXIT
fail() { failed=1; echo "FAIL  $1"; if [ -n "${GITHUB_ACTIONS:-}" ]; then echo "::error::$1"; fi; }
get() { curl -s -o "$body" -w '%{http_code}' --retry 3 -m 20 "$SITE$1" || true; }

echo "== Pages"
for path in $PAGES; do
  code="$(get "$path")"
  if [ "$code" = 200 ]; then echo "ok    $path"; else fail "$path should work, but returned $code"; fi
done

echo "== Allow list"
for path in $BLOCKED; do
  code="$(get "$path")"
  if [ "$code" != 403 ]; then
    fail "$path should be refused, but returned $code"
  elif grep -q '<Error>' "$body"; then
    fail "$path was refused by S3, not by CloudFront: the allow list isn't working"
  else
    echo "ok    $path"
  fi
done

echo "== Files in the bucket"
if [ -z "${SITE_BUCKET:-}" ]; then
  fail "Bucket not checked: SITE_BUCKET is not set"
elif ! keys="$(aws s3api list-objects-v2 --bucket "$SITE_BUCKET" --query 'Contents[].Key' --output text)"; then
  fail "Bucket not checked: could not list its files"
else
  keys="$(tr '\t' '\n' <<< "$keys")"
  odd="$(grep -vE "$EXPECTED" <<< "$keys" || true)"
  if [ "$(wc -l <<< "$keys")" -lt 10 ]; then fail "The bucket has fewer than 10 files, which can't be right"; fi
  if [ -z "$odd" ]; then
    echo "ok    $(wc -l <<< "$keys") files, all of expected types"
  else
    while IFS= read -r key; do fail "Unexpected file in the bucket: $key"; done <<< "$odd"
  fi
fi

echo "== Security headers"
headers="$(curl -sI --retry 3 -m 20 "$SITE/" | tr -d '\r' || true)"
header() {
  if grep -qiE "^$1:.*$2" <<< "$headers"; then echo "ok    $1"; else fail "Header $1 is missing or not as expected ($2)"; fi
}
header content-security-policy "default-src 'self'"
header content-security-policy "frame-ancestors 'none'"
header strict-transport-security 'max-age=[1-9][0-9]{7,}'
header x-content-type-options nosniff
header x-frame-options DENY
header referrer-policy strict-origin
header permissions-policy 'camera=\(\)'
header cross-origin-opener-policy same-origin
header cross-origin-resource-policy same-origin

echo
if [ "$failed" = 0 ]; then echo "All checks passed."; else echo "Some checks failed, see above."; fi
exit "$failed"
