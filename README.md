![Bloodstone banner](assets/banner.png)

<div align="center">
<h1>Bloodstone</h1>
<p>Private Nostr relay for teams, written in Blood</p>
</div>

Only members can read, and an event is kept only if a member wrote it or sent it. Strangers don't even get a count. Bloodstone is a single small program written in [Blood](https://github.com/anomalyco/blood), without a database: your events are lines of JSON in a file you can open, copy and take with you.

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

### Going public

Bloodstone speaks no TLS, so put a proxy in front. With [Caddy](https://caddyserver.com) this is all it takes:

```
relay.example.com {
    reverse_proxy 127.0.0.1:3355
}
```

Set `RELAY_BIND_ADDRESS="127.0.0.1"`, and run Bloodstone under something that restarts it, such as systemd.

By default an address may open 9 connections at once and then 3 every 5 minutes, as in Haven. Raise `PRIVATE_RELAY_CONNECTION_RATE_LIMITER_*` if your team shares one address.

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
| Requests per second, 50 events each | 8,890 | 6,640 | **19,600** |
| Requests per second, by tag | 18,200 | 12,400 | **41,300** |
| Requests per second, newest 500 events | 954 | 907 | **2,360** |
| Events written per second, 16 busy clients | 27,600 | 3,090 | **44,400** |
| Events written per second, one client that waits for each answer | **12,700** | 3,230 | 208 |
| New event reaches 50 listeners | **0.3 ms** | 0.6 ms | 4.6 ms |
| Memory with 1,000 connections, after all of the above | 1,126 MB | 75 MB | **74 MB** |
| Start | 169 ms | **19 ms** | 114 ms |

Bloodstone loses where a single event has to be fast. It answers only once the drive itself has the event, which takes about 4 ms on this machine. Haven with Badger doesn't wait for the drive, and LMDB leaves the event in the drive's cache on macOS, so both can lose the last events in a power cut.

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

Supported: NIP-01, 09, 11, 40, 42, 45 and 70.

The same requests were sent to Haven and to Bloodstone and the answers compared. What differs is meant to:

- A request gets every event that matches. Haven stops at 1,000, or at 250 without a `limit`.
- Tags longer than 100 characters can be searched.
- A stranger is told `restricted` instead of being asked to log in again.
- Filters it doesn't understand are refused instead of ignored.
- An event that matches several filters of a request is sent and counted once.

As in Haven, an event that a member signed is accepted from anyone who delivers it, and a member who was taken off the list can still delete what they wrote.

There is no web of trust, inbox, outbox, chat or Blossom server.

## How it works

An event is confirmed, and passed on to others, only once it is on the disk. Events that arrive at the same time share one write, which is why many writers are fast and a single one that waits for each answer is not. All indexes are kept in memory and rebuilt at the start. Replaced and deleted events are cleared from the file from time to time.

## Development

```bash
blood check
blood test
```
