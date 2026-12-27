"""The Mac's own schedule: a LaunchAgent written, loaded through launchctl, read back and taken down. The tests never
touch the real ~/Library or run launchctl; the agent folder is a temporary one and launchctl is a stand-in."""

import plistlib
import sys
from pathlib import Path
from unittest import mock

from fuck_data_brokers import errors, schedule, storage

from .support import FdbCase


class ScheduleTests(FdbCase):
    def setUp(self):
        super().setUp()
        self.agents = Path(self.folder.name, 'LaunchAgents')
        folder = mock.patch.object(schedule, 'agent_folder', lambda: self.agents)
        folder.start()
        self.addCleanup(folder.stop)
        self.calls = []

        def stand_in(*arguments, check=False):
            self.calls.append((arguments, check))
            return mock.Mock(returncode=0, stdout='state = running\n\ts.last exit code = 0\n\truns = 3\n', stderr='')

        ctl = mock.patch.object(schedule, 'launchctl', stand_in)
        ctl.start()
        self.addCleanup(ctl.stop)

    def test_the_agent_runs_auto_with_what_was_asked_and_logs_beside_the_records(self):
        plist = schedule.build_plist(['--limit', '20', '--send', '--inbox'], '07:30')
        self.assertEqual(plist['Label'], schedule.LABEL)
        self.assertEqual(plist['ProgramArguments'][0], sys.executable, 'the Python running this now, so a virtualenv keeps working')
        self.assertEqual(plist['ProgramArguments'][2:], ['auto', '--limit', '20', '--send', '--inbox'])
        self.assertEqual(plist['StartCalendarInterval'], {'Hour': 7, 'Minute': 30})
        self.assertNotIn('StartInterval', plist, 'daily, not every N hours')
        self.assertFalse(plist['RunAtLoad'], 'a login does not fire a run')
        self.assertEqual(plist['StandardOutPath'], str(storage.home() / 'auto.log'), 'the words of a run are kept beside the records')
        self.assertEqual(plist['StandardErrorPath'], plist['StandardOutPath'])

    def test_every_n_hours_replaces_the_daily_time(self):
        plist = schedule.build_plist(['--limit', '5'], every_hours=6)
        self.assertEqual(plist['StartInterval'], 6 * 3600)
        self.assertNotIn('StartCalendarInterval', plist)

    def test_a_time_that_is_not_a_time_is_refused_before_anything_is_written(self):
        for value in ('9', '25:00', '09:60', '', 'noon'):
            with self.assertRaises(errors.Oops):
                schedule.parse_at(value)
        self.assertEqual(schedule.parse_at('9:05'), (9, 5))
        with self.assertRaises(errors.Oops):
            schedule.install(['--limit', '20'], '25:00')
        self.assertFalse(schedule.agent_path().exists(), 'nothing was written')

    def test_install_writes_the_agent_and_hands_it_to_launchd(self):
        with mock.patch.object(schedule.sys, 'platform', 'darwin'):
            path = schedule.install(['--limit', '20', '--send'], '09:00')
        self.assertEqual(path, self.agents / (schedule.LABEL + '.plist'))
        self.assertTrue(path.is_file())
        plist = plistlib.loads(path.read_bytes())
        self.assertEqual(plist['StartCalendarInterval'], {'Hour': 9, 'Minute': 0})
        self.assertEqual([call[0][0] for call in self.calls], ['bootout', 'bootstrap'], 'an old copy gives way, then the new one is loaded')
        self.assertIn(str(path), self.calls[-1][0])

    def test_remove_takes_it_down_and_leaves_nothing_behind(self):
        with mock.patch.object(schedule.sys, 'platform', 'darwin'):
            schedule.install(['--limit', '20'])
            schedule.remove()
        self.assertFalse(schedule.agent_path().exists())
        self.assertEqual([call[0][0] for call in self.calls], ['bootout', 'bootstrap', 'bootout'])

    def test_run_now_needs_the_schedule_first(self):
        with self.assertRaises(errors.Oops) as caught:
            schedule.run_now()
        self.assertIn('schedule install', str(caught.exception))
        with mock.patch.object(schedule.sys, 'platform', 'darwin'):
            schedule.install(['--limit', '20'])
            schedule.run_now()
        self.assertEqual(self.calls[-1][0][0], 'kickstart')

    def test_a_machine_that_is_not_a_mac_is_told_what_to_do_instead(self):
        with mock.patch.object(schedule.sys, 'platform', 'linux'):
            with self.assertRaises(errors.Oops) as caught:
                schedule.install(['--limit', '20'])
        self.assertIn('crontab', str(caught.exception))

    def test_status_says_nothing_is_there_until_there_is(self):
        self.assertIn('schedule install', '\n'.join(schedule.status()))
        with mock.patch.object(schedule.sys, 'platform', 'darwin'):
            schedule.install(['--limit', '20', '--send'], '06:15')
        shown = '\n'.join(schedule.status())
        self.assertIn('daily at 06:15', shown)
        self.assertIn('auto --limit 20 --send', shown)
        self.assertIn('state: running', shown)

    def test_a_schedule_whose_file_cannot_be_read_is_said_plainly(self):
        self.agents.mkdir(parents=True)
        schedule.agent_path().write_bytes(b'not a plist')
        shown = '\n'.join(schedule.status())
        self.assertIn('cannot be read', shown)
