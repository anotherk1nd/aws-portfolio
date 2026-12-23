# GitHub Actions deploys through short-lived OIDC credentials instead of a
# long-lived IAM access key. Apply by hand with an admin profile, not from CI.

variable "ci_bucket_name" {
  description = "Website bucket the deploy workflow syncs to"
  type        = string
}

variable "ci_distribution_id" {
  description = "CloudFront distribution the deploy workflow invalidates"
  type        = string
}

variable "ci_github_subject" {
  description = "Exact OIDC subject allowed to assume the deploy role"
  type        = string
  default     = "repo:anotherk1nd/aws-portfolio:ref:refs/heads/main"
}

data "aws_caller_identity" "ci" {}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "ci_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # StringEquals, not StringLike: no other branch, repo or pull request matches.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [var.ci_github_subject]
    }
  }
}

data "aws_iam_policy_document" "ci_deploy" {
  statement {
    sid = "BucketListAndChecks"
    actions = [
      "s3:ListBucket",
      "s3:GetBucketPublicAccessBlock",
      "s3:GetEncryptionConfiguration",
    ]
    resources = ["arn:aws:s3:::${var.ci_bucket_name}"]
  }

  statement {
    sid       = "SyncObjects"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["arn:aws:s3:::${var.ci_bucket_name}/*"]
  }

  statement {
    sid = "CloudFront"
    actions = [
      "cloudfront:CreateInvalidation",
      "cloudfront:GetDistribution",
      "cloudfront:GetDistributionConfig",
    ]
    resources = ["arn:aws:cloudfront::${data.aws_caller_identity.ci.account_id}:distribution/${var.ci_distribution_id}"]
  }
}

resource "aws_iam_role" "ci_deploy" {
  name                 = "github-actions-portfolio-deploy"
  assume_role_policy   = data.aws_iam_policy_document.ci_trust.json
  max_session_duration = 3600
}

resource "aws_iam_role_policy" "ci_deploy" {
  name   = "portfolio-deploy"
  role   = aws_iam_role.ci_deploy.id
  policy = data.aws_iam_policy_document.ci_deploy.json
}

output "ci_deploy_role_arn" {
  value = aws_iam_role.ci_deploy.arn
}
