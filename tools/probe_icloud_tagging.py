#!/usr/bin/env python3
"""One-time probe: does Apple's iCloud mail accept a +-tagged From header, and does iCloud deliver
TO a +-tagged address? Apple documents neither, and the web disagrees with itself, so this asks
the servers directly — three tiny messages to your own address, nothing recorded in state.json.

Run it after `setup --mail smtp --remember` (the password comes from the same Keychain entry the
tool uses). It reads the probe's answers off the wire:

    python3 tools/probe_icloud_tagging.py

What each message tests:
    1. control     — plain From: must be accepted, or nothing else here means anything.
    2. tagged From — the address the tool would send from with tagging on, envelope and header.
                     Apple is known to check the From against "your addresses"; a naive spoof
                     gets "5.7.0 From address is not one of your addresses". This asks whether a
                     + tag counts as yours.
    3. tagged To   — mail addressed to your + tag: whether iCloud delivers subaddresses at all
                     (sources conflict), and whether broker replies to a tagged address would
                     ever reach you.
Then it looks for message 3 in your inbox over IMAP, best effort."""

import imaplib
import smtplib
import sys
import time
from email.message import EmailMessage
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / 'src'))

from fuck_data_brokers import cloudmail, errors, mailsettings, person, storage  # noqa: E402

TAG = 'fdbprobe'  # no spaces, so the IMAP search needs no quoting


def message(sender, to, subject):
    msg = EmailMessage()
    msg['From'], msg['To'], msg['Subject'] = sender, to, subject
    msg.set_content('Probe from the f-ck_data_brokers tagging check. Safe to delete.')
    return msg


def describe(problem):
    code = getattr(problem, 'smtp_code', '?')
    words = getattr(problem, 'smtp_error', problem)
    if isinstance(words, bytes):
        words = words.decode('utf-8', 'replace')
    return '{} {}'.format(code, str(words).strip())


def send_one(server, label, sender, to, subject):
    try:
        server.send_message(message(sender, to, subject))
        return label + ': ACCEPTED'
    except smtplib.SMTPSenderRefused as problem:
        return label + ': REFUSED at MAIL FROM — ' + describe(problem)
    except smtplib.SMTPRecipientsRefused as problem:
        return label + ': REFUSED at RCPT TO — ' + describe(next(iter(problem.recipients.values()), None))
    except smtplib.SMTPResponseException as problem:
        return label + ': REFUSED — ' + describe(problem)


def delivered(imap_options, password, subject, tries=4):
    """Best effort: look for the probe in the inbox. Delivery can lag, so ask a few times."""
    for attempt in range(tries):
        time.sleep(5 if attempt else 2)
        try:
            secure = imap_options.get('implicit', imap_options.get('security') == 'ssl')
            connection = imaplib.IMAP4_SSL(imap_options['host'], imap_options['port']) if secure \
                else imaplib.IMAP4(imap_options['host'], imap_options['port'])
            with connection:
                try:
                    connection.starttls()
                except (imaplib.IMAP4.error, AttributeError):
                    pass  # already secure, or the server said no; the login below will tell
                connection.login(imap_options['user'], password)
                connection.select('INBOX', readonly=True)
                found, data = connection.search(None, 'SUBJECT', subject)
                if found == 'OK' and data and data[0]:
                    return True
        except (imaplib.IMAP4.error, OSError):
            pass  # the IMAP side is a bonus; a failure here says nothing about the SMTP answers
    return False


def main():
    state = storage.load()
    try:
        profile = person.need_profile(state)
    except errors.Oops:
        print('No profile yet: run setup first.')
        return 1
    settings = mailsettings.load(profile)
    if settings.get('transport') in cloudmail.PROVIDERS:
        print('This probe is for SMTP mail settings (setup --mail smtp). OAuth providers sign in through a browser; their servers answer the same questions if you send yourself three test messages.')
        return 1
    plain = profile['email']
    local, domain = plain.split('@', 1)
    tagged = local + '+' + TAG + '@' + domain
    options = mailsettings.endpoint(profile, 'SMTP')
    password = mailsettings.password(profile, 'SMTP', options)
    if not password:
        print('No password to try: run setup --mail smtp --remember, or set FDB_SMTP_PASS for this run.')
        return 1

    print('Plain address:  ' + plain)
    print('Tagged address: ' + tagged)
    print('Server:         ' + options['host'] + ':' + str(options['port']))
    answers = []
    with smtplib.SMTP_SSL(options['host'], options['port'], timeout=60) if options.get('implicit') \
            else smtplib.SMTP(options['host'], options['port'], timeout=60) as server:
        if not options.get('implicit'):
            server.starttls(context=mailsettings.context(options))
        server.login(options['user'], password)
        answers.append(send_one(server, '1. control (plain From)', plain, plain, 'fdbprobe-control'))
        answers.append(send_one(server, '2. tagged From', tagged, plain, 'fdbprobe-taggedfrom'))
        answers.append(send_one(server, '3. tagged To', plain, tagged, 'fdbprobe-taggedto'))
    for answer in answers:
        print('  ' + answer)

    if answers[2].endswith('ACCEPTED'):
        print('Checking your inbox for the tagged-To probe over IMAP...')
        arrived = None
        try:
            imap_options = mailsettings.endpoint(profile, 'IMAP')
            imap_password = mailsettings.password(profile, 'IMAP', imap_options) or password
            arrived = delivered(imap_options, imap_password, 'fdbprobe-taggedto')
        except errors.Oops as problem:
            print('  (IMAP check skipped: ' + str(problem) + ')')
        if arrived is not None:
            print('  tagged To delivery: ' + ('ARRIVED — iCloud delivers subaddresses' if arrived
                                             else 'not seen in the inbox after 20 seconds — check spam, or it does not deliver'))

    print()
    print('Reading the answers:')
    print('  2 accepted            → tagging works as built: letters leave from you+broker@ and replies come back to it.')
    print('  2 refused, 3 arrived  → switch tagging to Reply-To (a small change in the tool): From stays plain,')
    print('                          the tag rides in Reply-To, and replies still come back to you.')
    print('  3 refused or missing  → iCloud cannot carry the tag at all: leave tagging off on this mailbox,')
    print('                          or use a catch-all domain of your own (setup, alias_domain) or SimpleLogin.')
    print('  1 refused             → the mailbox setup itself is wrong; fix that before anything else.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
