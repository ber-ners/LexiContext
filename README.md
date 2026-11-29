<div align="center">

# LexiContext

**Local-first macOS menu bar app for learning English vocabulary in context.**

**English** · [简体中文](README.zh-CN.md)

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111827?style=flat-square&logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?style=flat-square&logo=swift&logoColor=white)
![FSRS](https://img.shields.io/badge/Spaced%20Repetition-FSRS-EC4899?style=flat-square)
![Local SQLite](https://img.shields.io/badge/Storage-Local%20SQLite-10B981?style=flat-square)
[![License: MIT](https://img.shields.io/badge/License-MIT-3B82F6?style=flat-square)](LICENSE)

<br/>

<img src="docs/images/vocabulary-workbench.png" alt="LexiContext Vocabulary Library in Aurora Pink Glass theme" width="880"/>

</div>

<br/>

LexiContext lets you capture English words, phrases, or full sentences right as you read in any macOS app, match them instantly against offline lexicons, and review them later with FSRS spaced repetition. Whenever the source app exposes surrounding text, LexiContext preserves the original sentence and source app alongside your entry.

## Using LexiContext and Maccy together

This repository contains two independent macOS menu bar apps. You can launch either app on its own or run both at the same time.

| App | What it handles | Default shortcuts |
| --- | --- | --- |
| **LexiContext** | Captures English vocabulary in context, looks up definitions in local lexicons, and schedules reviews. | `⌘⇧L` captures selected text. `⌘⇧E` opens the learning window. |
| **Original Maccy 2.8.0** | Manages clipboard history, including search, pinning, and Paste Stack. | `⌘⇧C` opens clipboard history. |

Both apps can read the macOS clipboard. When you copy an English phrase, Maccy can add it to clipboard history, and LexiContext can save it to your vocabulary library if it matches your capture rules. They store their records and settings separately. To temporarily stop LexiContext from capturing, Option-click its menu bar icon. Maccy can continue recording clipboard history.

---

## Quick start

<table>
<tr>
<td width="58%" valign="top">

1. **Build and launch** LexiContext from Xcode (see [Build from source](#build-from-source)).
2. **Install a lexicon** — click the menu bar icon or press `⌘⇧E` to open the learning window, go to **Lexicons** (词库管理), and enable a bundled ECDICT lexicon or import your own.
3. **Capture as you read** — select English text in any app and press `⌘⇧L` (requires **System Settings → Privacy & Security → Accessibility**), or copy with `⌘C` to capture clipboard text matching your filters.
4. **Look up & review** — open the menu bar popover for instant offline lookup, inspect saved context in **Vocabulary** (词汇库), or practice due cards in **Review** (原句复习). Option-click (`⌥`-click) the menu bar icon to pause or resume capture.

LexiContext keeps captured phrases and sentences intact by default. Use **Settings → General & Capture** (偏好设置 → 通用与捕获) to toggle automatic word extraction, customize shortcuts, or tune capture rules, and **App & Regex Filters** (应用与正则过滤) to configure allowlists/blocklists, exclusion patterns, and ignored clipboard types.

</td>
<td width="42%" align="center" valign="middle">
<img src="docs/images/menubar-popover.png" alt="LexiContext Menu Bar Popover" width="330"/>
<br/><sub><i>Menu bar popover: instant lookup, capture toggle, today's overview, and recent captures</i></sub>
</td>
</tr>
</table>

---

## Features

### Vocabulary library & context capture
- Search captured words, definitions, and original sentences by day or across your entire history.
- View US/UK pronunciation controls, collocations, macOS Dictionary entries, and personal notes in one place.
- Look up and add entries directly from the menu bar popover, or extract individual words from saved phrases on demand.

### FSRS spaced repetition & sentence review
- FSRS schedules reviews across four recall ratings (`Again`, `Hard`, `Good`, `Easy`) with live interval previews and keyboard shortcuts (`Space`, `1`–`4`, `Tab`, `M`).
- Review words inside their original captured sentences with source-app context and audio playback, or study a daily wordbook queue alongside your own captures.

<p align="center">
  <img src="docs/images/review-session.png" alt="LexiContext FSRS Review Session" width="840"/>
</p>

### Local lexicons & daily wordbook
- Choose from **13 bundled ECDICT-based lexicons** covering middle/high school exams, CET-4, CET-6, postgraduate entrance exams (`考研`), IELTS, TOEFL, GRE, Oxford 3000, Collins high-frequency words, BNC/COCA 10k common words, medical English, and computing English.
- Import ECDICT CSV, custom CSV/TSV (with interactive column mapping), JSON, or plain-text word lists, rerun matching on existing entries, and upgrade legacy bundled lexicons to ECDICT without losing review history.
- Pin any installed lexicon as your **Daily Wordbook** with a configurable daily target.

<p align="center">
  <img src="docs/images/lexicon-management.png" alt="LexiContext Local Lexicons Management" width="840"/>
</p>

### Learning statistics & activity heatmap
- Track daily new words, completed reviews, active study duration, and monthly study totals.
- Inspect 5-day learning trends, source app & lexicon breakdowns, and a GitHub-style activity heatmap.

<p align="center">
  <img src="docs/images/statistics-dashboard.png" alt="LexiContext Learning Statistics Dashboard" width="840"/>
</p>

### Three workbench themes
Switch seamlessly at the bottom of the sidebar between **Aurora Pink Glass** (`粉雾玻璃`, shown at the top), **Dark Pink** (`黑粉工作台`), and the light **Integrated Reading** theme (`精读一体工作台`).

<table>
<tr>
<td align="center" width="50%">
  <img src="docs/images/theme-dark-pink.png" alt="Dark Pink Workbench Theme"/>
  <br/><sub><b>Dark Pink (黑粉工作台)</b></sub>
</td>
<td align="center" width="50%">
  <img src="docs/images/theme-light-reading.png" alt="Integrated Reading Light Theme"/>
  <br/><sub><b>Integrated Reading (精读一体工作台)</b></sub>
</td>
</tr>
</table>

---

## Data and privacy

- **Local by default.** Capture, lexicon matching, and FSRS review work without an account or API key. LexiContext stores learning records in `Learning.sqlite` and the lexicon index in `Lexicon.sqlite` under `~/Library/Application Support/LexiContext/`.
- **Optional DeepSeek integration.** Automatic enrichment is off by default. When you trigger AI enrichment or word extraction, only the relevant text and supplied context are sent to your configured endpoint. API keys are stored in the **macOS Keychain** (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`), with automatic migration from legacy local key files on first launch.
- **Clipboard handling.** When macOS cannot expose selected text directly via Accessibility, LexiContext can simulate a copy and restore the previous clipboard. It skips this fallback if the clipboard cannot be saved or exceeds 64 MiB, and verifies that no intervening clipboard changes occurred before restoring.

---

## Build from source

LexiContext targets **macOS 14 (Sonoma)** and later. Building requires **Xcode and the macOS 26 SDK or newer**.

Open the project for the app you want to build. In either project, select the **Maccy** scheme and **My Mac**, then press `⌘R`.

| Xcode project | Built app | Bundle ID |
| --- | --- | --- |
| [Maccy.xcodeproj](Maccy.xcodeproj) at the repository root | `LexiContext.app` | `com.lexicontext.app` |
| [OriginalMaccy/Maccy.xcodeproj](OriginalMaccy/Maccy.xcodeproj) | `Maccy.app` | `org.p0deje.Maccy` |

See the [OriginalMaccy README](OriginalMaccy/README.md) for the upstream source revision and command-line build instructions for Maccy.

> For LexiContext Debug builds, set your own Apple Development **Team** (`DEVELOPMENT_TEAM`) under **Signing & Capabilities** for the root project's `Maccy` target. A consistent signature across rebuilds prevents repeated macOS Keychain authorization prompts.

<details>
<summary>LexiContext command-line build and tests</summary>

Run from the repository root.

```sh
# Build the macOS app
xcodebuild -project Maccy.xcodeproj -scheme Maccy -configuration Debug -destination 'platform=macOS' build

# Run Xcode unit tests
xcodebuild -project Maccy.xcodeproj -scheme Maccy -destination 'platform=macOS' -only-testing:MaccyTests test

# Run SwiftPM core tests (swift-testing)
swift test

# Run menu bar UI tests from an active macOS desktop session
xcodebuild -project Maccy.xcodeproj -scheme Maccy -destination 'platform=macOS' -only-testing:MaccyUITests -parallel-testing-enabled NO test
```

</details>

---

## License and credits

LexiContext is based on Maccy by Alexey Rodionov and contributors and is distributed under the MIT License.
[MIT License](LICENSE) · [Third-party notices](THIRD_PARTY_NOTICES.txt) · [Maccy upstream](https://github.com/p0deje/Maccy) · [Original English README](README.upstream.md) · [Original Chinese README](README.upstream.zh-CN.md)

The bundled lexicons use entries selected from ECDICT, deduplicated by headword while retaining available definitions, phonetics, and parts of speech.
[ECDICT](https://github.com/skywind3000/ECDICT) · [ECDICT license](Maccy/Resources/Lexicons/ECDICT-LICENSE.txt)
