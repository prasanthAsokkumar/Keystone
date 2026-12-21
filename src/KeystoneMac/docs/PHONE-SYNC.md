# Phone sync

How a phone and the Mac talk (S-072). The Mac is the only place the data lives; a phone holds a copy of what its person
may see, and a list of what was done on it. `KeystoneKit/PhoneLink.swift`, `PhoneData.swift` and `PhoneConnection.swift`
are the reference; the tests are in `PhoneTests.swift`. Everything is standard, so an app on any system can speak it.

## Finding the Mac

The Mac offers the Bonjour service `_keystone._tcp` under a random name (`Keystone-xxxxxx`, kept for good) while Keystone
is open and a phone is paired or being paired. The phone looks for that name and opens a TCP connection.

## Frames

A frame is a 4-byte big-endian length, then that many bytes. First frame of each side: at most 1 KB. Later: at most 64 MB.

1. Each side sends a **hello** in the clear, JSON: `{"version":1,"phone":"<UUID>","key":"<base64>"}`. `phone` is the phone's
   id, left out to pair (and by the Mac). `key` is a fresh P-256 public key, X9.63 uncompressed (65 bytes).
2. Both compute the ECDH shared secret, then HKDF-SHA256 with
   - salt: the 32-byte secret both already have (the pairing code's, or this phone's key),
   - info: `keystone-phone-1` + SHA-256(phone's hello frame) + SHA-256(Mac's hello frame), the hellos exactly as sent,
   - 64 bytes out: the first 32 seal what the phone sends, the last 32 what the Mac sends.
3. Every later frame is AES-256-GCM: ciphertext, then the 16-byte tag. Nonce: four zero bytes and the message's number in
   that direction, from 0, as 8 bytes big-endian. No additional data.

A wrong secret shows at the first sealed frame: it doesn't open, and the connection is closed. A phone must **not** delete
anything because of a closed connection; only the sealed reply `removed` proves that the Mac said so.

## Pairing code

`keystone1:<service name>:<32-byte secret, base64url without =>`, as a QR code or copied text. Good once, for 5 minutes.

## Messages

JSON inside the sealed frames: the phone asks, the Mac answers. Missing means nil; binary is base64; moments are ISO 8601;
amounts are JSON numbers; a day is `{"year":2026,"month":12,"day":16}`.

| Ask (`kind`) | With | Answer |
| --- | --- | --- |
| `pair` | `name`: the phone's name | `phone` (its id), `key` (its secret from now on), `snapshot` |
| `sync` | `changes`: what was done since | `done` (ids dealt with), `snapshot` |
| `file` | `document`: an id from the snapshot | `file`, `fileName` |

`problem` in an answer: `removed` (delete everything on the phone), `notFound`, `tooLarge`, `failed`.

**Changes** have a random `id`; the Mac applies each id once, so a phone sends a change again until its id is in `done`.

| `kind` | Uses |
| --- | --- |
| `expense` | `title`, `amount`, `category`, `day`, `person` (admins only) |
| `task` | `title`, `day` (due), `person` (admins only) |
| `taskDone` | `target`, `day` |
| `billPaid` | `target`, `day`, `due`: the due day that was shown, so an instalment isn't ticked twice |
| `scan` | `file` (PDF or picture), `fileName`; it lands in the Mac's Inbox |
| `appointment` | `title`, `place`, `notes`, `remind` (minutes before, on the Mac), `person` (admins only); timed: `start`, `end`; all day: `isAllDay`, `day`, `lastDay` |
| `appointmentChanged` | `target`, and the whole appointment as above: what is missing is emptied |
| `appointmentDeleted` | `target` |
| `shopping` | `title`, `category` (a `ShoppingGroup`; without one the name decides), `amount` (about what it costs), `notes`. Already on the list, it stays there once |
| `shoppingChanged` | `target`, and the whole item as above: what is missing is emptied |
| `shoppingBought` | `target`, `day`; without a day it is back on the list |
| `shoppingDeleted` | `target` |

A `target` is an id from the snapshot, or the id of the change that added the thing, if the phone hasn't heard the Mac's id yet.
Send the appointment kinds only when the snapshot says `takesAppointments`: an older Mac can't read them.
An all-day appointment carries `firstDay` and `lastDay`; use those, since its `start` and `end` are midnights where the Mac is.
Send the shopping kinds only when the snapshot has `shopping`: an older Mac can't read them. The list is the one thing every phone
gets whole, whoever it belongs to: everything still to buy, and what was bought in the last 14 days.

Send scans one per request: a frame holds 64 MB, and base64 adds a third.

## What each side must keep to

- The Mac decides what a phone gets and may change, from the role of its person at that moment, never from what the phone says.
- The phone keeps its secret in the system's key store, its files encrypted and out of backups, and asks for the owner
  (Face ID, fingerprint or passcode) before it shows anything.
- A new field must be optional, and unknown ones ignored. Anything else raises `version`; the two sides must match.
