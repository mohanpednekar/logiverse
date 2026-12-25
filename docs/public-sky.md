# Shared skies

`SkySharing` (iOS) publishes a player's `PublicSky` (reward days only, no name) when they turn on
*Share my sky* under Friends, and reads friends' skies. It uses the **public** database of
`iCloud.com.mohanpednekar.logiverse.canonical-internal`, so only internal builds have it.

## Schema

Record type `PlayerSkyV1`, default zone, record name `sky-<gamePlayerID>`:

| Field | Type |
| --- | --- |
| `sky` | Bytes (JSON of `PublicSky`) |

Security: the public database defaults (world read, signed-in create, creator write). No indexes:
records are only fetched by name.

TestFlight uses the **Production** environment, which never creates record types by itself. In
[CloudKit Console](https://icloud.developer.apple.com/): pick the container, open *Schema* in the
Development environment, add the record type and field above, then *Deploy Schema Changes* and
check that the list holds only this change.

## Limits

- A player could create a record under another player's name before they first share; CloudKit
  has no server code here to prevent it. A shared record is checked before it's shown
  (`PublicSky(shared:)`).
- A release outside internal TestFlight needs its own container, the App Store privacy answers and
  an app privacy policy that mentions this.
