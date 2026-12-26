# Changelog

## Unreleased

- Fixed: opening Memory hid the sidebar and scrolled the app list, so the first apps were out of view.
- Fixed: closing System Settings also closed Silky's window while Settings was open.
- Report uses the same plain language as Tune-Up. Storage warns when less than 60 GB is free, unless the disk itself is smaller than 60 GB and still mostly free.
- `silky clean --recommended`, `silky apps remove` and `silky trash --empty` ask before changing anything. Add `--yes` to skip the question.
- README: Apple Silicon and macOS 14 at the top, how to put `silky` on the Terminal path, and that macOS may ask for folder access again after an update.

## 1.3.2

- Fixed: Uninstall Apps now ignores upper and lower case when it recognises Apple's apps, so an app posing as one can't put Apple's files in the Trash.

## 1.3.1

- Uninstall Apps lists every file that will go to the Trash before you confirm.
- Fixed: an app with a specially chosen name could make Silky treat a whole Library folder as its leftovers.

## 1.3.0

- Updates: Silky tells you when a new version is out and installs it with one click. You can turn the daily check off.
- Large files: lists files of 500 MB or more in your home folder.
- Uninstall Apps: removes an app together with its settings and leftover files. Everything goes to the Trash.
- Memory: lists apps you haven't used for 4 hours and quits them together. Background programs can be stopped too.
- Alerts: a notification when less than 20 GB is free. Off until you turn it on.
- Clean Up can empty the Trash, and finds old temporary files and more caches (VS Code, Slack, Discord, iPhone updates, AI models, pnpm).
- On the command line, `silky clean --old-files` is now `silky clean --files`.

## 1.2.0

- Clean Up finds old files: forgotten downloads, installers and Desktop items. You pick them yourself, and they go to the Trash.
- Clean Up also lists app logs.
- A Get Started screen walks through setup the first time Silky opens.
- Silky says when macOS is blocking a folder and opens the right settings page. Before, those results were silently missing.
- A full guide: install, setup, permissions, every screen and fixing problems.

## 1.1.0

First public release.

- Separate power modes for battery and power adapter, with recommended settings in one click.
- Clean Up: old builds and caches with their sizes. Nothing is deleted until you confirm.
- Memory: the apps using the most, with Quit buttons.
- Tune-Up: Spotlight, login items, visual effects, Apple Intelligence, storage and more.
- Keep Awake for long tasks while plugged in.
- One-command install, update and uninstall. No developer tools needed.

If you used the private 1.0 version:

- `silky mode performance` now changes only the power source in use. Add `--source ac` for the old behaviour.
- Performance no longer raises the GPU memory limit. Use `silky gpu 75`, or add `--vram-pct 75`.
- Balanced now uses Apple's sleep default of 1 minute after the display turns off, not 10.
- The password-free rule from 1.0 allowed more than intended. Click Update in the menu, or run `silky permissions install`, to replace it.
