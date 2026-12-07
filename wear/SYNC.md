# IQRA phone ⇄ watch sync

The phone app (Flutter, `com.devsinntechnologies.iqraquran`) and the watch app
(`wear/`, same application id, same signing key) share state through the
Wearable Data Layer (Google Play services, over Bluetooth or Wi-Fi). Both apps
must have the same package name and be signed with the same key, or the Data
Layer won't connect them.

## Data items

Each side writes its own data item at the path; listeners get changes from
both, and ignore items whose URI host is their own node id. Every item is a
`DataMap` with two keys:

- `json` — `String`, the payload below
- `updatedAt` — `Long`, epoch milliseconds when the user made the change

Items are put with `setUrgent()`.

| Path | Direction | Payload (`json`) |
|---|---|---|
| `/iqra/settings` | phone → watch | `{"translation":"irfan"\|"hind","madhab":"hanafi"\|"shafi","calcMethod":"karachi"\|"mwl"\|"isna"\|"egypt"\|"makkah"\|"dubai"\|"turkey"\|"tehran"\|"singapore","hijriOffset":-1,"primary":"#227C9E"}` |
| `/iqra/location` | phone → watch | `{"lat":31.52,"lng":74.35,"place":"Lahore, Pakistan","country":"Pakistan"}` |
| `/iqra/tasbeeh` | both ways | `{"no":"3","arabic":"سُبْحَانَ اللَّهِ","transliteration":"Subhan Allah","urdu":"…","count":33,"day":"2026-11-08","resetAt":0}` |
| `/iqra/lastRead` | both ways | `{"surah":36,"ayah":12,"name":"Yasin","type":"surah"}` |
| `/iqra/dailyAyah` | phone → watch | `{"days":[{"date":"2026-11-08","surah":94,"ayah":5}, …]}` — the same verses the phone's Daily Ayah notifications use, for the next 7 days |

### Merging

- `settings`, `location`, `dailyAyah`: the phone is the source; the watch takes the latest.
- `lastRead`: the newer `updatedAt` wins.
- `tasbeeh`:
  - Same dhikr (`no`, or `arabic` for custom ones) and same `day`:
    - If one side has the newer `resetAt`, that side's count wins (a reset beats older counting).
    - Otherwise take the **larger** count, so taps made on either device while they were apart aren't lost.
  - Otherwise the newer `updatedAt` wins (switching dhikr, or a new day).

## Messages

| Path | Direction | Data | Meaning |
|---|---|---|---|
| `/iqra/request-sync` | watch → phone | empty | Phone republishes every item it owns (sent when the watch app starts and has no data yet). |
| `/iqra/open-ayah` | watch → phone | `"36:12"` UTF-8 | Open this verse in the phone app's reader. |

## Phone storage the sync reads and writes

Flutter `shared_preferences` keys (stored natively in `FlutterSharedPreferences` with a `flutter.` prefix):

- `tasbeeh_count` (int), `selected_tasbeeh` (JSON with keys `No`, `Arabic`, `Transliteration`, `English Meaning`, `Urdu Meaning`)
- `lastRead` (JSON `{type, id, name, count, scrollOffset?, lastReadAyat?}`)
- `selectedTranslation`, `madhab`, `calc_method`, `hijri_offset`, `last_lat`, `last_lng`, `last_country`, `theme` (JSON with `primary`)

When the phone app isn't running, its `WearableListenerService` applies watch changes directly to these keys, so the app shows them the next time it opens.
