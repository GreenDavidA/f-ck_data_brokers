"""The Mac app's screens are a map of the CLI, and a map goes stale. These tests keep it honest.

Every command in the tool's table has a screen (except the two that are not daily actions), and the
screens that pipe answers into a command's prompts pin the prompt order they were written against.
An upstream merge that adds a command, renames one, or reorders a prompt fails here loudly, naming
the screen to update — instead of the app quietly answering the wrong question."""

import re
import unittest
from pathlib import Path

from fuck_data_brokers import cli

ROOT = Path(__file__).resolve().parent.parent
SOURCES = ROOT / 'macos' / 'Sources' / 'FDBApp'

# Commands a person does not run from a window: mcp is a server for an AI, update-list is the list
# maintainer's tool. Everything else in the table must have a screen.
NO_SCREEN = {'mcp', 'update-list'}


def commands_the_app_runs():
    """The first word of every argv the app builds, read out of the Swift sources.

    A line only counts when it builds an argv (or the schedule panel's argument list, or calls
    tool.run): field reads like v.v("name") are removed first, and a first word starting with a
    dash is a flag, not a command."""
    found = set()
    for path in sorted(SOURCES.glob('*.swift')):
        for line in path.read_text(encoding='utf-8').splitlines():
            if not any(marker in line for marker in ('argv', 'arguments', 'tool.run(')):
                continue
            line = re.sub(r'v\.v\("[^"]*"\)', '', line)
            line = re.sub(r'\.on\("[^"]*"\)', '', line)
            bracket = re.search(r'\[([^\]]*)\]', line)
            if not bracket:
                continue
            literal = re.search(r'"([^"]*)"', bracket.group(1))
            if literal and not literal.group(1).startswith('-'):
                found.add(literal.group(1))
    return found


class ScreenCoverageTests(unittest.TestCase):
    def command_table(self):
        return [name for name, _, _ in cli.COMMANDS]

    def test_every_command_has_a_screen(self):
        missing = sorted(set(self.command_table()) - NO_SCREEN - commands_the_app_runs())
        self.assertEqual(missing, [], 'commands with no screen in the Mac app: add one in macos/Sources/FDBApp/Screens*.swift, '
                                      'or add it to NO_SCREEN here if it is not a daily action')

    def test_no_screen_invents_a_command(self):
        unknown = sorted(commands_the_app_runs() - set(self.command_table()))
        self.assertEqual(unknown, [], 'screens run commands the CLI does not have: a typo in the mapping, or an upstream rename')


class PipedPromptOrderTests(unittest.TestCase):
    """The screens that answer a command's prompts were written against its prompt order and wording.
    These anchors pin both: a reordering, a rewording or a removed prompt fails here, and the message
    names the screen whose build closure must change."""

    def function_source(self, module, name):
        text = (ROOT / 'src' / 'fuck_data_brokers' / module).read_text(encoding='utf-8')
        start = text.index('def ' + name + '(')
        rest = text[start + 4:]
        end = rest.find('\ndef ')  # the next top-level function; nested defs are indented
        return rest[:end] if end != -1 else rest

    def assert_prompts_in_order(self, module, name, anchors, screen):
        source = self.function_source(module, name)
        positions = []
        for anchor in anchors:
            at = source.find(anchor)
            self.assertNotEqual(at, -1, '{}.{} no longer says {!r}: the {} screen pipes answers in the old order. '
                                        'Update its build closure (and this anchor) to match.'.format(module[:-3], name, anchor, screen))
            positions.append(at)
        self.assertEqual(positions, sorted(positions), '{}.{} asks these in a different order than the {} screen answers them: {}'
                         .format(module[:-3], name, screen, anchors))

    def test_setup_profile_fields_keep_their_order(self):
        source = self.function_source('commands.py', 'do_setup')
        start = source.index('fields = [')
        end = source.index(']', start)
        fields = re.findall(r"\('(\w+)'", source[start:end])
        self.assertEqual(fields, ['name', 'email', 'email2', 'reply_only', 'alias_domain', 'own_domain', 'country', 'city', 'region', 'place'],
                         'the setup interview changed: the Your details screen answers these fields in this order')
        # The screen omits the reply_only answer when no second address is given, because the tool skips it then.
        self.assertIn("if field == 'reply_only' and not old.get('email2'", source,
                      'the tool no longer skips the reply_only question without a second address: the Your details screen must always pipe it')

    def test_setup_still_takes_a_place_key(self):
        # The Your details screen pipes a place key like "california" instead of a menu number.
        self.assertIn('pick_place(default)', self.function_source('commands.py', 'do_setup'),
                      'setup no longer asks for a place through pick_place: the Your details screen must change')
        pick = self.function_source('commands.py', 'pick_place')
        self.assertIn('if answer in (key, laws.PLACES[key][0].lower())', pick,
                      'pick_place no longer accepts a place key in words: the Your details screen must pipe a number instead')

    def test_letters_still_asks_the_warning_then_the_number(self):
        self.assert_prompts_in_order('commands.py', 'do_letters',
                                     ['Write to them anyway? (y/N)', 'Your number including'],
                                     'Write Letters screen')

    def test_reply_still_ends_at_a_lone_dot(self):
        self.assert_prompts_in_order('commands.py', 'do_reply',
                                     ['Finish with a line containing only a dot', "line.strip() == '.'"],
                                     'Answer a reply screen')

    def test_optout_all_still_asks_in_the_order_the_answers_box_expects(self):
        self.assert_prompts_in_order('commands.py', 'do_optout_all',
                                     ['Where do you live?', 'Which US state or DC?', 'Do you live in Quebec?',
                                      'Country for local coverage', 'US state for local directories',
                                      'S to send these emails and prepare forms'],
                                     'Review & send a regional batch screen')

    def test_telecom_still_asks_for_the_number(self):
        self.assert_prompts_in_order('commands.py', 'do_telecom',
                                     ['The phone number you have with'],
                                     'Phone company screen')

    def test_leak_check_still_asks_for_the_password(self):
        self.assert_prompts_in_order('commands.py', 'do_password',
                                     ['Password (Enter to skip)'],
                                     'Leak check screen')

    def test_mail_settings_still_ask_in_the_order_the_screen_pipes(self):
        # The Mailbox screen pipes: server, security, username (for SMTP then IMAP), the CA file,
        # then the two passwords when Remember is on.
        self.assert_prompts_in_order('mailsettings.py', 'configure',
                                     ['server (host:port)', 'security (starttls or ssl)', "' username'",
                                      'Optional trusted TLS certificate file', 'SMTP app or Bridge password',
                                      'IMAP password (Enter for the same password)'],
                                     'Mailbox screen')

    def test_oauth_settings_still_ask_the_two_questions(self):
        self.assert_prompts_in_order('cloudmail.py', 'configure',
                                     ['OAuth application client ID', 'Microsoft tenant ID or domain'],
                                     'Mailbox screen')


if __name__ == '__main__':
    unittest.main()
