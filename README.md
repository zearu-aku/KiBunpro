# KiBunpro - Bunpro on Kindle

<p align="center"><img src="kindle/cover.png" width="240" alt="KiBunpro"></p>

> "Bunpro for Kindle."

A [Bunpro](https://bunpro.jp) client for jailbroken Kindles. Learn and review
Japanese grammar and vocabulary on the e-ink screen, even without Wi-Fi.
It's built for armhf and tested on firmware 5.16.3.

> [!WARNING]
> This is an unofficial project and it's still in beta. It uses Bunpro's
> undocumented API, which can change at any time. Your answers go to your
> real Bunpro account.

---

## What is this?

KiBunpro is a lightweight native app (Vala + GTK 2) that talks directly to
Bunpro's Frontend API with your API token. Reviews, scheduling and progress
all happen on Bunpro, so everything stays in sync with the website and the
apps. It doesn't reimplement Bunpro's SRS.

---

## Features

- **Learn** grammar and vocab from the decks you're studying, with lessons
  laid out like Bunpro's, then the study quiz.
- **Review**: all reviews, grammar only or vocab only, with wrap-up rounds
  like the website.
- Typed (cloze) questions with Bunpro's answer checking: alternatives,
  "try again" hints and explanations of wrong answers.
- Vocab flashcards graded Again / Hard / Good / Easy.
- **Offline mode** (on by default): download a batch of reviews and answer
  it without Wi-Fi. Your answers are sent when the connection is back.
- Tap a kanji to show its reading.
- Hints: nuance, meaning and translation.
- A built-in kana keyboard, and Kindle-style buttons and dialogs.

---

## Usage

You need a jailbroken Kindle with [KUAL](https://kindlemodding.org/).

1. Download `kibunpro.zip` from the Releases page.
2. Unpack it into `/mnt/us/extensions` (the `extensions` folder over USB).
3. Launch **KiBunpro** from KUAL. You can also copy
   `extensions/kibunpro/shortcut_kibunpro.sh` to `/mnt/us/documents` so it
   shows up in your library.
4. Open **Settings** and enter your API token. You'll find it on bunpro.jp
   under **Settings > API**.

To skip typing the token on the Kindle, create
`extensions/kibunpro/config/settings.ini` over USB:

```ini
[bunpro]
api_key=YOUR_TOKEN
```

The log is written to `extensions/kibunpro/kibunpro.log`.

---

## Building

The Kindle build runs in Docker. It downloads the
[koxtoolchain](https://github.com/koreader/koxtoolchain) and the
[Kindle SDK](https://kindlemodding.org/kindle-dev/kindle-sdk.html), about
1.5 GB the first time:

```sh
scripts/build-kindle-docker.sh   # → dist/kibunpro.zip
```

To run it on a desktop (macOS: `brew install vala meson ninja gtk+ curl`;
Debian: `valac meson ninja-build libgtk2.0-dev libcurl4-openssl-dev`):

```sh
meson setup build && meson test -C build
python3 tools/mock_server.py --api-key testkey &        # fake Bunpro API
./build/kibunpro --base-url http://127.0.0.1:8080/api/frontend --config-dir /tmp/kibunpro
```

Leave out `--base-url` to use the real Bunpro API.

---

## Technical Details

- Vala compiled to C with GTK 2 and libcurl, the libraries the Kindle firmware
  already has. JSON is parsed by a vendored copy of
  [cJSON](https://github.com/DaveGamble/cJSON).
- The firmware ships GLib 2.29, so the code avoids `async`, private fields and
  automatic properties. `tools/check-glib-compat.py` checks this as part of
  `meson test`.
- Requests go to `https://api.bunpro.jp/api/frontend` with
  `?dangerously_authenticate_using_api_token=true`.

---

## Known Limits

- Audio isn't supported.
- Links and related content in lessons are left out.
- The keyboard has no kanji conversion. Bunpro accepts kana anyway.
- Vocab reviews have seen less testing than grammar.

---

## Final Note

This is a personal project and it isn't affiliated with Bunpro. Use it at
your own risk. Issues and pull requests are welcome.

cJSON (`src/third_party/cjson`) is under the MIT license.
