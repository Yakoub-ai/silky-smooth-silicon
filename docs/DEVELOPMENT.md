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

`tests/lint.sh` checks the shell scripts with ShellCheck (`brew install shellcheck`).

## What runs on GitHub

| Workflow | When | What it does |
| --- | --- | --- |
| Tests | A change to the code, on `main` or in a pull request | Checks the scripts on Linux, then tests, builds and installs on macOS 15 and 26 |
| Release | A `v*` tag | Builds and publishes a commit that already passed Tests, then runs Install check |
| Install check | After a release, or by hand | Installs the published release on a clean Mac with the line from the README |

GitHub retired the `macos-14` runner on 2 November 2026, so Tests and Install check cannot run on macOS 14. Releases stay built for macOS 14, and that version stays untested.
| Security | Every Monday, or by hand | Looks for vulnerabilities in the app and the workflows with CodeQL. Results are in the Security tab |

Mac runners are slow to get, so they're used sparingly: changes to the documentation start nothing, a newer push cancels the run it replaces, and a commit is tested only once.

The app has no outside packages. Dependabot checks the GitHub Actions used here every week. The workflows use only actions made by GitHub, by version tag (`@v7`), because Dependabot sends no vulnerability alerts for actions pinned to a commit.

GitHub pauses weekly workflows in a public repository after 60 days without activity. If that happens, turn Security back on in the Actions tab.

## Make a release

1. Set `SILKY_VERSION` in `cli/lib/common.sh`. It's the only place the version is written.
2. Add a section with the same number to `CHANGELOG.md`. It becomes the release notes.
3. Commit and push to `main`, then wait for Tests to pass.
4. Push a tag for the same commit: `git tag v1.4.0 && git push origin v1.4.0`.

GitHub builds and publishes it, then installs it on a clean Mac as a last check. If you pushed the tag too early, re-run Release once Tests has passed. Installed copies notice within a day.

Updates are only as safe as the GitHub account: the checksum catches damaged downloads, not a release published by someone else. Use two-factor authentication on every account that can push here. Signing with an Apple Developer ID would let Silky also check who made an update.

Without a paid Apple Developer ID, macOS blocks the disk image the first time, and may ask for folder access again after each update. With one, set the two variables described in `scripts/package.sh` to sign and notarize.
