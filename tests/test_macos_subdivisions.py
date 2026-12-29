"""The region prefills (Subdivisions.swift) exist only where a closed set exists:
coverage.STATES for the US, and the province check in coverage.resolve for Canada.
This pins the US list to coverage.STATES (display form), so an upstream change fails loudly
instead of silently offering a state the tool will not recognise. Canada, Japan and
Australia have no canonical list in the CLI, so their standard sets are pinned here."""

import re
import unittest
from pathlib import Path

from fuck_data_brokers import coverage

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

    def test_japan_list_is_the_47_prefectures(self):
        self.assertEqual(embedded('japan'), [
            'Aichi', 'Akita', 'Aomori', 'Chiba', 'Ehime', 'Fukui', 'Fukuoka',
            'Fukushima', 'Gifu', 'Gunma', 'Hiroshima', 'Hokkaido', 'Hyogo',
            'Ibaraki', 'Ishikawa', 'Iwate', 'Kagawa', 'Kagoshima', 'Kanagawa',
            'Kochi', 'Kumamoto', 'Kyoto', 'Mie', 'Miyagi', 'Miyazaki', 'Nagano',
            'Nagasaki', 'Nara', 'Niigata', 'Oita', 'Okayama', 'Okinawa', 'Osaka',
            'Saga', 'Saitama', 'Shiga', 'Shimane', 'Shizuoka', 'Tochigi',
            'Tokushima', 'Tokyo', 'Tottori', 'Toyama', 'Wakayama', 'Yamagata',
            'Yamaguchi', 'Yamanashi'])

    def test_australia_list_is_the_states_and_territories(self):
        self.assertEqual(embedded('australia'), [
            'Australian Capital Territory', 'New South Wales', 'Northern Territory',
            'Queensland', 'South Australia', 'Tasmania', 'Victoria',
            'Western Australia'])

    def test_canada_list_is_the_standard_thirteen(self):
        self.assertEqual(embedded('canada'), [
            'Alberta', 'British Columbia', 'Manitoba', 'New Brunswick',
            'Newfoundland and Labrador', 'Northwest Territories', 'Nova Scotia',
            'Nunavut', 'Ontario', 'Prince Edward Island', 'Quebec', 'Saskatchewan',
            'Yukon'])


if __name__ == '__main__':
    unittest.main()
