"""The app embeds the place keys it offers as a picker (D4). This pins the embedded list to the CLI's
own laws.PLACES, so an upstream addition or rename fails here loudly instead of silently staling the
picker. Regenerate macos/Sources/FDBApp/Places.swift from laws.PLACES when this fails."""

import re
import unittest
from pathlib import Path

from fuck_data_brokers import laws

ROOT = Path(__file__).resolve().parent.parent
PLACES_SWIFT = ROOT / 'macos' / 'Sources' / 'FDBApp' / 'Places.swift'


def embedded_keys():
    text = PLACES_SWIFT.read_text(encoding='utf-8')
    start = text.index('static let keys')
    end = text.index('\n    ]', start)
    return re.findall(r'"([a-z_]+)"', text[start:end])


class PlacesTests(unittest.TestCase):
    def test_embedded_keys_match_laws_places(self):
        # The set, not the order: the picker sorts by display name, so the
        # embedded list keeps the CLI's order only as its source record.
        self.assertEqual(set(embedded_keys()), set(laws.PLACES),
                         'Places.swift does not match laws.PLACES: regenerate it from the CLI source')
        self.assertEqual(len(embedded_keys()), len(laws.PLACES), 'duplicate keys embedded')

    def test_embedded_names_match_laws_places(self):
        text = PLACES_SWIFT.read_text(encoding='utf-8')
        start = text.index('static let names')
        end = text.index('\n    ]', start)
        embedded = dict(re.findall(r'"([a-z_]+)": "([^"]+)"', text[start:end]))
        self.assertEqual(embedded, {key: name for key, (name, _) in laws.PLACES.items()})


if __name__ == '__main__':
    unittest.main()
