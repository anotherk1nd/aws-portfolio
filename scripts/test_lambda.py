import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
os.environ['WEBSITE_URL'] = 'https://joshuafenech.de'
os.environ['RECIPIENT_EMAIL'] = 'hello@joshuafenech.de'
os.environ.setdefault('AWS_DEFAULT_REGION', 'eu-central-1')

from unittest.mock import MagicMock
sys.modules['boto3'] = MagicMock()   # fake boto3: no install, no AWS calls
import lambda_contact_form as lcf

lcf.ses_client = MagicMock()   # no real email is ever sent

def post(body):
    return lcf.lambda_handler({'httpMethod': 'POST', 'body': body, 'isBase64Encoded': False}, None)

cases = {
 'valid':        'name=Test&email=a%40example.com&message=Hello%0AWorld',
 'missing':      'name=Test&email=&message=x',
 'bad_email':    'name=Test&email=not-an-email&message=x',
 'long_message': 'name=Test&email=a%40example.com&message=' + 'x'*5001,
 'long_name':    'name=' + 'x'*101 + '&email=a%40example.com&message=x',
 'crlf_name':    'name=A%0D%0ABcc%3A%20evil%40example.com&email=a%40example.com&message=x',
 'crlf_email':   'name=A&email=a%40example.com%0D%0ABcc%3A%20evil%40example.com&message=x',
 'html':         'name=%3Cscript%3E&email=a%40example.com&message=%3Cimg%20src%3Dx%3E',
 'empty_body':   '',
 'none_body':    None,
}
for label, body in cases.items():
    lcf.ses_client.reset_mock()
    r = post(body)
    sent = lcf.ses_client.send_email.called
    print(f"{label:13} -> {r['statusCode']} {r['headers']['Location']} | email sent: {sent}")
    if sent:
        kw = lcf.ses_client.send_email.call_args.kwargs
        print('   Subject:', kw['Message']['Subject']['Data'])
        print('   ReplyTo:', kw['ReplyToAddresses'])
        print('   Body   :', repr(kw['Message']['Body']['Text']['Data']))
