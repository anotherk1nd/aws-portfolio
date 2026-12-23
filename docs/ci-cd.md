# CI/CD and security scanning

Two workflows run on GitHub Actions. Both are in `.github/workflows/`. **The scans do not gate the deployment**: they are separate workflows triggered by the same push, so a failing scan does not stop a deploy.

## Workflows

| Workflow | Trigger | Does |
|---|---|---|
| `deploy-with-security.yml` | push to `main` touching site files | Gitleaks, Jekyll build, S3 sync, CloudFront invalidation, post-deploy checks, OWASP ZAP baseline against the live site |
| `security-scan.yml` | push and PR to `main`, daily 09:00 UTC, manual | TFSec, Checkov, Trivy (config and dependencies), Gitleaks (full history), AWS configuration check |

Terraform is **not** applied by CI; it is run by hand (`terraform plan`, review, `terraform apply`).

## Scanners

| Tool | Checks | Fails the run? |
|---|---|---|
| TFSec | Terraform static analysis | No (soft fail) |
| Checkov | Infrastructure-as-code policies; SARIF to the Security tab | No (soft fail) |
| Trivy config | Misconfiguration; SARIF to the Security tab | No |
| Trivy dependencies | Vulnerabilities, HIGH/CRITICAL with a fix available | Yes |
| Gitleaks | Secrets in code and history | Yes in `security-scan.yml`; not in the deploy workflow |
| OWASP ZAP baseline | Passive scan of the live site; HTML report kept 30 days as an artifact | No; GitHub issue creation is switched off on purpose |

Checkov and Trivy results appear under **Security -> Code scanning** and are opened and closed automatically. Dependabot proposes weekly updates for GitHub Actions and Ruby gems.

## Reading results

- Code scanning alerts: repository **Security** tab.
- ZAP report: the run's artifacts (`zap-report`).
- Suppressing a finding: TFSec `#tfsec:ignore:<rule>`, Checkov `#checkov:skip=<ID>:<reason>`. Always write the reason; this repo keeps reasons next to each skip (for example "WAF not deployed for cost reasons, accepted risk for a personal site").

## Setup

1. Add repository secrets for the AWS credentials used by the workflows. Keep that IAM user narrowly scoped. (Long-lived keys are in use today; moving to GitHub OIDC with a role limited to this repo's `main` branch is planned.)
2. In repository settings enable Dependabot alerts, Dependabot security updates and code scanning.
3. Push to `main` and watch the **Actions** tab.

## Monitoring and logs

- S3 server access logging and CloudFront access logging write to a separate logs bucket. These logs contain visitor IP addresses and are kept for a limited period (see the privacy policy for the retention).
- API Gateway access logs deliberately omit the client IP.
- Lambda logs and X-Ray traces cover the contact form.

Quick log analysis:

```bash
aws s3 sync s3://<logs-bucket>/cloudfront-logs/ ./logs/ --exclude "*" --include "*.gz"
gunzip logs/*.gz
grep -c "	200	" logs/*   # rough count of successful requests
```

## Checking the live site

```bash
curl -sI https://joshuafenech.de        # security headers
nmap --script ssl-enum-ciphers -p 443 joshuafenech.de   # TLS (only against your own site)
```
Or use securityheaders.com and ssllabs.com.

## Troubleshooting

- **Scan failure:** open the failing step; for TFSec/Checkov decide whether to fix or suppress with a reason.
- **Deploy failure:** check credential errors first, then the Jekyll build step.
- **Pages not updating:** the CloudFront invalidation may still be running; also check the path filter.

## Open improvements

- Make deploys depend on scans (branch protection with required checks, or `needs:` in one workflow).
- GitHub OIDC instead of access keys; drop the unused `id-token: write` until then.
- Add the `terraform` ecosystem to `dependabot.yml`.
- Alerting on scan failures; later maybe GuardDuty, CloudTrail review, Config rules.
- No WAF is deployed (cost); the site relies on CloudFront, private S3 and strict headers.
