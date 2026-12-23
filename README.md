# AWS Security Portfolio

Source for [joshuafenech.de](https://joshuafenech.de), my security engineering portfolio and blog. The site is also a project in its own right: it runs as a small production service, with infrastructure as code, automated security scanning and a serverless contact form.

![Architecture: DNS, CloudFront and S3, the contact form through API Gateway, Lambda and SES, and the GitHub Actions security pipeline](images/aws-architecture-v2.svg)

## What it is

- A static [Jekyll](https://jekyllrb.com/) site: landing page, about, projects, blog, contact form and privacy page.
- Hosted on S3 behind CloudFront in AWS, with a private bucket that only the CloudFront distribution can read.
- A contact form on API Gateway, Lambda and SES that sends to one fixed address, so visitors can email me directly.
- Infrastructure defined in Terraform, content deployed by GitHub Actions.

## Stack

| Layer | Technology |
|---|---|
| Content | Markdown and HTML pages, Jekyll |
| Template | Massively by HTML5 UP, with local overrides in `custom.css` |
| Hosting | S3 and CloudFront, with the origin bucket in `eu-central-1` |
| TLS | ACM certificate, TLS 1.2 minimum |
| DNS | bunny.net |
| Contact form | API Gateway, Lambda (Python), SES |
| Infrastructure as code | Terraform |
| CI/CD | GitHub Actions |

## Security

**Delivery**
- The S3 bucket blocks all public access. Only the CloudFront distribution can read it, through Origin Access Control.
- CloudFront sends a Content Security Policy, HSTS and the other standard security headers.
- The site sets no cookies and has no analytics. The [privacy policy](https://joshuafenech.de/privacy/) says what is logged.

**Contact form**
- The function checks required fields, length limits and email format, and strips line breaks from the fields it puts into mail headers.
- It sends to a single fixed recipient, so it cannot be used to mail anyone else.
- The API's access log records the request but not the visitor's IP address.

**Pipeline**

| Tool | What it checks |
|---|---|
| TFSec, Checkov | Terraform misconfiguration |
| Trivy | Misconfiguration across the repo, and known vulnerabilities in dependencies |
| Gitleaks | Secrets committed to the repository |
| OWASP ZAP (baseline) | The deployed site, scanned from the outside; the HTML report is kept as a workflow artifact |

The static scans run on every push and pull request to `main` and once a day. Checkov and Trivy results are uploaded to GitHub's Security tab as code-scanning alerts. Dependabot opens weekly pull requests for GitHub Actions and Ruby gem updates.

Known trade-offs: the CSP still allows `unsafe-inline` because the template needs inline scripts and styles, and no WAF is deployed.

## Repository layout

```
_config.yml           Jekyll configuration
_layouts/             page templates (navigation, footer, meta tags)
_posts/               blog posts in Markdown
*.md                  site pages (index, about, projects, contact, privacy, blog)
assets/, images/      theme assets and images
custom.css            local style overrides
lambda/               contact-form function
*.tf                  Terraform (main-with-waf.tf is a legacy filename; no WAF is deployed)
.github/workflows/    deploy-with-security.yml, security-scan.yml
.github/dependabot.yml
```

## Run it locally

You need a supported Ruby version and Bundler.

```bash
bundle install
bundle exec jekyll serve      # http://localhost:4000
bundle exec jekyll build      # output in _site/
```

## Deploying

**Content.** A push to `main` that changes site files runs the deploy workflow: it builds the site with Jekyll, syncs it to S3, invalidates the CloudFront cache and runs a few post-deployment checks.

**Infrastructure.** Terraform is applied manually from a workstation. State is kept out of the repository, and so are `*.tfvars` files and any credentials.

```bash
terraform init
terraform plan
terraform apply
```

## Documentation

| Guide | Contents |
|---|---|
| [Architecture](ARCHITECTURE.md) | Design, goals, components, open items |
| [Local development](docs/local-development.md) | Running Jekyll, writing pages and posts |
| [Contact form](docs/contact-form.md) | Lambda, API Gateway, SES, setup and testing |
| [CI/CD and scanning](docs/ci-cd.md) | Workflows, scanners, logs, troubleshooting |
| [Deploy from scratch](docs/deploy-from-scratch.md) | Rebuilding the infrastructure in a new account |
| [Git safety](docs/GIT_SAFETY.md) | What never to commit, incident steps |

## Credits and licence

The design is [Massively](https://html5up.net/massively) by [HTML5 UP](https://html5up.net), used under the [Creative Commons Attribution 3.0](https://creativecommons.org/licenses/by/3.0/) licence. Everything else, including the written content and the infrastructure code, is mine.
