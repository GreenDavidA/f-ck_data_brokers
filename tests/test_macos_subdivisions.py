"""The region prefills (Subdivisions.swift) exist only where the CLI validates the answer
later: coverage.STATES for the US, and the province check in coverage.resolve for Canada.
This pins the US list to coverage.STATES (display form), so an upstream change fails loudly
instead of silently offering a state the tool will not recognise. Canada has no canonical
list in the CLI, so its thirteen are pinned here as the standard set."""

import re
import unittest
from pathlib import Path

from fuck_data_brokers import coverage, regions

ROOT = Path(__file__).resolve().parent.parent
SUBDIVISIONS_SWIFT = ROOT / 'macos' / 'Sources' / 'FDBApp' / 'Subdivisions.swift'


def embedded(name):
    text = SUBDIVISIONS_SWIFT.read_text(encoding='utf-8')
    start = text.index(f'static let {name}')
    start = text.index('= [', start) + 3  # past the type's own bracket
    end = text.index(']', start)
    return re.findall(r'"([^"]+)"', text[start:end])


class SubdivisionsTests(unittest.TestCase):
    def test_us_list_matches_coverage_states(self):
        embedded_names = {name.lower().replace(' ', '_') for name in embedded('us')}
        self.assertEqual(embedded_names, set(coverage.STATES.values()),
                         'Subdivisions.swift US list does not match coverage.STATES')

    def test_china_list_matches_regions_places(self):
        embedded_names = {name.lower().replace(' ', '_') for name in embedded('china')}
        self.assertEqual(embedded_names, set(regions.COUNTRIES),
                         'Subdivisions.swift China list does not match regions.COUNTRIES')

    def test_canada_list_is_the_standard_thirteen(self):
        self.assertEqual(embedded('canada'), [
            'Alberta', 'British Columbia', 'Manitoba', 'New Brunswick',
            'Newfoundland and Labrador', 'Northwest Territories', 'Nova Scotia',
            'Nunavut', 'Ontario', 'Prince Edward Island', 'Quebec', 'Saskatchewan',
            'Yukon'])


if __name__ == '__main__':
    unittest.main()
