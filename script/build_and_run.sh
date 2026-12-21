#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
mode="${1:-run}"
app="$PWD/.build/Build/Products/Debug/Knife.app"

case "$mode" in
    run|--verify|--debug|--logs|--telemetry) ;;
    *) echo "Usage: $0 [--verify|--debug|--logs|--telemetry]" >&2; exit 2 ;;
esac

if pgrep -x Knife >/dev/null; then
    swift -e '
        import AppKit
        let builds = CommandLine.arguments.dropFirst().map { URL(fileURLWithPath: $0).standardizedFileURL }
        let copies = NSRunningApplication.runningApplications(withBundleIdentifier: "dev.dongmin.Knife")
        for app in copies {
            guard let url = app.bundleURL, builds.contains(url.standardizedFileURL), app.terminate() else {
                print("Quit the other copy of Knife first.")
                exit(1)
            }
        }
        let deadline = Date().addingTimeInterval(4)
        while copies.contains(where: { !$0.isTerminated }) {
            guard deadline.timeIntervalSinceNow > 0 else {
                print("Close any open Knife menu or dialog and try again.")
                exit(1)
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
    ' "$app" "$PWD/.build/Build/Products/Release/Knife.app" "$PWD/dist/Knife.app"
fi

xcodebuild -quiet -project Knife.xcodeproj -scheme Knife -configuration Debug \
    -destination 'platform=macOS' -derivedDataPath .build build

if [[ "$mode" == --debug ]]; then
    exec lldb -- "$app/Contents/MacOS/Knife"
fi

/usr/bin/open "$app"
case "$mode" in
    --verify)
        sleep 1
        pgrep -x Knife >/dev/null
        echo "Running $app"
        ;;
    --logs) /usr/bin/log stream --info --style compact --predicate 'process == "Knife"' ;;
    --telemetry) /usr/bin/log stream --info --style compact --predicate 'subsystem == "dev.dongmin.Knife"' ;;
esac
