"""The contract is the seam between the CLI and the Mac app, and this is its CLI end.

contract/commands.json is generated from the CLI's source by contract/extract.py. These tests
regenerate it in memory and compare: an upstream merge that adds a flag, reorders a prompt, or
restructures the dispatch fails here loudly, naming what to do — instead of the app's map of the
CLI going stale quietly. The app end is macos/Tests/FDBAppTests/ContractTests.swift; together the
two ends cannot drift silently.
"""

import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'contract'))

import extract  # noqa: E402

from fuck_data_brokers import cli  # noqa: E402

CONTRACT = ROOT / 'contract' / 'commands.json'


def committed():
    return json.loads(CONTRACT.read_text(encoding='utf-8'))


class ContractDriftTests(unittest.TestCase):
    def test_the_committed_contract_matches_the_source(self):
        fresh = extract.build_contract()
        self.assertEqual(fresh, committed(),
                         'the CLI changed since contract/commands.json was generated: run '
                         'python3 contract/extract.py, read the diff, and update the screens it names')

    def test_every_command_in_the_table_is_described_in_order(self):
        described = [command['name'] for command in committed()['commands']]
        self.assertEqual(described, [name for name, _, _ in cli.COMMANDS])


class ContractShapeTests(unittest.TestCase):
    """The invariants the app end relies on: a closed control vocabulary, choices only on choice
    controls, secrets only from the secret prompt, JSON output only where the flag exists, and
    every prompt site a function that really exists."""

    def setUp(self):
        self.contract = committed()
        self.kinds = set(self.contract['control_vocabulary'])

    def test_controls_use_the_vocabulary(self):
        for command in self.contract['commands']:
            for entry in command['inputs']:
                self.assertIn(entry['control'], self.kinds,
                              '{} {} uses a control outside the vocabulary'.format(command['name'], entry['arg']))
        for site in self.contract['prompt_sites']:
            for prompt in site['prompts']:
                self.assertIn(prompt['control'], self.kinds,
                              '{} {} uses a control outside the vocabulary'.format(site['module'], prompt['at']))

    def test_choices_only_on_choice_controls(self):
        for command in self.contract['commands']:
            for entry in command['inputs']:
                self.assertEqual('choices' in entry, entry['control'] == 'choice',
                                 '{} {}: choices and control kind disagree'.format(command['name'], entry['arg']))

    def test_secrets_only_come_from_the_secret_prompt(self):
        for site in self.contract['prompt_sites']:
            for prompt in site['prompts']:
                if prompt['control'] == 'secret':
                    self.assertEqual(prompt['via'], 'read_prompt',
                                     '{} {} is marked secret but not asked by read_prompt'.format(site['module'], prompt['at']))

    def test_json_output_matches_the_flag(self):
        for command in self.contract['commands']:
            has_flag = any(entry['arg'] == '--json' for entry in command['inputs'])
            self.assertEqual(command['json_output'], has_flag,
                             '{}: json_output and the --json flag disagree'.format(command['name']))

    def test_every_prompt_site_is_a_real_function(self):
        for site in self.contract['prompt_sites']:
            source = (ROOT / 'src' / 'fuck_data_brokers' / site['module']).read_text(encoding='utf-8')
            self.assertIn('def ' + site['function'] + '(', source,
                          'the contract names {}:{} but that function is gone'.format(site['module'], site['function']))

    def test_reaches_name_sites_the_contract_has(self):
        sites = {(site['module'], site['function']) for site in self.contract['prompt_sites']}
        for links in self.contract['reaches'].values():
            for link in links:
                module, function = link.split(':')
                self.assertIn((module, function), sites,
                              'reaches names {}:{} which is not a prompt site'.format(module, function))


if __name__ == '__main__':
    unittest.main()
