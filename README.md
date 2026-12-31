# Wird · وِرد

A small Mac app that keeps your tasks, your focus time and your adhkar in one window.

<img src="docs/wird.png" width="364" alt="The Wird window in light mode: a focus timer, a dhikr card and a task list"> <img src="docs/wird-dark.png" width="364" alt="The same window in dark mode">

## What it does

- **Focus timer.** Four tiles fill up as the session goes on. Pick 15, 25 or 45 minutes, or leave it open. The time left also shows in the menu bar.
- **Tasks.** Add them in English or Arabic, then press play to log time to one. Swipe left to delete (with undo) and right to complete, using the trackpad or the mouse.
- **Times and reminders.** Give a task a length, a time of day, or both. When it's due, it slides in at the corner with Start, Done and In 10 min.
- **Adhkar.** A card in Arabic that you tap to count. One also slides in every 30 minutes, hour or two hours, or never. Morning and evening adhkar only show at their times.
- **Tawakkul.** When you go to add a task, حَسْبِيَ اللَّهُ لَا إِلَهَ إِلَّا هُوَ عَلَيْهِ تَوَكَّلْتُ وَهُوَ رَبُّ الْعَرْشِ الْعَظِيمِ appears first.
- **Floating counter.** A small أَسْتَغْفِرُ اللَّهَ counter that stays above your other apps. Turn it on from the ··· menu, click it to count and drag it anywhere. It shows all the dhikr you've said today. From maghrib on Thursday until maghrib on Friday it becomes اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ. Maghrib is worked out offline for the main city of your time zone, so it can be some minutes off elsewhere.
- **Dhikr history.** Click the year at the bottom and a square for every day drops down, coloured by how much dhikr you said. Point at one to see its count.
- **Your year.** A strip at the bottom shows your focus hours for each month, starting with 2027.
- **Widgets.** Tasks and timer in three sizes, and an hourly dhikr in two. Tick off a task, start it or count a dhikr right from the widget.
- **Light and dark.** Switch with the sun or moon button, or have it match your Mac from the ··· menu. The same menu switches dhikr counts between ١٢٣ and 123.

Everything is saved on your Mac, in `~/Library/Application Support/Wird`. There's no account, and the app never goes online.

<img src="docs/widgets.png" width="750" alt="The Wird widgets in light and dark mode">

## Install

**[Download Wird for Mac](https://github.com/autonomyowner/wird-/releases/latest/download/Wird.dmg)**

It works on Apple silicon and Intel Macs with macOS 14 or later. Open the file and drag Wird into Applications.

Wird isn't notarized by Apple yet, so macOS blocks it the first time you open it. To allow it:

- **macOS 15 or later:** try to open Wird and close the message. Then go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.
- **macOS 14:** right-click Wird in Applications, choose **Open**, then **Open** again.

You only do this once per download. Wird doesn't update itself, so come back here for new versions.

Reminders only appear while Wird is open. To add a widget, open Wird once, right-click the desktop, choose **Edit Widgets** and search for Wird.

### Build it yourself

You need macOS 14 or later and Xcode.

```sh
git clone https://github.com/autonomyowner/wird-.git
cd wird-
./build.sh
open Wird.app
```

To keep it, drag `Wird.app` into Applications. To make the download, run `./release.sh`.

## Shortcuts

| Keys | Action |
| --- | --- |
| Control + Option + T | Open Wird from any app, ready for a new task |
| Command + N | New task |
| Command + Return | Start or pause the timer |
| Command + W or Esc | Hide the window |

## Change it

It's written in Swift and SwiftUI with no other dependencies.

| File | What's in it |
| --- | --- |
| `Shared/Adhkar.swift` | The adhkar and their sources. Add a line to add your own. |
| `Shared/Theme.swift` | Colours and animation |
| `Sources/Views.swift` | The main window |
| `Sources/History.swift` | The dhikr history |
| `Sources/TimeEditor.swift` | The time picker and the reminder card |
| `Sources/Popup.swift` | The cards that slide in |
| `Sources/Counter.swift` | The floating counter |
| `Sources/Friday.swift` | When Friday starts and ends |
| `Sources/Swipe.swift` | Swipe gestures |
| `Sources/FocusTimer.swift` | The timer |
| `Sources/Store.swift` | Saving and progress |
| `Shared/WidgetBridge.swift` | How the app and widgets share data |
| `Widget/` | The widgets |

Run `./test.sh` to check swiping, timing, reminders and saving. It uses temporary data, so your own list isn't touched.

If you find a mistake in a dhikr or its source, please open an issue.
