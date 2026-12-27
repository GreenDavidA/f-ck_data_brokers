"""--json: the result of a command as one JSON object, for another program to read. The words a person sees are
unchanged; the JSON is the same result, structured."""

import contextlib
import io
import json
import os
import smtplib
import time
from unittest import mock

from fuck_data_brokers import cli, inbound, person, roster, storage, tracker

from .support import FdbCase, REGISTRY

MAIL_ENV = {'FDB_SMTP_HOST': 'smtp.example-host.com', 'FDB_SMTP_PASS': 'app-password-for-test'}


class SpamRefusingServer:
    """A stand-in provider that takes one letter and refuses the next as spam: a refusal, not a bounce, so the letter
    stays queued behind the others."""

    def __init__(self, host, port, local_hostname=None, timeout=None):
        pass

    def __enter__(self):
        return self

    def __exit__(self, *problem):
        return False

    def starttls(self, context=None):
        pass

    def login(self, user, password):
        pass

    def send_message(self, message):
        if 'filtered' in str(message['To']):
            raise smtplib.SMTPDataError(554, b'5.7.1 Rejected: message filtered as spam')
        return {}


class JsonOutputTests(FdbCase):
    def test_status_json_is_the_same_result_the_words_are_read_from(self):
        self.person()
        storage.save(self.state)
        with contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(cli.main(['status', '--json']), 0)
        result = json.loads(out.getvalue())
        self.assertEqual(result, tracker.status(storage.load()))
        self.assertEqual(result['requests'], 0)

    def test_send_json_reports_what_went_and_what_the_server_refused(self):
        person.set_profile(self.state, 'Avery Exampleton', 'avery@example.com', '', '', '', 'california')
        roster.import_registry(self.state, REGISTRY)
        roster.add_broker(self.state, 'Aaa Filtered Co', 'filtered@broker.example.com')  # sorts first, so it is among the letters written
        tracker.prepare(self.state, 3)
        tracker.accept_letters_warning(self.state)
        storage.save(self.state)
        queue = tracker.send_queue(self.state, 3)
        self.assertTrue(any('filtered' in item['to'] for item in queue), 'the letter the server will refuse is in the queue')
        with mock.patch.multiple(smtplib, SMTP=SpamRefusingServer), mock.patch.object(time, 'sleep', lambda seconds: None), \
                mock.patch.dict(os.environ, MAIL_ENV), contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(cli.main(['send', '--limit', '3', '--json']), 0)
        result = json.loads(out.getvalue())
        self.assertEqual(len(result['sent']), 2, 'the letters the server took')
        self.assertEqual(len(result['refused']), 1, 'the one it refused, with its reason')
        self.assertIn('filtered', result['refused'][0]['why'])
        self.assertEqual(result['waiting_to_send'], 1, 'the refused letter is still queued')
        self.assertFalse(result['held_new'])

    def test_send_json_without_anything_waiting_says_so(self):
        self.person()
        storage.save(self.state)
        with contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(cli.main(['send', '--json']), 0)  # no server configured, and nothing to send: no connection is made
        result = json.loads(out.getvalue())
        self.assertEqual((result['sent'], result['refused'], result['waiting_to_send']), ([], [], 0))

    def test_auto_json_carries_the_whole_routine_result(self):
        self.person()
        storage.save(self.state)
        with contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(cli.main(['auto', '--limit', '2', '--json']), 0)
        result = json.loads(out.getvalue())
        for key in ('new_brokers', 'letters_written', 'reminders_written', 'sent', 'notes', 'waiting_to_send', 'forms_waiting'):
            self.assertIn(key, result)
        self.assertEqual(len(result['sent']), 0, 'nothing was asked to send')

    def test_inbox_json_lists_the_replies_and_the_notices_set_aside(self):
        self.person()
        self.state['to_read'] = ['an unread notice from an earlier run']
        storage.save(self.state)
        found = [{'ref': 'req-a1b2c3d4', 'broker': 'Example Broker 1', 'kind': 'excuse', 'answer': None, 'meaning': 'they asked for proof of identity'}]
        with mock.patch.object(inbound, 'inbox', lambda state, password=None, **kw: list(found)), \
                mock.patch.dict(os.environ, MAIL_ENV), contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(cli.main(['inbox', '--json']), 0)
        result = json.loads(out.getvalue())
        self.assertEqual(result['replies'], found)
        self.assertEqual(result['set_aside'], ['an unread notice from an earlier run'], 'the notices a scheduled run kept are shown once, as the words show them')
        self.assertNotIn('to_read', storage.load(), 'and shown means shown')

    def test_the_words_a_person_reads_have_not_changed(self):
        self.person()
        storage.save(self.state)
        with contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(cli.main(['status']), 0)
        shown = out.getvalue()
        self.assertNotIn('{"', shown, 'no JSON where a person reads')
        self.assertIn('A sent letter is not a deletion', shown)
