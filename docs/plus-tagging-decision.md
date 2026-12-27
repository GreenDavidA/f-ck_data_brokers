# The `+`-tagging decision: built, researched, dropped

This branch once carried a feature that tagged every broker's letter with the person's own `+`
address — `avery+spokeo@example.com` — so that an address a broker leaks or sells names the
broker that leaked it. It lived in commits `aef5a4d` and `a1cbf55` (`tagging on|off` command,
menu item, `person.for_broker` tagging, inbound recognition of tagged variants, `tests/test_plus_tagging.py`,
and a Mac app screen). It is now removed, and this note records why, so the question is not
relitigated from scratch if it comes up again.

## Why it was dropped

The chosen mailbox is free iCloud, and the research says iCloud cannot carry the tag on the
sending side:

- **SEC Consult (Oct 2026)** documented Apple's actual check: iCloud SMTP verifies the `From`
  header belongs to the logged-in user; an address that is not "one of your addresses" is
  refused with Apple's bespoke error `5.7.0 From address is not one of your addresses`. A
  registered iCloud *alias* counts as yours; an unregistered `+` tag is not.
- **Gadget Hacks** (hands-on iCloud subaddressing guide): "You won't be able to send emails via
  your plus addresses … since they're only for emails sent to you."
- **Industry pattern**: Microsoft's Exchange Online docs state plus addresses are receive-only —
  "users cannot send from plus addresses." Apple's behaviour matches the pattern.
- The **receiving** half is disputed too (sources conflict on whether iCloud delivers *to*
  `you+tag@icloud.com`), which matters because broker replies would route to a tagged address.

The tool's wire detail made it worse, not better: `outbound.ready_message` puts the tagged
address in the `From` header, and `smtplib.send_message` derives the envelope sender from it —
so both `MAIL FROM` and `From` carried the tag, and Apple's check targets the header.

A probe (`tools/probe_icloud_tagging.py`, also removed with the feature) was written to settle it
against the real account rather than the web: three tiny messages to one's own address — a
plain-`From` control, a tagged-`From` message, and one addressed *to* the tag — followed by an
IMAP search for the third. Its three-message design is recorded here in case the feature is ever
revived and the question must be re-asked.

## What remains for naming the leaker

The upstream features for the same goal are untouched and unaffected:

- **`alias_domain` (catch-all)** — with a domain you own, each broker gets an address of its own
  (`spokeo@optout.example.com`), reply-only, with the plain address still listed for lookup.
  This is the closest equivalent and works on any SMTP mailbox, iCloud included.
- **SimpleLogin** — paid, already integrated through `setup --simplelogin`.

## What would have to be true to revive it

A probe against the configured mailbox showing the tagged `From` **accepted** by the SMTP server
(and ideally the tagged `To` **delivered**). Absent that, the Reply-To variant (From stays plain,
the tag rides in `Reply-To`) was the fallback considered — but it only helps brokers that record
Reply-To, and on iCloud the receiving half is itself in doubt, so it was not worth carrying
unverified. If revived, expect to re-add: the `tagging` command and dispatch in `cli.py`,
`do_tagging` in `commands.py`, the `plus_tag` carry-through and `for_broker` branch in
`person.py`, tagged-variant recognition in `inbound.yours`, the menu item, and a screen in the Mac
app — plus a pin in `tests/test_macos_screens.py` if any prompt order is involved.
