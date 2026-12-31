"""The kind pickers (BrokerKinds in Form.swift) exist only where the CLI has a
closed set: kinds.TYPES, which kinds.chosen refuses anything outside.
This pins the embedded options to kinds.TYPES, so an upstream type fails
loudly instead of silently offering a kind the tool will not recognise."""

import re
import unittest
from pathlib import Path

from fuck_data_brokers import kinds

ROOT = Path(__file__).resolve().parent.parent
FORM_SWIFT = ROOT / 'macos' / 'Sources' / 'FDBApp' / 'Form.swift'


def embedded():
    text = FORM_SWIFT.read_text(encoding='utf-8')
    start = text.index('static let options')
    start = text.index('= [', start) + 3
    end = text.index(']', start)
    return re.findall(r'"([^"]*)"', text[start:end])


def embedded_labels():
    text = FORM_SWIFT.read_text(encoding='utf-8')
    start = text.index('static let labels')
    end = text.index('\n    ]', start)
    return dict(re.findall(r'"([a-z-]+)": "[a-z-]+ — ([^"]+)"', text[start:end]))


class BrokerKindsTests(unittest.TestCase):
    def test_kind_options_match_kinds_types(self):
        self.assertEqual(embedded(), [''] + list(kinds.TYPES),
                         'BrokerKinds.options does not match kinds.TYPES')

    def test_kind_descriptions_match_kinds_types(self):
        # The descriptions are kinds.TYPES verbatim: a shortened paraphrase
        # in the app drifts from the words the CLI prints for `types`.
        self.assertEqual(embedded_labels(), kinds.TYPES,
                         'BrokerKinds.labels descriptions do not match kinds.TYPES')


if __name__ == '__main__':
    unittest.main()
