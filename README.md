<img src="assets/icon-512.png" width="96" alt="Lowgear icon: a tortoise whose shell is a gauge in low gear" align="right">

# Lowgear

A menu bar app for Apple Silicon Macs that keeps long-running background work, like dev servers and code indexers, on the **efficiency cores**. The performance cores stay free for what you're actually doing.

Set it once with rules ("anything running `craco start`", "`gitnexus analyze`") and Lowgear moves matching processes as they appear, plus whatever they start. Quitting Lowgear puts everything back.

![Lowgear: the menu bar panel with a dev server, its worker and a TypeScript watcher on the efficiency cores, the busiest processes below, and the Dev servers and Indexers profiles switched on.](preview.png)

## Why

macOS has no CPU affinity setting. What it has is a **background band**: a process in it runs only on the efficiency cores and gets throttled disk access. It's the same treatment Time Machine and Spotlight get. `taskpolicy -b -p <pid>` puts one process there by hand, but the setting is lost when the process restarts. Lowgear keeps applying your rules, so it sticks.

Good fits: dev servers between checks, file watchers, indexers, long test runs you aren't waiting on.
Bad fits: anything you're watching, like a build you're waiting for, your editor or your browser. Efficiency cores are slow, and most Macs have only 2–4 of them.

## What you get

- **Menu bar:** a tortoise with the number of processes on the efficiency cores. Click it for:
  - what's on the efficiency cores now, with CPU % and the rule that put it there. The hare button puts one back on all cores.
  - your busiest processes. The tortoise menu sends one to the efficiency cores now, or adds a rule so it always goes there.
  - profiles you can switch on and off, plus a Pause switch.
- **Rules window:** profiles of rules. Each rule is a regular expression matched against the command line, process name or path. A rule can include the matched process's children (workers, compilers, helpers), and a profile can apply only on battery. Each rule shows which running processes it matches as you type.

  ![The rules window: profiles on the left, rules with their patterns and live matches on the right.](assets/rules.png)
- **Starter profiles:**
  - Dev servers: Create React App / CRACO, webpack dev server, Vite, Next.js dev, Storybook
  - Indexers: GitNexus analyze, `tsc --watch`

## What it does and doesn't do

- It only moves **your own** processes. It runs without administrator rights, which can't move other users' or system processes.
- It changes nothing but scheduling priority (`setpriority(PRIO_DARWIN_PROCESS, …, PRIO_DARWIN_BG)`).
- Quit, Pause, or being killed puts every process it moved back on all cores.
- No network access, no telemetry, no helper tool.
- It scans your processes every 3 seconds, which costs well under 1% of one core.
- A shell running a script (`zsh -c "…"`) never matches on its command text, so a command that merely *mentions* `craco start` doesn't get moved. The dev server that script starts still matches.
- Some apps, browsers and Electron apps especially, set their own thread priorities. Moving them works only partly.

Settings live in `~/Library/Application Support/Lowgear/config.json`.

## Install

Download `Lowgear.zip` from [Releases](../../releases), unzip it, and move `Lowgear.app` to Applications. The app is open source and signed ad hoc, not notarized. The first time, macOS will say it can't verify the developer. Open **System Settings → Privacy & Security** and click **Open Anyway**.

Or build it yourself (Xcode command line tools, macOS 14 or later):

```sh
git clone https://github.com/ReidenXerx/lowgear && cd lowgear
scripts/bundle.sh --install     # builds build/Lowgear.app and copies it to /Applications
```

Turn on **Open at login** in the menu to start it automatically.

## Development

```sh
swift test                                  # rule matching, child handling, restore logic
swift build && .build/debug/Lowgear         # run from the terminal
.build/debug/Lowgear --snapshot /tmp/out    # draw the menu and rules window to PNGs; changes nothing
```

`LowgearCore` has the logic with no UI: rules, matching, planning and the system calls. `Lowgear` is the SwiftUI menu bar app.

## Uninstall

Quit Lowgear from its menu, which puts every process back. Then delete `/Applications/Lowgear.app` and `~/Library/Application Support/Lowgear`.

## License

Apache-2.0
