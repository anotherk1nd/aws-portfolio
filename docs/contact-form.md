# Contact form

The contact form is serverless: a static HTML form posts to API Gateway, which invokes a Lambda function that sends the message by SES to the site owner's inbox. There is no database and nothing is stored beyond logs.

```
Browser form  ->  API Gateway (POST /contact)  ->  Lambda (Python)  ->  SES  ->  inbox
                        |                              |
                  access log (no IP)             CloudWatch logs, X-Ray
```

## What the Lambda does

Source: the `lambda_contact_form.py` in the repo (confirm the exact path with `git ls-files | grep -i contact`).

- Parses the form body and requires the `WEBSITE_URL` environment variable.
- Strips CR/LF from name and email (header-injection protection). The message is also stripped of line breaks at the moment, which flattens multi-line messages (see "Known issues").
- Requires all fields. Maximum lengths: name 100, email 100, message 5000. Checks the email with a regex.
- Sends plain text through SES. Sender and recipient are both `RECIPIENT_EMAIL`; `Reply-To` is the visitor's address, so you can answer with a normal reply.
- Redirects (HTTP 302) back to `/contact?message=sent` or `/contact?error=...`.
- Answers the CORS preflight (`OPTIONS`) with `Access-Control-Allow-Origin: *`.

There is no honeypot or CAPTCHA.

## Infrastructure (Terraform)

Defined in the contact-form Terraform file (check `git ls-files '*.tf'` for the current name):

- Lambda function with its own IAM role. The SES policy is limited to two identities, with a `ses:FromAddress` condition.
- API Gateway REST API with a `POST /contact` method and an `OPTIONS` method for CORS.
- Stage throttling of 2 requests/second, burst 5, plus X-Ray tracing on the stage and the Lambda.
- API Gateway access logging **without client IP**.

> Verify that the throttling and X-Ray settings are actually applied (a plan is not an apply):
> ```bash
> aws apigateway get-stage --rest-api-id <api-id> --stage-name prod --region eu-central-1 \
>   --query '{xray:tracingEnabled,methodSettings:methodSettings}'
> aws lambda get-function-configuration --function-name <function-name> \
>   --region eu-central-1 --query TracingConfig
> ```

## First-time setup

1. **Verify the SES identity** and wait for the status `Success`:
   ```bash
   aws ses verify-email-identity --email-address <your-address> --region eu-central-1
   aws ses get-identity-verification-attributes --identities <your-address> --region eu-central-1
   ```
   Click the link in the email AWS sends.
2. **Apply Terraform** (`terraform init`, `terraform plan`, read the plan, `terraform apply`). Note the `contact_form_api_url` output.
3. **Point the form at the API.** The form's `action` must be the API URL from step 2, in the contact page's HTML (look in `contact.md` or `_layouts/`).
4. **Build and test locally** (see `local-development.md`), then push to `main` to deploy.

## Testing

- Submit the live form at `/contact`. You should land on `/contact?message=sent` and receive an email whose Reply-To is the address you entered.
- Check logs: `aws logs tail /aws/lambda/<function-name> --follow`.
- Invoke the Lambda directly:
  ```bash
  aws lambda invoke --function-name <function-name> \
    --payload '{"httpMethod":"POST","body":"name=Test&email=test@example.com&message=Hello"}' \
    --cli-binary-format raw-in-base64-out response.json && cat response.json
  ```
- No email? Check the SES identity status first, then the Lambda log.

## SES sandbox

New SES accounts start in sandbox mode: mail can only go **to** verified addresses, with a daily cap. Because this form only sends to the owner's own verified address, the sandbox is sufficient. Production access is only needed to mail arbitrary recipients (for example an auto-responder).

## Cost

Normally close to zero: Lambda, API Gateway and SES charges at this volume are cents per month. Check current AWS pricing rather than relying on figures in old notes.

## Known issues / ideas

- Multi-line messages are flattened because CR/LF is stripped from the message too. CR/LF only needs removing from header fields (name, email).
- No spam defence beyond throttling. A honeypot field is a cheap first step; CAPTCHA would add a third-party dependency.
- Possible extras: HTML email template, auto-responder (needs SES production access), a DynamoDB backup copy.
