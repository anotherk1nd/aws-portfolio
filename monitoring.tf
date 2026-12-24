# Account monitoring: CloudTrail, email alerts, Access Analyzer and a budget.
# Apply by hand with an admin login, not from CI.
# Uses data.aws_caller_identity.ci and var.ci_bucket_name from github-oidc.tf.

variable "security_alert_email" {
  description = "Address that receives security and budget alerts"
  type        = string
}

locals {
  trail_name = "account-trail"
  trail_arn  = "arn:aws:cloudtrail:eu-central-1:${data.aws_caller_identity.ci.account_id}:trail/${local.trail_name}"

  us_event_bus_arn = "arn:aws:events:us-east-1:${data.aws_caller_identity.ci.account_id}:event-bus/default"

  # AWS records root logins in us-east-1, us-east-2 or us-west-2, so the other
  # two regions forward them to us-east-1 (see "Root logins" below).
  root_login_pattern = {
    detail-type = ["AWS Console Sign In via CloudTrail"]
    detail      = { userIdentity = { type = ["Root"] } }
  }

  # IAM is global and its events arrive in us-east-1.
  alert_patterns_us = {
    root-login = local.root_login_pattern

    iam-change = {
      source      = ["aws.iam"]
      detail-type = ["AWS API Call via CloudTrail"]
      detail = {
        eventName = [
          "CreateAccessKey", "UpdateAccessKey",
          "CreateUser", "CreateLoginProfile", "UpdateLoginProfile", "AddUserToGroup",
          "DeactivateMFADevice", "DeleteVirtualMFADevice",
          "CreateRole", "UpdateAssumeRolePolicy",
          "AttachUserPolicy", "AttachGroupPolicy", "AttachRolePolicy",
          "PutUserPolicy", "PutGroupPolicy", "PutRolePolicy",
          "CreatePolicyVersion", "SetDefaultPolicyVersion",
          "CreateOpenIDConnectProvider", "AddClientIDToOpenIDConnectProvider",
          "CreateSAMLProvider", "UpdateSAMLProvider",
        ]
      }
    }
  }

  # Changes to the trail are recorded in its home region.
  alert_patterns_eu = {
    cloudtrail-change = {
      source      = ["aws.cloudtrail"]
      detail-type = ["AWS API Call via CloudTrail"]
      detail      = { eventName = ["StopLogging", "DeleteTrail", "UpdateTrail", "PutEventSelectors"] }
    }
  }

  alert_input_paths = {
    event  = "$.detail.eventName"
    who    = "$.detail.userIdentity.arn"
    ip     = "$.detail.sourceIPAddress"
    region = "$.detail.awsRegion"
    time   = "$.detail.eventTime"
  }
  alert_input_template = "\"AWS security alert: <event> by <who> from <ip> in <region> at <time>. If this was not you, investigate now.\""
}

# ---------- CloudTrail ----------

resource "aws_s3_bucket" "cloudtrail" {
  bucket = "${var.ci_bucket_name}-cloudtrail"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_public_access_block" "cloudtrail" {
  bucket                  = aws_s3_bucket.cloudtrail.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "cloudtrail" {
  bucket = aws_s3_bucket.cloudtrail.id

  rule {
    id     = "expire-after-one-year"
    status = "Enabled"
    filter {}

    expiration {
      days = 365
    }
  }
}

data "aws_iam_policy_document" "cloudtrail_bucket" {
  statement {
    sid       = "CloudTrailAclCheck"
    actions   = ["s3:GetBucketAcl"]
    resources = [aws_s3_bucket.cloudtrail.arn]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }

  statement {
    sid       = "CloudTrailWrite"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.cloudtrail.arn}/AWSLogs/${data.aws_caller_identity.ci.account_id}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }
  }

  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.cloudtrail.arn, "${aws_s3_bucket.cloudtrail.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "cloudtrail" {
  bucket = aws_s3_bucket.cloudtrail.id
  policy = data.aws_iam_policy_document.cloudtrail_bucket.json

  depends_on = [aws_s3_bucket_public_access_block.cloudtrail]
}

resource "aws_cloudtrail" "account" {
  name                          = local.trail_name
  s3_bucket_name                = aws_s3_bucket.cloudtrail.id
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true

  depends_on = [aws_s3_bucket_policy.cloudtrail]
}

# ---------- Email topics, one per region ----------
# Not encrypted with alias/aws/sns: EventBridge can't publish to a topic that
# uses that AWS managed key.

resource "aws_sns_topic" "alerts_eu" {
  name = "security-alerts"
}

resource "aws_sns_topic" "alerts_us" {
  provider = aws.us_east_1
  name     = "security-alerts"
}

data "aws_iam_policy_document" "alerts_eu" {
  statement {
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.alerts_eu.arn]

    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com", "cloudwatch.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "alerts_us" {
  statement {
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.alerts_us.arn]

    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com", "cloudwatch.amazonaws.com"]
    }
  }
}

resource "aws_sns_topic_policy" "alerts_eu" {
  arn    = aws_sns_topic.alerts_eu.arn
  policy = data.aws_iam_policy_document.alerts_eu.json
}

resource "aws_sns_topic_policy" "alerts_us" {
  provider = aws.us_east_1
  arn      = aws_sns_topic.alerts_us.arn
  policy   = data.aws_iam_policy_document.alerts_us.json
}

resource "aws_sns_topic_subscription" "alerts_eu" {
  topic_arn = aws_sns_topic.alerts_eu.arn
  protocol  = "email"
  endpoint  = var.security_alert_email
}

resource "aws_sns_topic_subscription" "alerts_us" {
  provider  = aws.us_east_1
  topic_arn = aws_sns_topic.alerts_us.arn
  protocol  = "email"
  endpoint  = var.security_alert_email
}

# ---------- Alert rules ----------

resource "aws_cloudwatch_event_rule" "alerts_eu" {
  for_each      = local.alert_patterns_eu
  name          = "security-${each.key}"
  event_pattern = jsonencode(each.value)
}

resource "aws_cloudwatch_event_target" "alerts_eu" {
  for_each = local.alert_patterns_eu
  rule     = aws_cloudwatch_event_rule.alerts_eu[each.key].name
  arn      = aws_sns_topic.alerts_eu.arn

  input_transformer {
    input_paths    = local.alert_input_paths
    input_template = local.alert_input_template
  }
}

resource "aws_cloudwatch_event_rule" "alerts_us" {
  for_each      = local.alert_patterns_us
  provider      = aws.us_east_1
  name          = "security-${each.key}"
  event_pattern = jsonencode(each.value)
}

resource "aws_cloudwatch_event_target" "alerts_us" {
  for_each = local.alert_patterns_us
  provider = aws.us_east_1
  rule     = aws_cloudwatch_event_rule.alerts_us[each.key].name
  arn      = aws_sns_topic.alerts_us.arn

  input_transformer {
    input_paths    = local.alert_input_paths
    input_template = local.alert_input_template
  }
}

# ---------- Root logins: forward from the other two regions ----------

provider "aws" {
  alias  = "us_east_2"
  region = "us-east-2"
}

provider "aws" {
  alias  = "us_west_2"
  region = "us-west-2"
}

resource "aws_iam_role" "event_forwarder" {
  name = "eventbridge-forward-root-logins"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "events.amazonaws.com" }
      Condition = { StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.ci.account_id } }
    }]
  })
}

resource "aws_iam_role_policy" "event_forwarder" {
  name = "put-events-us-east-1"
  role = aws_iam_role.event_forwarder.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "events:PutEvents"
      Resource = local.us_event_bus_arn
    }]
  })
}

resource "aws_cloudwatch_event_rule" "root_login_us_east_2" {
  provider      = aws.us_east_2
  name          = "security-forward-root-login"
  event_pattern = jsonencode(local.root_login_pattern)
}

resource "aws_cloudwatch_event_target" "root_login_us_east_2" {
  provider = aws.us_east_2
  rule     = aws_cloudwatch_event_rule.root_login_us_east_2.name
  arn      = local.us_event_bus_arn
  role_arn = aws_iam_role.event_forwarder.arn
}

resource "aws_cloudwatch_event_rule" "root_login_us_west_2" {
  provider      = aws.us_west_2
  name          = "security-forward-root-login"
  event_pattern = jsonencode(local.root_login_pattern)
}

resource "aws_cloudwatch_event_target" "root_login_us_west_2" {
  provider = aws.us_west_2
  rule     = aws_cloudwatch_event_rule.root_login_us_west_2.name
  arn      = local.us_event_bus_arn
  role_arn = aws_iam_role.event_forwarder.arn
}

# ---------- Access Analyzer (external access only, which is free) ----------

resource "aws_accessanalyzer_analyzer" "account" {
  analyzer_name = "account-external-access"
  type          = "ACCOUNT"
}

resource "aws_cloudwatch_event_rule" "access_analyzer" {
  name = "security-external-access"
  event_pattern = jsonencode({
    source      = ["aws.access-analyzer"]
    detail-type = ["Access Analyzer Finding"]
    detail      = { status = ["ACTIVE"] }
  })
}

resource "aws_cloudwatch_event_target" "access_analyzer" {
  rule = aws_cloudwatch_event_rule.access_analyzer.name
  arn  = aws_sns_topic.alerts_eu.arn

  input_transformer {
    input_paths    = { resource = "$.detail.resource" }
    input_template = "\"AWS Access Analyzer: <resource> can be reached from outside the account. Check that this is intended.\""
  }
}

# ---------- Budget ----------

resource "aws_budgets_budget" "monthly" {
  name         = "monthly-account-budget"
  budget_type  = "COST"
  limit_amount = "5"
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.security_alert_email]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = [var.security_alert_email]
  }
}
