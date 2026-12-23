# Deploying the infrastructure from scratch

For rebuilding this setup in a fresh AWS account. Day-to-day content changes do not need any of this; just push to `main`.

## Prerequisites

- AWS account and an IAM user for Terraform (least privilege, no wildcards), AWS CLI configured (`aws configure`, region `eu-central-1`, output `json`). Never commit credentials.
- Terraform at the version pinned in the workflows.
- A domain whose DNS you can edit (this site uses Bunny DNS).

## Steps

1. **Configure variables.** `cp terraform.tfvars.example terraform.tfvars` and set the domain and a globally unique bucket name. `terraform.tfvars` stays out of Git.
2. **Plan and apply.**
   ```bash
   terraform init
   terraform plan
   terraform apply
   ```
   Creates (S3 buckets in Frankfurt, CloudFront with Origin Access Control and a response-headers policy, an ACM certificate in us-east-1, logging, the contact form stack). Allow 5-10 minutes.
3. **Validate the certificate.** Add the validation CNAME records from the Terraform output at your DNS provider and wait for ACM to show `Issued`.
4. **Point DNS at CloudFront** (the distribution domain from `terraform output`). Use an ALIAS/ANAME or CNAME flattening for the apex if your DNS provider supports it.
5. **Upload the site.** Push to `main` and let GitHub Actions build and deploy, or run it by hand:
   ```bash
   bundle exec jekyll build
   aws s3 sync _site/ s3://<bucket>/ --delete
   aws cloudfront create-invalidation --distribution-id <id> --paths "/*"
   ```
6. **Verify.** Open the site, check headers (`curl -I`), run a TLS test, and submit the contact form.

## Troubleshooting

- *Bucket already exists:* names are global; change `bucket_name`.
- *Access denied on upload:* `aws sts get-caller-identity` shows which credentials are active.
- *403 from CloudFront:* wait for the distribution to deploy; confirm the bucket policy and that `index.html` exists.
- *Certificate stuck pending:* the validation records are wrong or not yet propagated.
- *Changes not showing:* invalidate CloudFront and hard-refresh the browser.

## Tear down

The bucket is versioned, so `aws s3 rm --recursive` is not enough; delete object versions and delete markers first (or use `terraform destroy` with `force_destroy` set on the bucket). Then `terraform destroy`. Destroying removes the site; do it deliberately.

## Cost

Roughly a few dollars per month or less for S3, CloudFront and logs at personal-site traffic; the contact form is near zero. Check current AWS pricing for exact numbers.
