#!/bin/bash
# Fast checks for the blocking scripts. Changes nothing on the Mac: the Wi-Fi
# helper runs in its test mode, and the list builder runs on sample text.
#   blocking/test.sh
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
fails=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }

# --- list builder rules ---
T=$(mktemp -d)
sed -n '/^SAFE_ROOTS=/,/^}/p' "$HERE/build-filters.sh" > "$T/f.sh"
printf '0.0.0.0 www.Bad.example # note\n*.sub.bad.example\nok.google.com\nfoo.blogspot.com\nblogspot.com\nx.blogspot.de\n! comment\nseen.example\n' > "$T/in.txt"
printf '||seen.example^\n' > "$T/prev.txt"
out=$(bash -c "source '$T/f.sh'; collapse '$T/prev.txt' < '$T/in.txt'")
check "lists: hosts lines, case and www are cleaned" '[[ $out == *"||bad.example^"* ]]'
check "lists: a name under a listed parent is dropped" '[[ $out != *"sub.bad.example"* ]]'
check "lists: safe sites are never blocked" '[[ $out != *google* ]]'
check "lists: shared platforms keep only the subdomain" '[[ $out == *"||foo.blogspot.com^"* && $out != *"||blogspot.com^"* ]]'
check "lists: a name in an earlier file isn't repeated" '[[ $out != *seen.example* ]]'

# --- curated list ---
cur=$(bash -c "source '$T/f.sh'; collapse < '$HERE/curated.txt'")
check "curated: AI companion and gooning sites become rules" '[[ $cur == *"||nomi.ai^"* && $cur == *"||coomer.su^"* && $cur == *"||chaturbate.com^"* ]]'
printf "nsfw.oisd.nl\n" > "$T/o.txt"
obs=$(bash -c "source '$T/f.sh'; collapse < '$T/o.txt'")
check "lists: the list sources themselves are never blocked" '[[ -z $obs ]]'
check "lists: downloads skip the family DNS that blocks a source" 'grep -q -- "--doh-url https://1.1.1.1/dns-query" "$HERE/build-filters.sh"'
check "curated: no safe site slips in" '[[ $cur != *google* && $cur != *github.com* && $cur != *slack.com* ]]'
check "curated: build-filters reads it in adult-1" 'grep -q "^STAGE_1=\"file://\$HERE/curated.txt" "$HERE/build-filters.sh"'
check "curated: install and the app bundle carry it" 'grep -q "curated.txt" "$HERE/lookout-blocking.sh" && grep -q "curated.txt" "$HERE/../mac/build_app.sh"'

# --- list builder downloads ---
# A fake curl: file:// works, every web download fails.
mkdir -p "$T/bin" "$T/bf"
printf '#!/bin/bash\nfor a; do u=$a; done\n[[ $u == file://* ]] && exec cat "${u#file://}"\nexit 6\n' > "$T/bin/curl"
chmod +x "$T/bin/curl"
{ echo "! adult-1: 4 of 4 public lists."; for i in $(seq 1 2000); do echo "||site$i.example^"; done; } > "$T/bf/adult-1.txt"
cp "$T/bf/adult-1.txt" "$T/bf/adult-1.before"
PATH="$T/bin:$PATH" "$HERE/build-filters.sh" "$T/bf" > /dev/null
check "lists: every download fails: adult-1 keeps its last good file" 'cmp -s "$T/bf/adult-1.txt" "$T/bf/adult-1.before"'
rm -f "$T"/bf/*
PATH="$T/bin:$PATH" "$HERE/build-filters.sh" "$T/bf" > /dev/null
check "lists: first build with every download failing still blocks the curated sites" 'grep -q "^||nomi.ai^" "$T/bf/adult-1.txt"'

# --- health check: turning back on after it switched the filter off ---
# do_health and do_on run with the Mac's commands stubbed. Lookups fail on
# the first try, the way Tailscale DNS skipped the filter on 2026-12-14.
sed -n '/^do_on() {/,/^}/p; /^do_health() {/,/^}/p' "$HERE/lookout-blocking.sh" > "$T/h.sh"
health() {
    bash -c '
        ROOT=$1; STATE=$1/health.state; BACKUP=$1/dns-before.txt
        need_root() { :; }; say() { :; }; notify_user() { :; }; flush_dns() { :; }; sleep() { :; }
        answering() { :; }; services() { echo Wi-Fi; }
        networksetup() { [[ ${3:-} == 127.0.0.1 ]] && touch "$ROOT/on"; return 0; }
        filter_on() { [[ -f $ROOT/on ]]; }; do_off() { rm -f "$ROOT/on"; }
        healthy() { [[ -f $ROOT/healthy ]]; }
        source "$ROOT/h.sh"; do_health' _ "$T" > /dev/null
}
rm -f "$T/on" "$T/healthy"; printf 'fails=0\nauto_off=1\n' > "$T/health.state"
health
check "health: a failed switch back on keeps retrying" 'grep -q "^auto_off=1" "$T/health.state" 2>/dev/null'
touch "$T/healthy"; health
check "health: retries until a filtered lookup works" '[[ -f $T/on && ! -f $T/health.state ]]'

# --- timeouts ---
source "$HERE/common.sh"
start=$SECONDS; with_timeout 1 sleep 5; rc=$?
check "a hung command is killed by its timeout" '[[ $rc -ne 0 && $((SECONDS - start)) -le 3 ]]'

# --- Wi-Fi login helper ---
wifi() {
    WIFI_LOGIN_TEST=1 WIFI_LOGIN_DIR="$T/w" WIFI_LOGIN_LOG="$T/w.log" TEST_DEV=en0 TEST_SVC=Wi-Fi \
        TEST_ROUTER=10.0.0.1 TEST_NOW=${NOW:-1000000} "$HERE/wifi-login.sh" "$@"
}
mkdir -p "$T/w"; rm -f "$T/w/wifi-login.state"
out=$(TEST_FILTER_ON=no TEST_PROBE=login wifi)
check "wifi: does nothing while the filter is off" '[[ -z $out ]]'
out=$(TEST_FILTER_ON=yes TEST_ADGUARD_OK=no TEST_PROBE=login wifi)
check "wifi: a login page opens a window on the network's DNS" '[[ $out == *"WOULD: networksetup -setdnsservers Wi-Fi empty"* ]]'
out=$(TEST_PROBE=success TEST_HEALTHY=yes NOW=1000030 wifi)
check "wifi: logging in switches back to the filter" '[[ $out == *"setdnsservers Wi-Fi 127.0.0.1"* && $out == *"opened= "* ]]'
printf 'opened=1000000\nchecked=\nwindows=1000000\n' > "$T/w/wifi-login.state"
out=$(TEST_PROBE=login TEST_HEALTHY=no NOW=1000301 wifi)
check "wifi: after 5 minutes the filter comes back even without a login" '[[ $out == *"setdnsservers Wi-Fi 127.0.0.1"* && $out == *"opened= "* ]]'
printf 'opened=\nchecked=\nwindows="999000 999500 999900"\n' > "$T/w/wifi-login.state"
out=$(TEST_FILTER_ON=yes TEST_ADGUARD_OK=no TEST_PROBE=login wifi)
check "wifi: at most 3 windows an hour" '[[ $out != *"setdnsservers Wi-Fi empty"* ]]'
printf 'opened=1000000\nchecked=\nwindows=1000000\n' > "$T/w/wifi-login.state"
out=$(TEST_PROBE=success TEST_HEALTHY=no NOW=1000030 wifi)
check "wifi: logged in but filter dead: stays on the network's DNS" '[[ $(grep -c "setdnsservers Wi-Fi empty" <<< "$out") -eq 1 ]]'

rm -rf "$T"
echo; [[ $fails -eq 0 ]] && echo "All passed." || { echo "$fails failed."; exit 1; }
