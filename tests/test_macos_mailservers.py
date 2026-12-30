"""The server suggestions (MailServers.swift) mirror the CLI's own defaults:
mailsettings.FREE_MAIL for the SMTP host, reading_server for the IMAP host,
and endpoint()'s port/security defaults. This pins the Swift suggestions to
those, so an upstream change fails loudly instead of prefilling a wrong host."""

import re
import unittest
from pathlib import Path

from fuck_data_brokers import mailsettings

ROOT = Path(__file__).resolve().parent.parent
MAIL_SERVERS_SWIFT = ROOT / 'macos' / 'Sources' / 'FDBApp' / 'MailServers.swift'


def suggestions():
    """Every (smtpServer, smtpSecurity, imapServer, imapSecurity) tuple in the file."""
    text = MAIL_SERVERS_SWIFT.read_text(encoding='utf-8')
    return re.findall(
        r'Suggestion\(smtpServer: "([^"]+)", smtpSecurity: "([^"]+)",\s*imapServer: "([^"]+)", imapSecurity: "([^"]+)"',
        text)


class MailServersTests(unittest.TestCase):
    def test_suggestions_match_free_mail_and_reading_server(self):
        found = {(smtp, imap) for smtp, _smtp_sec, imap, _imap_sec in suggestions()}
        expected = set()
        for domain, smtp_host in mailsettings.FREE_MAIL.items():
            expected.add((smtp_host + ':587', mailsettings.reading_server(smtp_host) + ':993'))
        self.assertEqual(found, expected | {('127.0.0.1:1025', '127.0.0.1:1143')},
                         'MailServers.swift suggestions do not match mailsettings.FREE_MAIL')

    def test_suggestions_use_endpoint_security_defaults(self):
        for _smtp, smtp_sec, _imap, imap_sec in [s for s in suggestions() if not s[0].startswith('127.0.0.1')]:
            self.assertEqual((smtp_sec, imap_sec), ('starttls', 'ssl'),
                             'non-Bridge suggestions use endpoint() security defaults')
        bridge = [s for s in suggestions() if s[0].startswith('127.0.0.1')]
        self.assertEqual(len(bridge), 1)
        self.assertEqual(bridge[0][1:], ('starttls', '127.0.0.1:1143', 'starttls'),
                         'Bridge uses starttls on both local servers')


if __name__ == '__main__':
    unittest.main()
