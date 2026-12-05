# Wordplay

Vocabulary and grammar practice for iPhone: a native SwiftUI app with two tracks (Vocabulary and Grammar), levels that unlock as you improve, and an optional Cloudflare Worker that writes new levels and backs up your progress.

## Games

| Game | How it plays |
|---|---|
| Definition quiz | 10 questions, alternating "what does this word mean?" and "which word means…?" |
| Scramble | Rebuild the word from shuffled letter tiles, using its definition as the clue. Hints cost half a point. |
| Synonym match | Pair 5 words with their synonyms against the clock. Each mistake adds 5 seconds. |
| Letter by letter | Guess the word from its definition one letter at a time. 6 wrong letters and it's revealed. |
| Flashcards | Flip a card, then mark "I knew it" or "Still learning". |
| Grammar drill | 10 questions: fill in the blank or pick the correct sentence. Each answer shows the corrected sentence and why; the end screen reviews what you missed. |
| Grammar topics | Every unlocked rule with your progress on it. Tap one to drill just that rule. |

## Difficulty

- **Vocabulary** is advanced from the start. Level 1 has words like *ephemeral* and *pragmatic*, levels 2–3 are GRE level (*obsequious*, *perspicacious*), and each level from the Worker gets harder.
- **Grammar** starts with the basics and builds up:
  - Level 1, core rules (36 questions): articles, subject-verb agreement, tenses, its/it's, their/there/they're, prepositions, comparatives, countable nouns.
  - Level 2, common mix-ups and punctuation (35): affect/effect, fewer/less, who/whom, lie/lay, could have, conditionals, comma splices, apostrophes.
  - Level 3, writing polish (35): dangling modifiers, parallel structure, subjunctive, which/that, colons and semicolons, whoever/whomever, tricky agreement.
  - Level 4 and up come from the Worker: finer points careful writers trip on, then polished and expert-level editing. Contested "rules" like split infinitives and singular *they* are never tested.

## Feel

- Every button and tile springs when pressed, and haptics confirm taps, right answers and mistakes.
- On iOS 18 a game zooms open out of its home-screen tile.
- Quiz questions slide in, and a right answer moves on by itself.
- Scramble tiles fly between the rows, and a solved word bounces green.
- Flashcards flip in 3D. Swipe right if you knew it and left if not, with the next card peeking from behind.
- Confetti marks a new personal best and a level-up.
- With iOS Reduce Motion on, movement becomes short fades.

## How progress works

- The home screen switches between the Vocabulary and Grammar tracks. Each has its own levels; the day streak is shared.
- Every word has 0–5 mastery dots. A right answer adds a dot and a wrong one removes two. Flashcards and match mistakes remove only one.
- A word with 4 or more dots counts as **mastered**.
- Master **70%** of a level's words to unlock the next level. Games favour the current level and words you haven't mastered.
- Levels 1–3 (146 words) ship inside the app and work fully offline.
- A grammar question is mastered after 2 right answers, and the same 70% rule unlocks grammar levels.
- Level 4 and up come from the word server. When you're 40% through a level, the app asks the Worker for the next pack. The Worker has Claude write ~30 new, harder words that don't repeat anything you already have, then caches them. Each level is generated only once.
- With a server set up, progress syncs on launch, a few seconds after you play, and when the app goes to the background. Two copies merge by keeping the best of each, so nothing earned is lost.

## Install on your iPhone (Mac + free Apple ID)

You need a Mac with Xcode 16 or later and an iPhone running iOS 17 or later.

1. Install XcodeGen and generate the project:
   ```sh
   brew install xcodegen
   cd ios
   xcodegen
   open Wordplay.xcodeproj
   ```
2. In Xcode, select the **Wordplay** target, open **Signing & Capabilities**, and choose your Personal Team (sign in with your Apple ID under Xcode ▸ Settings ▸ Accounts). If Xcode says the bundle ID is taken, change `com.example.wordplay` to something unique, like `com.yourname.wordplay`.
3. Plug in your iPhone. On the phone, turn on **Settings ▸ Privacy & Security ▸ Developer Mode** (it restarts the phone).
4. Pick your iPhone as the run destination and press **Run** (⌘R).
5. The first time, trust the developer on the phone: **Settings ▸ General ▸ VPN & Device Management**.

With a free Apple ID the app expires after **7 days**. Plug in and press Run again to renew it. Your progress is kept as long as you don't delete the app, and it's also on the Worker if you set one up.

## Set up the word server (Cloudflare Worker)

Optional, but needed for levels beyond 3 and for backup. Cloudflare's free plan is enough.

```sh
cd worker
npm install
npx wrangler login
npx wrangler kv namespace create WORDPLAY     # paste the printed id into wrangler.toml
npx wrangler secret put APP_TOKEN             # make up a long random string, e.g. from: openssl rand -hex 24
npx wrangler secret put ANTHROPIC_API_KEY     # an Anthropic API key, from console.anthropic.com
npx wrangler deploy
```

`deploy` prints your Worker's address, such as `https://wordplay.yourname.workers.dev`. In the app, open **Settings** (gear icon), enter that address and the same APP_TOKEN, then tap **Sync now**.

Endpoints, all requiring `Authorization: Bearer <APP_TOKEN>` except the first:

| Method and path | Does |
|---|---|
| `GET /` | Health check |
| `GET /progress` | Returns saved progress, or `null` |
| `PUT /progress` | Saves progress |
| `POST /pack` `{level, known}` | Returns the word pack for a level, generating it with Claude the first time |
| `POST /grammar` `{level, known}` | Returns the grammar questions for a level, generating them with Claude the first time |

Word packs are generated with `claude-opus-5-5` at low effort (grammar at medium effort, since correctness matters more there), with server-side refusal fallback turned on. Each pack is one request and is cached in KV, so the cost is a few cents per level.

## Project layout

```
ios/
  project.yml                 XcodeGen spec (generates Wordplay.xcodeproj)
  Wordplay/
    WordplayApp.swift         app entry, sync on launch/background, level-up banner
    Models.swift              Word, PlayerProgress (with merge), Game
    GameStore.swift           word picking, mastery, levels, downloads, sync
    Theme.swift               colours, letter tiles, buttons, shared game frame
    HomeView.swift            word of the day, level card, game grid
    Games/                    the five games
    WordListView.swift        searchable list of unlocked words
    SettingsView.swift        server address and token, sync, reset
    Resources/words.json      built-in vocabulary levels 1–3
    Resources/grammar.json    built-in grammar levels 1–3
worker/
  src/index.ts                the word server
  wrangler.toml               Worker config (KV binding)
```
