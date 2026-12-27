"""Put "auto" on the Mac's own schedule: a LaunchAgent that launchd runs at a set time every day, or every N hours.
It survives reboots and logins, runs as you, and can reach the passwords setup --remember saved in the Keychain."""

import os
import plistlib
import re
import subprocess
import sys
from pathlib import Path

from . import errors, storage

LABEL = 'dev.databrokers.fdb-auto'
AT_HELP = 'a time of day as HH:MM in 24-hour time, such as 09:00'


def agent_folder():
    return Path.home() / 'Library' / 'LaunchAgents'


def agent_path():
    return agent_folder() / (LABEL + '.plist')


def log_path():
    return storage.home() / 'auto.log'


def parse_at(value):
    found = re.fullmatch(r'([01]?\d|2[0-3]):([0-5]\d)', str(value or '').strip())
    if not found:
        raise errors.Oops('Give the time as HH:MM in 24-hour time, such as 09:00. ' + AT_HELP + '.')
    return int(found.group(1)), int(found.group(2))


def program():
    """How to run the tool from a schedule: the launcher beside this package when there is one (a checkout), and the
    installed package otherwise. The Python is the one running this now, so a virtualenv keeps working."""
    launcher = Path(__file__).resolve().parents[2] / 'fuck_data_brokers.py'
    if launcher.is_file():
        return [sys.executable, str(launcher)]
    return [sys.executable, '-m', 'fuck_data_brokers']


def build_plist(extra, at='09:00', every_hours=0):
    """The LaunchAgent as launchd reads it. Output goes to auto.log beside your records, never to nowhere."""
    plist = {'Label': LABEL, 'ProgramArguments': program() + ['auto'] + list(extra), 'RunAtLoad': False,
             'StandardOutPath': str(log_path()), 'StandardErrorPath': str(log_path()),
             'ProcessType': 'Background'}
    if every_hours:
        plist['StartInterval'] = every_hours * 3600
    else:
        hour, minute = parse_at(at)
        plist['StartCalendarInterval'] = {'Hour': hour, 'Minute': minute}
    return plist


def launchctl(*arguments, check=False):
    done = subprocess.run(['launchctl', *arguments], capture_output=True, text=True)
    if check and done.returncode:
        raise errors.Oops('launchctl said: ' + ((done.stderr or done.stdout).strip() or 'nothing') + ' Running "schedule status" may show more.')
    return done


def installed():
    return agent_path().is_file()


def install(extra, at='09:00', every_hours=0):
    if sys.platform != 'darwin':
        raise errors.Oops('The schedule is for macOS, which runs it with launchd. On Linux, add "auto ' + ' '.join(extra)
                          + '" to your crontab; on Windows, create a weekly task in Task Scheduler.')
    if every_hours and not 1 <= every_hours <= 24 * 30:
        raise errors.Oops('Give --every as a whole number of hours between 1 and 720.')
    if not every_hours:
        parse_at(at)  # said now, before anything is written
    folder = agent_folder()
    folder.mkdir(parents=True, exist_ok=True)
    path = agent_path()
    with storage.private_output(path) as out:
        out.write(plistlib.dumps(build_plist(extra, at, every_hours)))
    gui = 'gui/' + str(os.getuid())
    launchctl('bootout', gui + '/' + LABEL)  # an old copy, if loaded, gives way to the new one
    launchctl('bootstrap', gui, str(path), check=True)
    return path


def remove():
    if sys.platform != 'darwin':
        raise errors.Oops('The schedule is for macOS. On Linux, remove the crontab line; on Windows, delete the task.')
    launchctl('bootout', 'gui/' + str(os.getuid()) + '/' + LABEL)  # not loaded: nothing to take down
    agent_path().unlink(missing_ok=True)


def run_now():
    if sys.platform != 'darwin':
        raise errors.Oops('The schedule is for macOS.')
    if not installed():
        raise errors.Oops('Nothing is scheduled yet. Run "schedule install" first.')
    launchctl('kickstart', '--k', 'gui/' + str(os.getuid()) + '/' + LABEL, check=True)


def status():
    """Whether the agent is there and what it does, whether launchd has it loaded, and the last words of the log."""
    lines = []
    if not installed():
        lines.append('Nothing is scheduled. Run "schedule install" to put "auto --send --inbox" on the Mac\'s own schedule.')
        return lines
    try:
        plist = plistlib.loads(agent_path().read_bytes())
        lines.append('The schedule is installed at ' + str(agent_path()) + '. It runs: ' + ' '.join(plist.get('ProgramArguments', [])[2:]))
        if plist.get('StartInterval'):
            lines.append('  every ' + str(plist['StartInterval'] // 3600) + ' hour(s)')
        else:
            calendar = plist.get('StartCalendarInterval') or {}
            lines.append('  daily at ' + '%02d:%02d' % (calendar.get('Hour', 0), calendar.get('Minute', 0)))
    except (OSError, ValueError):  # plistlib.InvalidFileException is a ValueError
        lines.append('The schedule is installed at ' + str(agent_path()) + ', but it cannot be read. Run "schedule install" again.')
    done = launchctl('print', 'gui/' + str(os.getuid()) + '/' + LABEL)
    if done.returncode:
        lines.append('launchd does not have it loaded right now. Run "schedule install" again to load it.')
    else:
        for key in ('state', 'last exit code', 'runs'):
            found = re.search(r'\b' + re.escape(key) + r'\s*=\s*(.+)', done.stdout)
            if found:
                lines.append('  ' + key + ': ' + found.group(1).strip())
    log = log_path()
    if log.is_file():
        tail = [line for line in log.read_text(encoding='utf-8', errors='replace').splitlines() if line.strip()][-5:]
        lines.append('The last words of ' + str(log) + ':')
        lines += ['  ' + line for line in tail]
    else:
        lines.append('No run has written to ' + str(log) + ' yet.')
    return lines
