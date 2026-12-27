"""+ tagging: every letter leaves from the person's own address tagged with the broker's name, while the letter
still gives brokers the plain address to find them by."""

import io
import contextlib
from unittest import mock

from fuck_data_brokers import commands, errors, inbound, person, roster, storage, tracker

from .support import FdbCase, REGISTRY


class PlusTaggingTests(FdbCase):
    def tagged(self, place='california'):
        self.person(place)
        self.state['profile']['plus_tag'] = True
        return self.state['profile']

    def test_the_sender_is_tagged_and_the_letter_gives_brokers_the_plain_address(self):
        profile = self.tagged()
        mine = person.for_broker(profile, {'name': 'Example Broker 1, Inc.'})
        self.assertEqual(mine['email'], 'avery+example-broker-1@example.com', 'the tag names the broker, without company suffixes')
        self.assertEqual(mine['plus_base'], 'avery@example.com')
        self.assertEqual(person.lookup_emails(mine), ['avery@example.com'], 'a broker searches with the plain address; a tag it cannot match finds nothing')
        self.assertNotIn('reply_only', mine, 'the plain address is one brokers may already hold, so this is not a reply-only mailbox')

    def test_lookup_still_offers_the_other_addresses_brokers_may_hold(self):
        profile = self.tagged()
        profile['email2'] = 'avery2@example.com, avery3@example.com'
        mine = person.for_broker(profile, {'name': 'Spokeo'})
        self.assertEqual(person.lookup_emails(mine), ['avery@example.com', 'avery2@example.com', 'avery3@example.com'])
        self.assertEqual(mine['email'], 'avery+spokeo@example.com')

    def test_a_tag_is_never_added_twice_and_a_plain_profile_is_never_tagged(self):
        profile = self.tagged()
        profile['email'] = 'avery+old@example.com'
        self.assertIs(person.for_broker(profile, {'name': 'Spokeo'}), profile, 'an address already carrying a tag is left alone')
        profile['email'] = 'avery@example.com'
        del profile['plus_tag']
        self.assertIs(person.for_broker(profile, {'name': 'Spokeo'}), profile, 'tagging off: the profile goes out as it is')

    def test_the_catch_all_domain_wins_and_says_so(self):
        self.person()
        self.state['profile']['alias_domain'] = 'optout.example.com'
        self.state['profile']['plus_tag'] = True
        mine = person.for_broker(self.state['profile'], {'name': 'Spokeo'})
        self.assertEqual(mine['email'], 'spokeo@optout.example.com', 'a per-broker address on the person\'s own domain is the stronger trace')
        with contextlib.redirect_stdout(io.StringIO()) as shown:
            commands.do_tagging(self.state, 'on')
        self.assertIn('catch-all domain', shown.getvalue())
        self.assertTrue(self.state['profile']['plus_tag'], 'the setting is left as the person had it')

    def test_the_switch_is_saved_and_survives_a_new_setup(self):
        self.tagged()
        commands.do_tagging(self.state, 'on')
        storage.save(self.state)
        self.assertTrue(storage.load()['profile']['plus_tag'])
        person.set_profile(self.state, 'Avery Exampleton', 'avery@example.com', 'Sampleville', 'CA', 'USA', 'california')  # a re-run of setup
        self.assertTrue(self.state['profile'].get('plus_tag'), 'tagging survives setup, as the language does')
        commands.do_tagging(self.state, 'off')
        self.assertFalse(self.state['profile']['plus_tag'])
        with self.assertRaises(errors.Oops):
            commands.do_tagging(self.state, 'maybe')

    def test_mail_you_sent_from_a_tagged_address_is_still_yours(self):
        profile = {'email': 'avery@example.com'}
        mine = {'avery@example.com'}
        self.assertTrue(inbound.yours(profile, mine, 'avery+spokeo@example.com'), 'a copy or bounce from the tag is yours')
        self.assertTrue(inbound.yours(profile, mine, 'avery@example.com'))
        self.assertFalse(inbound.yours(profile, mine, 'someone+spokeo@example.com'), 'another person\'s tag is not yours')
        self.assertFalse(inbound.yours(profile, mine, 'avery@elsewhere.example'))

    def test_letters_go_out_from_the_tagged_address_and_come_back_to_the_plain_one(self):
        person.set_profile(self.state, 'Avery Exampleton', 'avery@example.com', 'Sampleville', 'CA', 'USA', 'california')
        roster.import_registry(self.state, REGISTRY)
        self.state['profile']['plus_tag'] = True
        tracker.accept_letters_warning(self.state)
        letter = tracker.prepare(self.state, 1)[0]
        self.assertIn('avery@example.com', letter['body'], 'the letter gives the broker the plain address to find you by')
        self.assertNotIn('avery+', letter['body'], 'the tag is for the headers, not for the broker to search with')
        seen, server, no_wait = self.mail_server()
        with server, no_wait, mock.patch.dict('os.environ', {'FDB_SMTP_HOST': 'smtp.example-host.com'}):
            tracker.send_all(self.state, 1, 'app-password-for-test')
        message = seen['messages'][0]
        self.assertEqual(message['From'], 'avery+example-broker-1@example.com')
        self.assertEqual(message['Bcc'], 'avery@example.com', 'a copy of what you sent comes back to the plain address')
        self.assertIn('avery@example.com', message.get_content(), 'the broker was given the plain address in the letter')
