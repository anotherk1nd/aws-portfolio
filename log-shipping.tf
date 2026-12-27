# Lets Security Onion collect CloudTrail and CloudFront logs.
# S3 tells a queue about each new log file; Security Onion reads the queue and
# downloads the file. Nothing in AWS connects to the home network.
# Apply by hand with an admin login, not from CI.
# Uses resources from main.tf, monitoring.tf and github-oidc.tf.

locals {
  log_sources = {
    cloudtrail = {
      bucket_id  = aws_s3_bucket.cloudtrail.id
      bucket_arn = aws_s3_bucket.cloudtrail.arn
      # Leaves out the CloudTrail-Digest folder, which holds no events.
      prefix = "AWSLogs/${data.aws_caller_identity.ci.account_id}/CloudTrail/"
    }
    cloudfront = {
      bucket_id  = aws_s3_bucket.logs.id
      bucket_arn = aws_s3_bucket.logs.arn
      prefix     = "cloudfront-logs/"
    }
  }
}

resource "aws_sqs_queue" "logs" {
  for_each = local.log_sources

  name                       = "security-onion-${each.key}"
  message_retention_seconds  = 1209600 # 14 days, the maximum, for when the lab is off
  visibility_timeout_seconds = 300
  receive_wait_time_seconds  = 20
  sqs_managed_sse_enabled    = true
}

data "aws_iam_policy_document" "log_queue" {
  for_each = local.log_sources

  statement {
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.logs[each.key].arn]

    principals {
      type        = "Service"
      identifiers = ["s3.amazonaws.com"]
    }

    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [each.value.bucket_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.ci.account_id]
    }
  }
}

resource "aws_sqs_queue_policy" "logs" {
  for_each  = local.log_sources
  queue_url = aws_sqs_queue.logs[each.key].id
  policy    = data.aws_iam_policy_document.log_queue[each.key].json
}

resource "aws_s3_bucket_notification" "logs" {
  for_each = local.log_sources
  bucket   = each.value.bucket_id

  queue {
    queue_arn     = aws_sqs_queue.logs[each.key].arn
    events        = ["s3:ObjectCreated:*"]
    filter_prefix = each.value.prefix
  }

  depends_on = [aws_sqs_queue_policy.logs]
}

# ---------- Read-only user for Security Onion ----------
# Its access key is created by hand, so the secret never ends up in the
# Terraform state.

resource "aws_iam_user" "security_onion" {
  name = "security-onion-reader"
}

data "aws_iam_policy_document" "security_onion" {
  statement {
    sid = "ReadQueues"
    actions = [
      "sqs:ReceiveMessage",
      "sqs:DeleteMessage",
      "sqs:ChangeMessageVisibility",
      "sqs:GetQueueAttributes",
    ]
    resources = [for q in aws_sqs_queue.logs : q.arn]
  }

  statement {
    sid       = "ReadLogFiles"
    actions   = ["s3:GetObject"]
    resources = [for s in local.log_sources : "${s.bucket_arn}/${s.prefix}*"]
  }
}

resource "aws_iam_user_policy" "security_onion" {
  name   = "read-logs"
  user   = aws_iam_user.security_onion.name
  policy = data.aws_iam_policy_document.security_onion.json
}

output "security_onion_queue_urls" {
  value = { for k, q in aws_sqs_queue.logs : k => q.url }
}
