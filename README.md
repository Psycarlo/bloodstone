![Bloodstone banner](assets/banner.png)

<div align="center">
<h1>Bloodstone</h1>
<p>Nostr relay for teams, private or public, written in Blood</p>
<p><a href="https://ngmisl.github.io/awesome-blood/"><img src="https://img.shields.io/badge/Awesome-Blood-7a1f2b" alt="Awesome Blood"></a></p>
</div>

By default only members can read, and an event is kept only if a member wrote it or sent it. Strangers don't even get a count. If you want, anyone can read, write, or both. Bloodstone is a single small program written in [Blood](https://github.com/anomalyco/blood). Your events aren't locked up in a database: they are lines of JSON in a file you can open, copy and take with you.

If you want, it stores your members' pictures and videos, too. It answers like the private relay of [Haven](https://github.com/barrydeen/haven) and reads the same settings and backups.

> [!WARNING]
> This is an experiment. Blood is pre-alpha, nobody has audited this code, and it has only been tested for short times, on macOS and Linux. Keep backups, and don't make it the only home of data you can't lose.

## Getting started

### Requirements

- [Blood](https://github.com/anomalyco/blood) 0.0.26 (0.0.24 and newer also work)
- [libsecp256k1](https://github.com/bitcoin-core/secp256k1) with Schnorr signatures: `brew install secp256k1`, or on Ubuntu `sudo apt install clang lld libsecp256k1-dev`

### 1. Build

```bash
blood pkg fetch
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

### 6. Store files

With `BLOODSTONE_BLOSSOM=true`, Bloodstone is also a [Blossom](https://github.com/hzrd149/blossom) server. Members upload pictures, videos and other files with any client that speaks it, to the address of the relay: `https://relay.example.com`.

> [!CAUTION]
> Anyone who has the link to a file can open it, on a private relay as well. The link can't be guessed, since the file's SHA-256 is in it.

One file may have up to 110 MB, and all of them 10 GB together. [Both can be changed](.env.example). When it's full, uploads are refused and nothing is deleted. A member can have up to 64 uploads on their way at once.

Whoever uploaded a file can delete it, and the owner can delete any. A ban also deletes the files of whoever is banned, while those of members who are only taken off the list stay. Browsers and CDNs that already have a file may keep their copy.

### 7. Store millions of events

The index of all events is in memory. That is the fastest, but takes 0.4 to 0.8 GB for a million events, depending on how many words they have. With `BLOODSTONE_INDEX=disk` it is in a SQLite database next to the events instead. This is 1.76 million events, 1.2 GB, on one Linux machine:

| | `memory` (default) | `disk` |
| --- | ---: | ---: |
| Memory | 765 MB | **41 MB** |
| Start | 27 s | **0.2 s** |
| First start | 27 s | 91 s |
| Newest 500 notes | **2.9 ms** | 3.9 ms |
| Newest 100 notes of an author | **0.4 ms** | 0.8 ms |
| Newest 100 notes of 300 authors | **2.0 ms** | 7.0 ms |
| Search for two common words | **0.9 ms** | 11 ms |

The events themselves stay in `events.jsonl`. The database, `index.db`, takes about as much space as they do, and has nothing that isn't in that file, so it needs no backup. When it is missing, damaged or doesn't fit the file, the next start builds it anew. If that is interrupted, it goes on where it was. Next to it, `index.db-wal` usually stays below 100 MB, but can reach 1 GB when a lot is written.

What else is different:

- Every event is on the drive before it is confirmed, as with `BLOODSTONE_WAIT_FOR_DISK=true`.
- A filter gets 10,000 events at most, and requests that would take more than about two seconds are refused, or ten when the drive is slow. Strangers can do less, such as count about 250,000 events.
- For strangers, an event with hundreds of tags counts as several. A deletion is refused when the events that it names have more than 100,000 tags together.
- When replaced and deleted events are cleared from the file, new ones have to wait, about 5 seconds for each million that is stored.
- The data directory has to be on a drive of the machine, not on a network share.

To change the events by hand, stop the relay and delete `index.db` as well.

### Putting it online

Bloodstone speaks no TLS, so put a proxy in front. With [Caddy](https://caddyserver.com) this is all it takes:

```
relay.example.com {
    reverse_proxy 127.0.0.1:3355
}
```

Other proxies may refuse big uploads until they are told not to. For nginx that is `client_max_body_size 110m;`.

Set `RELAY_BIND_ADDRESS="127.0.0.1"`, and run Bloodstone under something that restarts it, such as systemd. On `SIGTERM` and `SIGINT` it saves what it has let in and exits.

On a Mac, don't turn on files for a public relay. macOS has little memory for connections, 256 MB on ours, and a proxy on the same Mac takes several MB for each download that a client starts but doesn't read. A few dozen of them can use it all up. Linux doesn't have this problem.

`/health` answers as long as the relay runs. With `BLOODSTONE_METRICS_TOKEN` set, `/metrics` has numbers for [Prometheus](https://prometheus.io), for whoever sends the token.

A private relay lets an address open 9 connections at once and then 3 every 5 minutes, as in Haven. Raise `PRIVATE_RELAY_CONNECTION_RATE_LIMITER_*` if your team shares one address.

### With Docker

```bash
docker build -t bloodstone .
docker run -d --name bloodstone --restart unless-stopped \
  -p 127.0.0.1:3355:3355 \
  -v bloodstone-data:/data \
  -v "$PWD/lists:/lists:ro" \
  -e OWNER_NPUB=npub1... \
  -e RELAY_URL=relay.example.com \
  -e WHITELISTED_NPUBS_FILE=/lists/members.json \
  bloodstone
```

Everything is in the volume at `/data`. The relay runs as user 1000, so if you mount a directory of the host instead, that user has to own it. Mount the directory with the list of members and not the file alone: many editors replace a file when they save it, and the container would keep the old one.

Backups can't be next to the data, so there is `/backup` for them:

```bash
docker exec bloodstone bloodstone export /backup/team.zip
docker cp bloodstone:/backup/team.zip .
```

To import, stop the relay and run another container with its volume. User 1000 has to be able to read the file:

```bash
docker stop bloodstone
docker run --rm -v bloodstone-data:/data -v "$PWD:/in:ro" bloodstone import /in/team.zip
docker start bloodstone
```

In [Coolify](https://coolify.io), use the build pack Dockerfile with port 3355, and add a volume at `/data`. Choose a consistent container name in the advanced settings, which turns off rolling updates: two relays can't share their data, so the old one has to stop before the new one starts.

## Backup

```bash
./bloodstone export team.zip
./bloodstone import team.zip
```

Exporting works while the relay runs. Importing needs it stopped, checks every signature, and changes nothing the second time. Names ending in `.jsonl` give plain text instead of a zip. With millions of events, choose that together with `BLOODSTONE_INDEX=disk`: a zip is put together in memory. An import always takes as much memory as the backup is big.

Files aren't part of an export. To back them up, copy `files.jsonl` from the data directory first, and then the directory `files`. That works while the relay runs, too. If `cp` complains that a file vanished, that was an unfinished upload or a file that was just deleted.

### Moving from Haven

```bash
./haven backup -r private team.jsonl
./bloodstone import team.jsonl
```

Haven's `.env` works too. The way back is `./haven restore -r private team.jsonl`.

The files on Haven's Blossom server come along like this, where `blossom` is Haven's `BLOSSOM_PATH`:

```bash
./haven backup -r blossom files.jsonl
./bloodstone import-files files.jsonl blossom
```

Running it again only brings what isn't here, and that includes files that were deleted here since.

## Benchmark

The same 20,000 events and the same clients on one machine. In each table all relays run in the same mode, so Bloodstone's own numbers differ from table to table. They were measured with a Blood 0.0.23 build. With 0.0.26 the start takes about 10 ms longer and the rest is about the same.

**[strfry](https://github.com/hoytech/strfry)** (`1.1.4`). Both public, and both wait until the drive has an event before they confirm it.

| | Bloodstone | strfry |
| --- | ---: | ---: |
| Requests per second, 50 events each | **18,450** | 13,990 |
| Requests per second, by tag | **36,990** | 27,700 |
| Requests per second, newest 500 events | **2,220** | 1,700 |
| Events written per second, 16 clients | **42,900** | 18,200 |
| Events written per second, 1 client | **200** | 159 |
| New event reaches 50 listeners | **4.1 ms** | 103 ms |
| Memory at the end | 94 MB | 98 MB |
| Start | 70 ms | **56 ms** |

strfry collects new events for 100 ms before it sends them on, which is a choice and not a limit. Only 15 MB of its memory is its own, against 91 MB for Bloodstone. The rest is its database file, and the system can take that back.

**[nostr-rs-relay](https://github.com/scsibug/nostr-rs-relay)** (`0.10.0`). Both public, and neither waits for the drive.

| | Bloodstone | nostr-rs-relay |
| --- | ---: | ---: |
| Requests per second, 50 events each | **18,300** | 2,380 |
| Requests per second, by tag | **37,000** | 580 |
| Requests per second, newest 500 events | **2,230** | 1,810 |
| Events written per second, 16 clients | **42,500** | 7,110 |
| Events written per second, 1 client | **16,600** | 5,510 |
| New event reaches 50 listeners | 0.23 ms | 0.25 ms |
| Memory at the end | **111 MB** | 173 MB |
| Start | 68 ms | **10 ms** |

**[Haven](https://github.com/Psycarlo/haven)** (`8f05fd8`), with either of its databases. Both private, every client logs in, and neither waits for the drive.

| | Bloodstone | Haven, Badger | Haven, LMDB |
| --- | ---: | ---: | ---: |
| Requests per second, 50 events each | **19,700** | 8,900 | 6,640 |
| Requests per second, by tag | **40,800** | 18,500 | 12,500 |
| Requests per second, newest 500 events | **2,390** | 1,000 | 920 |
| Events written per second, 16 clients | **45,400** | 27,700 | 3,070 |
| Events written per second, 1 client | **26,600** | 12,700 | 3,200 |
| New event reaches 50 listeners | **0.20 ms** | 0.29 ms | 0.62 ms |
| Memory at the end | 111 MB | 1,044 MB | **77 MB** |
| Start | 68 ms | 162 ms | **16 ms** |

Here, Bloodstone reads its whole file at the start and keeps every index in memory. Relays that keep their index on the drive start faster, and Haven with LMDB also needs less memory. It held fewer events at the end though, 39,000 against 188,000, because it takes fewer in the same time.

**Files**, against the same Haven. Bloodstone confirms an upload when the drive has the file, Haven before that.

| | Bloodstone | Haven |
| --- | ---: | ---: |
| Downloads per second, 10 KB, 2,000 files stored | **26,800** | 1,480 |
| Downloads per second, 1 MB | 5,880 | 5,770 |
| Downloads per second, 100 MB | 78 | **135** |
| Uploads per second, 10 KB | 462 | **1,950** |
| Uploads per second, 1 MB | 168 | **2,220** |
| Uploads per second, 100 MB | 13 | **23** |
| Memory while 8 clients upload 100 MB each | **6 MB** | 1,657 MB |

Haven wins the uploads because it doesn't wait. It also keeps each file in memory until it has all of it, while Bloodstone writes it to the drive as it comes in. On macOS, Bloodstone gives out files in small pieces, so that clients that stop reading take little memory. That costs speed with big files: without it, 1 MB and 100 MB were 7,940 and 128 per second. Linux doesn't need it.

For a download, Haven goes through its list of files, so it gets slower with more of them: 12,100 per second with 200 files, 1,500 with 2,000.

By default Bloodstone doesn't wait for the drive, so a power cut can cost the last events. `BLOODSTONE_WAIT_FOR_DISK=true` makes it wait, as in the first table.

<details>
<summary>How this was measured</summary>

<br />

- **Machine:** Apple M4, 10 cores, 16 GB, macOS. Client and relay on the same machine, one relay at a time. Median of 3 runs.
- **Events:** generated, about 700 bytes each, all by members. They fit in memory, so a relay with millions of events will look different.
- **Requests:** 16 clients that each ask again as soon as they have the answer. By tag, an answer has 20 events.
- **Writing:** each of the 16 clients has 32 events on the way at any time. The single client waits for each answer. macOS is slow at bringing data to the drive, so the 200 and 159 should be higher on Linux.
- **Memory:** with 1,000 connections, after all the other tests.
- **strfry and nostr-rs-relay:** built from source with the settings they ship with, except that strfry was told to accept old events. nostr-rs-relay left 11 to 19 requests per run without an answer. Its requests per second for 50 events change a lot from run to run (2,050 to 3,020), so that number is the median of 17 runs.
- **Haven:** only its private relay was running (`RELAYS="private"`), with the default database settings. With `BADGER_PROFILE="low-memory"` it used 406 MB, started in 78 ms, read about 5% fewer events and wrote 13% fewer (one run).
- **Files:** 16 clients, or 8 with 100 MB. Random bytes, each upload with its own token. 2,000 files with 10 KB, 400 with 1 MB and 24 with 100 MB. Downloads came from the system's memory, not from the drive, and each file was compared once with what was uploaded. Haven kept its list in Badger and had its limits raised. macOS is slow at bringing data to the drive here, too.
- **Not measured:** speed on Linux, slow networks, and days of use.

</details>

## Compatibility

Supported: NIP-01, 09, 11, 40, 42, 45, 50, 70, 77 and 86.

With NIP-77, a client or another relay finds out which events either side is missing, without listing them all. That two copies of 300,000 events are the same takes one short message each way and 3 milliseconds.

With NIP-50, clients can search. An event is found if it has all the words, in any order, and case and accents don't matter. People are found by the beginning of their name. The newest come first, not the best match.

The same requests were sent to Haven's private relay and to Bloodstone and the answers compared. What differs is meant to:

- A request gets every event that matches, or up to 10,000 for each filter with the index on the disk. Haven stops at 1,000, or at 250 without a `limit`.
- Tags longer than 100 characters can be searched.
- A stranger is told `restricted` instead of being asked to log in again.
- Filters it doesn't understand are refused instead of ignored.
- An event that matches several filters of a request is sent and counted once.

As in Haven, an event that a member signed is accepted from anyone who delivers it, and a member who was taken off the list can still delete what they wrote.

Bloodstone is one relay, where Haven is four with an address each, and it has no web of trust. Its Blossom server supports BUD-01, 02, 06, 11 and 13, and deleting from BUD-12. It doesn't list files, convert them, or fetch them from other servers.

## How it works

An event is confirmed, and passed on to others, once it is in the file. If the program crashes or is killed, nothing is lost. The file is brought to the drive every second, so a power cut can cost about the last second. With `BLOODSTONE_WAIT_FOR_DISK=true` every event is on the drive before it is confirmed, which makes a client that waits for each answer about 120 times slower. Many clients at once are almost as fast as before.

By default all indexes are kept in memory and rebuilt from the file at the start, on all cores, so there is no second file that could disagree with the first. 200,000 notes take about 160 MB of memory and 0.6 seconds to start, or 100 MB with `BLOODSTONE_SEARCH=false`. That suits a team or a community.

With `BLOODSTONE_INDEX=disk` there is a second file, and the first one decides. Events that come in together are written to `events.jsonl`, brought to the drive, and then added to the index in one transaction that also notes how much of the file it covers. After a crash or a power cut, the start adds what is missing. Every request sees one state of the index, while new events are being added.

Replaced and deleted events are cleared from the file from time to time.

An uploaded file always is on the drive before it is confirmed. It is stored under its SHA-256, and `files.jsonl` has a line about who uploaded it.

## Development

```bash
blood check
blood test
```
