# Developing Silky

You need macOS 14 or later on Apple Silicon and Apple's command line tools (`xcode-select --install`). Xcode isn't required, and there are no other dependencies.

```bash
./tests/run.sh              # all tests, in parallel, in about 10 seconds
./tests/run.sh clean apps   # some of them
./scripts/install.sh        # build and install your version
./scripts/package.sh        # build the release files in dist/
```

## How it fits together

**The `silky` command does the work; the app shows it.** Everything that deletes a file or changes a setting is a shell command, bundled inside the app. The app runs that command and reads its output. So the app and Terminal always do the same thing, and one set of tests covers both.

The exceptions are things only a running app can do: quitting apps, stopping background programs, Keep Awake, notifications and opening at login.

```text
cli/silky                 The command: help text and one line per subcommand
cli/lib/clean.sh          Clean Up: scans, checks and removes
cli/lib/clean-*.sh        What it looks for: builds, caches, files
cli/lib/apps.sh           Installed apps and uninstalling them
cli/lib/update.sh         Updates from GitHub
cli/lib/power.sh          Power modes and the GPU memory limit
cli/lib/setup.sh          The password-free rule, and uninstalling Silky
cli/lib/common.sh         Shared helpers, the Trash and the version number
app/Sources/SilkyCore/    Reading output and measurements. No user interface
app/Sources/SilkySmoothSilicon/
  AppModel*.swift         The app's state, one file per area
  *View.swift             One file per screen
app/Sources/SilkyChecks/  Tests for SilkyCore
scripts/, install.sh      Build, package and install
tests/                    Tests, with stand-ins for system commands
```

## Common changes

**Add a cache.** Add one line to the list in `cli/lib/clean-caches.sh`:

```bash
silky_cache "$_c/Example" 1 "Example cache" "Downloaded again when needed." "Example"
```

That is: the folder, whether it's ticked for people (`1` or `0`), its name, a note, and optionally the program that must be closed first. Tick it only if the app recreates everything in it.

**Add a kind of file.** Write a function in `cli/lib/clean-files.sh` that prints one row per item, and call it from `silky_clean_candidates`. Rows are separated by tabs: path, ticked, group, name, note, program to close. A new group also needs a check in `silky_clean_apply`, a case in `CleanItem.Group` and a section in `CleanView.swift`.

**Add a command.** Put it in a file in `cli/lib/`, add the file's name to the list in `cli/silky`, and add the command to the help text and the `case` at the end.

**Add a screen.** Add a case to `Pane` in `AppModel.swift`, a view file, and a line in `MainView.swift`.

## Rules worth keeping

- Personal files go to the Trash and are never ticked for people. Only things that can be recreated are deleted.
- Cleaning scans again and refuses any path the new scan doesn't list. Don't add a way around that.
- Ask for a permission only when someone uses the feature that needs it, and say why first.
- Keep to Bash 3.2, which is what macOS has.
- Nothing runs in the background except one check an hour. Readings update only while a window is open.

## Tests

Tests replace `pmset`, `sudo`, `osascript` and other system commands with the stand-ins in `tests/mocks`, and use a temporary home folder, so they never change your Mac. On GitHub, each change is also installed, updated and removed on clean virtual Macs, using the real Trash.

To check the screens, a debug build can draw them to image files:

```bash
swift build --package-path app
SILKY_CLI="$PWD/cli/silky" app/.build/debug/SilkySmoothSilicon --render /some/folder
```

## Make a release

1. Set `SILKY_VERSION` in `cli/lib/common.sh`. It's the only place the version is written.
2. Add a section with the same number to `CHANGELOG.md`. It becomes the release notes.
3. Commit, then push a tag: `git tag v1.4.0 && git push origin main v1.4.0`.

GitHub tests it, builds it and publishes it. Installed copies notice within a day.

Updates are only as safe as the GitHub account: the checksum catches damaged downloads, not a release published by someone else. Use two-factor authentication on every account that can push here. Signing with an Apple Developer ID would let Silky also check who made an update.

Without a paid Apple Developer ID, macOS blocks the disk image the first time, and may ask for folder access again after each update. With one, set the two variables described in `scripts/package.sh` to sign and notarize.
