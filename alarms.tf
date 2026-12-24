# CloudWatch alarms and GuardDuty. Sends to the email topics in monitoring.tf.
# Apply by hand with an admin login, not from CI.
# Uses 7 of the 10 alarms in the CloudWatch free tier.

variable "alarm_requests_per_hour" {
  description = "CloudFront requests in one hour that trigger an email"
  type        = number
  default     = 4000
}

variable "alarm_gigabytes_per_hour" {
  description = "CloudFront data transfer in one hour, in GB, that triggers an email"
  type        = number
  default     = 0.1
}

variable "alarm_form_requests" {
  description = "Contact form requests in 5 minutes that trigger an email"
  type        = number
  default     = 50
}

# ---------- Site traffic (CloudFront metrics only exist in us-east-1) ----------

locals {
  traffic_alarms = {
    Requests = {
      threshold   = var.alarm_requests_per_hour
      description = "Unusually many requests to the website in one hour. Check for a flood or scraping."
    }
    BytesDownloaded = {
      threshold   = var.alarm_gigabytes_per_hour * 1000 * 1000 * 1000
      description = "Unusually high data transfer from the website in one hour. This can cost money."
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "traffic" {
  for_each = local.traffic_alarms
  provider = aws.us_east_1

  alarm_name          = "website-${lower(each.key)}-high"
  alarm_description   = each.value.description
  namespace           = "AWS/CloudFront"
  metric_name         = each.key
  statistic           = "Sum"
  period              = 3600
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = each.value.threshold
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts_us.arn]

  dimensions = {
    DistributionId = aws_cloudfront_distribution.website.id
    Region         = "Global"
  }
}

# ---------- Certificate expiry ----------
# ACM normally renews well before this. An email means renewal has failed,
# most likely because the DNS validation record is missing.

resource "aws_cloudwatch_metric_alarm" "certificate" {
  provider = aws.us_east_1

  alarm_name          = "website-certificate-expiring"
  alarm_description   = "The website certificate expires in under 30 days and has not renewed. Check its DNS validation record."
  namespace           = "AWS/CertificateManager"
  metric_name         = "DaysToExpiry"
  statistic           = "Minimum"
  period              = 86400
  evaluation_periods  = 1
  comparison_operator = "LessThanThreshold"
  threshold           = 30
  treat_missing_data  = "ignore"
  alarm_actions       = [aws_sns_topic.alerts_us.arn]

  dimensions = {
    CertificateArn = aws_acm_certificate.site.arn
  }
}

# ---------- Contact form ----------

locals {
  form_lambda_dimensions = {
    FunctionName = aws_lambda_function.contact_form.function_name
  }

  form_api_dimensions = {
    ApiName = aws_api_gateway_rest_api.contact_form.name
    Stage   = aws_api_gateway_stage.prod.stage_name
  }

  form_alarms = {
    lambda-errors = {
      namespace   = "AWS/Lambda"
      metric      = "Errors"
      threshold   = 1
      dimensions  = local.form_lambda_dimensions
      description = "The contact form code failed. A message may have been lost."
    }
    lambda-throttles = {
      namespace   = "AWS/Lambda"
      metric      = "Throttles"
      threshold   = 1
      dimensions  = local.form_lambda_dimensions
      description = "The contact form hit its concurrency limit. Possible abuse."
    }
    api-server-errors = {
      namespace   = "AWS/ApiGateway"
      metric      = "5XXError"
      threshold   = 1
      dimensions  = local.form_api_dimensions
      description = "The contact form API returned a server error."
    }
    api-burst = {
      namespace   = "AWS/ApiGateway"
      metric      = "Count"
      threshold   = var.alarm_form_requests
      dimensions  = local.form_api_dimensions
      description = "Many contact form requests in 5 minutes. Possible spam or abuse."
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "contact_form" {
  for_each = local.form_alarms

  alarm_name          = "contact-form-${each.key}"
  alarm_description   = each.value.description
  namespace           = each.value.namespace
  metric_name         = each.value.metric
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = each.value.threshold
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts_eu.arn]
  dimensions          = each.value.dimensions
}

# ---------- GuardDuty ----------
# Free for 30 days per region, then billed by usage. The optional protection
# plans are switched off so that only the basic log analysis can cost anything.

locals {
  guardduty_disabled_features = toset([
    "S3_DATA_EVENTS",
    "EKS_AUDIT_LOGS",
    "EBS_MALWARE_PROTECTION",
    "RDS_LOGIN_EVENTS",
    "LAMBDA_NETWORK_LOGS",
  ])

  # Severity 4 and up is medium or worse.
  guardduty_pattern = {
    source      = ["aws.guardduty"]
    detail-type = ["GuardDuty Finding"]
    detail      = { severity = [{ numeric = [">=", 4] }] }
  }

  guardduty_input_paths = {
    type     = "$.detail.type"
    severity = "$.detail.severity"
    region   = "$.region"
    time     = "$.time"
  }
  guardduty_input_template = "\"GuardDuty finding: <type>, severity <severity>, in <region> at <time>. Open GuardDuty in the AWS console for details.\""
}

resource "aws_guardduty_detector" "eu" {
  enable = true
}

resource "aws_guardduty_detector" "us" {
  provider = aws.us_east_1
  enable   = true
}

resource "aws_guardduty_detector_feature" "eu" {
  for_each    = local.guardduty_disabled_features
  detector_id = aws_guardduty_detector.eu.id
  name        = each.key
  status      = "DISABLED"

  # AWS adds sub-settings here by itself; without this, every plan wants to replace them.
  lifecycle {
    ignore_changes = [additional_configuration]
  }
}

resource "aws_guardduty_detector_feature" "us" {
  for_each    = local.guardduty_disabled_features
  provider    = aws.us_east_1
  detector_id = aws_guardduty_detector.us.id
  name        = each.key
  status      = "DISABLED"

  # AWS adds sub-settings here by itself; without this, every plan wants to replace them.
  lifecycle {
    ignore_changes = [additional_configuration]
  }
}

resource "aws_cloudwatch_event_rule" "guardduty_eu" {
  name          = "security-guardduty"
  event_pattern = jsonencode(local.guardduty_pattern)
}

resource "aws_cloudwatch_event_target" "guardduty_eu" {
  rule = aws_cloudwatch_event_rule.guardduty_eu.name
  arn  = aws_sns_topic.alerts_eu.arn

  input_transformer {
    input_paths    = local.guardduty_input_paths
    input_template = local.guardduty_input_template
  }
}

resource "aws_cloudwatch_event_rule" "guardduty_us" {
  provider      = aws.us_east_1
  name          = "security-guardduty"
  event_pattern = jsonencode(local.guardduty_pattern)
}

resource "aws_cloudwatch_event_target" "guardduty_us" {
  provider = aws.us_east_1
  rule     = aws_cloudwatch_event_rule.guardduty_us.name
  arn      = aws_sns_topic.alerts_us.arn

  input_transformer {
    input_paths    = local.guardduty_input_paths
    input_template = local.guardduty_input_template
  }
}

# ---------- CloudFront server errors ----------

resource "aws_cloudwatch_metric_alarm" "site_errors" {
  provider = aws.us_east_1

  alarm_name          = "website-server-errors"
  alarm_description   = "CloudFront is returning server errors. The website may be down."
  namespace           = "AWS/CloudFront"
  metric_name         = "5xxErrorRate"
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 3
  datapoints_to_alarm = 2
  comparison_operator = "GreaterThanThreshold"
  threshold           = 5
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts_us.arn]

  dimensions = {
    DistributionId = aws_cloudfront_distribution.website.id
    Region         = "Global"
  }
}
