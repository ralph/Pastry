#!/bin/bash
# Tests the `pastry` command of a built, sandboxed app from outside, which the unit tests can't do:
#   xcodebuild -project Pastry.xcodeproj -scheme Pastry -derivedDataPath build/cli build CODE_SIGN_IDENTITY=- \
#       CODE_SIGN_ENTITLEMENTS=Pastry/Pastry-AppStore.entitlements PRODUCT_BUNDLE_IDENTIFIER=de.rvdh.Pastry.clitest
#   PastryTests/test-cli.sh build/cli/Build/Products/Debug/Pastry.app
# With a bundle identifier of its own, the build has its own container. The script refuses the real one, because it
# writes a history into it. It never starts the app itself, only the command.
app=$(cd "${1:?usage: test-cli.sh <app>}" && pwd) || exit 64
id=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$app/Contents/Info.plist")
case $id in *.clitest) ;; *) echo "$id could be the real history. Build with PRODUCT_BUNDLE_IDENTIFIER=….clitest." >&2; exit 64 ;; esac
entitlements=$(codesign -d --entitlements - --xml "$app" 2>/dev/null)
# To run unit tests, Xcode signs the app so that it can read every file. Such a build proves nothing here.
case $entitlements in *testmanagerd*) echo "This build is from unit tests. Use one from \`xcodebuild build\`." >&2; exit 64 ;; esac

failures=0
work=$(mktemp -d "$HOME/pastry tést.XXXXXX") || exit 1
history="$HOME/Library/Containers/$id/Data/Library/Application Support/Pastry"
cleanup() {
    cd / && rm -rf "$work"
    rm -f "$history/history.sqlite"
    rm -f "$history/command-line-access"
}
trap cleanup EXIT
cd "$work" || exit 1

check() { # check <what> <expected> <actual>
    if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: expected [$2], got [$3]"; failures=$((failures + 1)); fi
}

ln -s "$app/Contents/Resources/pastry" pastry
PATH="$work:$PATH"

case $entitlements in *app-sandbox*) sandboxed=yes ;; *) sandboxed=no ;; esac
check "sandboxed" yes $sandboxed
check "help" 0 "$(pastry --help >h; echo $?)"
check "no arguments show the help" 0 "$(pastry | cmp - h; echo $?)"
check "version" "pastry" "$(pastry --version | cut -d' ' -f1)"
check "unknown command" 64 "$(pastry typo 2>/dev/null; echo $?)"
check "single dash is no app launch" 64 "$(pastry -v 2>/dev/null; echo $?)"

mkdir -p "$history" && rm -f "$history/history.sqlite" "$history/command-line-access" && sqlite3 "$history/history.sqlite" <<'SQL' || exit 1
PRAGMA user_version = 1;
CREATE TABLE clip (id TEXT PRIMARY KEY NOT NULL, text TEXT NOT NULL, appName TEXT, appBundleURL TEXT, date REAL NOT NULL, rank INTEGER NOT NULL);
INSERT INTO clip VALUES ('E621E1F8-C36C-495A-93FC-0C247A3E6E5F', 'Größe' || char(10) || 'zwei', 'Terminal', NULL, 788000000, 2);
INSERT INTO clip VALUES ('E621E1F8-C36C-495A-93FC-0C247A3E6E50', 'curl example', 'Safari', NULL, 787000000, 1);
INSERT INTO clip VALUES ('E621E1F8-C36C-495A-93FC-0C247A3E6E51', hex(zeroblob(1000000)), 'Notes', NULL, 786000000, 0);
SQL
before=$(shasum "$history/history.sqlite")

check "off until it is allowed" "1 1" "$(pastry list 2>e >o; echo $?) $(grep -c 'Settings… › Command Line Tool' e)"
check "nothing printed while it is off" "" "$(cat o)"
: >"$history/command-line-access"
check "list" 3 "$(pastry list | wc -l | tr -d ' ')"
check "search" "2" "$(pastry search curl safari | cut -d' ' -f1)"
check "show is unchanged" "$(printf 'Größe\nzwei' | shasum)" "$(pastry show 1 | shasum)"
check "show by id" "curl example" "$(pastry show e621e1f8-c36c-495a-93fc-0c247a3e6e50)"
check "json" "3 E621E1F8-C36C-495A-93FC-0C247A3E6E5F" "$(pastry list --json | /usr/bin/python3 -c 'import json,sys; r=json.load(sys.stdin); print(r["total"], r["clippings"][0]["id"])')"
check "no such clipping" 1 "$(pastry show 4 2>/dev/null; echo $?)"
check "the reader stops" 0 "$(pastry --help | head -1 >/dev/null; echo "${PIPESTATUS[1]}")"
# Nobody reads from the pipe, so the command waits with half of its output written.
mkfifo pipe && exec 3<>pipe
pastry show 3 >pipe & stuck=$!
sleep 1; kill $stuck; (sleep 5; kill -9 $stuck 2>/dev/null) &
wait $stuck 2>/dev/null
check "can be ended while nobody reads" 143 $?
exec 3>&-
check "the history is unchanged" "$before" "$(shasum "$history/history.sqlite")"
# Even one that allows everything. Only the message is ours; the app cannot start there.
check "in an agent's sandbox" "1 1" "$(sandbox-exec -p '(version 1)(allow default)' pastry --help 2>e >/dev/null; echo $?) $(grep -c "run it outside" e)"
check "through a link to the executable" 64 "$(ln -s "$app/Contents/MacOS/Pastry" direct; ./direct list >/dev/null 2>&1; echo $?)"

[ $failures = 0 ] && echo "All passed." || { echo "$failures failed."; exit 1; }
