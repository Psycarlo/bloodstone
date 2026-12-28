![Bloodstone banner](assets/banner.png)

<div align="center">
<h1>Bloodstone</h1>
<p>Nostr relay for teams, private or public, written in Blood</p>
</div>

By default only members can read, and an event is kept only if a member wrote it or sent it. Strangers don't even get a count. If you want, anyone can read, write, or both. Bloodstone is a single small program written in [Blood](https://github.com/anomalyco/blood), without a database: your events are lines of JSON in a file you can open, copy and take with you.

It answers like the private relay of [Haven](https://github.com/barrydeen/haven) and reads the same settings and backups.

> [!WARNING]
> This is an experiment. Blood is pre-alpha, nobody has audited this code, and it has only run on macOS so far. Keep backups, and don't make it the only home of data you can't lose.

## Getting started

### Requirements

- [Blood](https://github.com/anomalyco/blood) 0.0.23
- [libsecp256k1](https://github.com/bitcoin-core/secp256k1) with Schnorr signatures: `brew install secp256k1`

### 1. Build

```bash
blood build --release -o bloodstone
```

### 2. Configure

```bash
cp .env.example .env
```

Set `OWNER_NPUB` and `RELAY_URL`. For more members than the owner, set `WHITELISTED_NPUBS_FILE` to a JSON list of npubs. Changes to that list apply within seconds, without a restart, and whoever is taken off it loses access at once.

### 3. Run

```bash
./bloodstone
```

Clients connect to `wss://relay.example.com` or `wss://relay.example.com/private` and log in with their key (NIP-42).

### 4. Choose who gets in

| `.env` | Who reads | Who writes |
| --- | --- | --- |
| nothing (default) | members | members |
| `BLOODSTONE_PUBLIC_READ=true` | anyone | members |
| `BLOODSTONE_PUBLIC_WRITE=true` | members | members, and anyone who tags a member |
| both | anyone | anyone |

As soon as one of them is on, direct messages are shown only to those they are from or for, after a login. How many somebody has isn't a secret then: the time that an answer takes gives it away. Strangers get [lower limits](.env.example) than members.

> [!CAUTION]
> `BLOODSTONE_PUBLIC_READ` opens everything that is already stored, except direct messages, and nobody can take back what others have copied.

### 5. Manage it while it runs

The owner can ban and allow people, events and kinds, block addresses and rename the relay with any client that speaks NIP-86, for example [nak](https://github.com/fiatjaf/nak):

```bash
nak admin banpubkey --pubkey <hex> --reason "spam" --prompt-sec wss://relay.example.com
```

A ban applies at once, also deletes what is stored, and holds for backups that are imported later. The rules are kept in `rules.json` in the data directory. They aren't part of an export. Once a kind is allowed, all others are refused; to undo that, empty `allowed_kinds` in the file and restart.

### Putting it online

Bloodstone speaks no TLS, so put a proxy in front. With [Caddy](https://caddyserver.com) this is all it takes:

```
relay.example.com {
    reverse_proxy 127.0.0.1:3355
}
```

Set `RELAY_BIND_ADDRESS="127.0.0.1"`, and run Bloodstone under something that restarts it, such as systemd.

`/health` answers as long as the relay runs. With `BLOODSTONE_METRICS_TOKEN` set, `/metrics` has numbers for [Prometheus](https://prometheus.io), for whoever sends the token.

A private relay lets an address open 9 connections at once and then 3 every 5 minutes, as in Haven. Raise `PRIVATE_RELAY_CONNECTION_RATE_LIMITER_*` if your team shares one address.

## Backup

```bash
./bloodstone export team.zip
./bloodstone import team.zip
```

Exporting works while the relay runs. Importing needs it stopped, checks every signature, and changes nothing the second time. Names ending in `.jsonl` give plain text instead of a zip.

### Moving from Haven

```bash
./haven backup -r private team.jsonl
./bloodstone import team.jsonl
```

Haven's `.env` works too. The way back is `./haven restore -r private team.jsonl`. Files on Haven's Blossom server stay there, since Bloodstone only keeps events.

## Benchmark

Compared with [Haven](https://github.com/Psycarlo/haven) (`8f05fd8`) on the same machine with the same 20,000 events. Badger is Haven's default database, LMDB the other one it offers.

| | Haven, Badger | Haven, LMDB | Bloodstone |
| --- | ---: | ---: | ---: |
| Requests per second, 50 events each | 8,890 | 6,870 | **19,700** |
| Requests per second, by tag | 18,700 | 12,700 | **41,000** |
| Requests per second, newest 500 events | 961 | 911 | **2,400** |
| Events written per second, 16 busy clients | 27,500 | 3,140 | **43,700** |
| Events written per second, one client that waits for each answer | 12,800 | 3,270 | **27,600** |
| New event reaches 50 listeners | 0.28 ms | 0.62 ms | **0.20 ms** |
| Memory with 1,000 connections, after all of the above | 1,054 MB | **77 MB** | 88 MB |
| Start | 159 ms | **16 ms** | 62 ms |

Haven with LMDB starts faster, since its index is already on disk, and uses a little less memory. It also held fewer events by then, 40,000 against 188,000, because it takes fewer in the same time.

None of the three waits until the drive itself has an event, so a power cut can cost the last ones. LMDB at least hands each one over to the drive, which is part of why it writes more slowly.

<details>
<summary>How this was measured</summary>

<br />

- **Machine:** Apple M4, 10 cores, 16 GB, macOS. Client and relay on the same machine, one relay at a time. Median of 3 runs.
- **Events:** generated, about 700 bytes each, all by members. They fit in memory, so a relay with millions of events will look different.
- **Requests:** 16 clients that each ask again as soon as they have the answer. By tag, an answer has 20 events.
- **Writing:** each of the 16 clients has 32 events on the way at any time.
- **Haven:** only its private relay was running (`RELAYS="private"`), with the default database settings. With `BADGER_PROFILE="low-memory"` it used 406 MB, started in 78 ms, read about 5% fewer events and wrote 13% fewer (one run).
- **Not measured:** Linux, slow networks, and days of use.

</details>

## Compatibility

Supported: NIP-01, 09, 11, 40, 42, 45, 50, 70, 77 and 86.

With NIP-77, a client or another relay finds out which events either side is missing, without listing them all. That two copies of 300,000 events are the same takes one short message each way and 3 milliseconds.

With NIP-50, clients can search. An event is found if it has all the words, in any order, and case and accents don't matter. People are found by the beginning of their name. The newest come first, not the best match.

The same requests were sent to Haven's private relay and to Bloodstone and the answers compared. What differs is meant to:

- A request gets every event that matches. Haven stops at 1,000, or at 250 without a `limit`.
- Tags longer than 100 characters can be searched.
- A stranger is told `restricted` instead of being asked to log in again.
- Filters it doesn't understand are refused instead of ignored.
- An event that matches several filters of a request is sent and counted once.

As in Haven, an event that a member signed is accepted from anyone who delivers it, and a member who was taken off the list can still delete what they wrote.

Bloodstone is one relay, where Haven is four with an address each, and it has no web of trust and no Blossom server.

## How it works

An event is confirmed, and passed on to others, once it is in the file. If the program crashes or is killed, nothing is lost. The file is brought to the drive every second, so a power cut can cost about the last second. With `BLOODSTONE_WAIT_FOR_DISK=true` every event is on the drive before it is confirmed, which makes a client that waits for each answer about 130 times slower. Many clients at once are as fast as before.

All indexes are kept in memory and rebuilt from the file at the start, on all cores, so there is no second file that could disagree with the first. 200,000 notes take about 160 MB of memory and 0.6 seconds to start, or 100 MB with `BLOODSTONE_SEARCH=false`. That suits a team or a community, not an archive of all of Nostr.

Replaced and deleted events are cleared from the file from time to time.

## Development

```bash
blood check
blood test
```
