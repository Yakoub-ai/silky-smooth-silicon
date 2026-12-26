#!/usr/bin/env bash
# Clean Up: caches. To add one, add a silky_cache line to the list below.

# silky_cache <path> <recommended> <title> <note> [process that must be closed]
silky_cache() {
  [ -d "$1" ] && [ ! -L "$1" ] && silky_plain_path "$1" || return 0
  [ -n "$(ls -A "$1" 2>/dev/null | head -n 1)" ] || return 0
  _blocker=""
  if [ -n "${5:-}" ] && silky_running "$5"; then _blocker="$5"; fi
  printf '%s\t%s\tcaches\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$_blocker"
}

silky_cache_candidates() {
  _lib="${HOME}/Library"
  _c="${_lib}/Caches"
  _support="${_lib}/Application Support"
  silky_cache "$_lib/Developer/Xcode/DerivedData" 1 "Xcode build data" "Xcode rebuilds it. The next build is slower." Xcode
  silky_cache "$_lib/Developer/CoreSimulator/Caches" 1 "Simulator caches" "Recreated when a simulator starts." Simulator
  silky_cache "$_lib/Developer/Xcode/iOS DeviceSupport" 0 "Xcode device support" "Copied again when you next connect that device." Xcode
  silky_cache "${HOME}/.npm/_cacache" 1 "npm downloads" "Downloaded again when needed."
  silky_cache "${HOME}/.npm/_logs" 1 "npm logs" "Old install logs."
  silky_cache "$_c/Yarn" 1 "Yarn downloads" "Downloaded again when needed."
  silky_cache "${HOME}/.bun/install/cache" 1 "Bun downloads" "Downloaded again when needed."
  silky_cache "$_c/pip" 1 "pip downloads" "Downloaded again when needed."
  silky_cache "${HOME}/.cache/pip" 1 "pip downloads" "Downloaded again when needed."
  silky_cache "${HOME}/.cache/uv" 1 "uv downloads" "Downloaded again when needed."
  silky_cache "$_c/Homebrew" 1 "Homebrew downloads" "Installed apps are not affected."
  silky_cache "$_c/CocoaPods" 1 "CocoaPods downloads" "Downloaded again when needed."
  silky_cache "$_c/org.swift.swiftpm" 1 "Swift package downloads" "Downloaded again when needed."
  silky_cache "$_c/go-build" 1 "Go build cache" "Rebuilt by your next build."
  silky_cache "${HOME}/.cargo/registry/cache" 1 "Cargo downloads" "Downloaded again when needed."
  silky_cache "${HOME}/.gradle/caches" 0 "Gradle caches" "Large to download again."
  silky_cache "$_lib/Logs" 0 "App logs" "Activity and crash logs. Useful only when something goes wrong."
  silky_cache "$_c/ms-playwright" 0 "Playwright browsers" "Run 'playwright install' to get them back."
  silky_cache "$_c/Google/Chrome" 0 "Chrome cache" "Sites load slower at first. Logins and history stay." "Google Chrome"
  silky_cache "$_c/BraveSoftware" 0 "Brave cache" "Sites load slower at first. Logins and history stay." "Brave Browser"
  silky_cache "$_c/Firefox" 0 "Firefox cache" "Sites load slower at first. Logins and history stay." firefox

  silky_cache "$_support/Code/Cache" 1 "VS Code cache" "Recreated when you open it." Code
  silky_cache "$_support/Code/CachedData" 1 "VS Code compiled files" "Recreated when you open it." Code
  silky_cache "$_support/Slack/Cache" 1 "Slack cache" "Recreated when you open it." Slack
  silky_cache "$_support/discord/Cache" 1 "Discord cache" "Recreated when you open it." Discord
  silky_cache "$_lib/iTunes/iPhone Software Updates" 1 "iPhone update files" "Downloaded again when needed."
  silky_cache "$_lib/iTunes/iPad Software Updates" 1 "iPad update files" "Downloaded again when needed."
  silky_cache "${HOME}/.cache/huggingface" 0 "Hugging Face models" "AI models. Large to download again."
  silky_cache "$_lib/pnpm/store" 0 "pnpm packages" "Downloaded again when needed."

  # Everything else is only ever offered, never recommended. Skipped entirely:
  # Apple's own caches, and JetBrains/Google IDE folders, which keep local
  # file history inside Caches.
  for _d in "$_c"/*; do
    case "$(basename "$_d")" in
      com.apple.*|JetBrains|Google|CloudKit|GeoServices|FamilyCircle|GameKit|PassKit|Animoji) continue ;;
      Yarn|pip|Homebrew|CocoaPods|org.swift.swiftpm|go-build|ms-playwright|BraveSoftware|Firefox) continue ;;
    esac
    silky_cache "$_d" 0 "$(basename "$_d")" "App cache. Quit the app first; most apps rebuild it."
  done
}
