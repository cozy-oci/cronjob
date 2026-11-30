#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
script="$script_dir/mac-disk-cleanup.sh"

eval "$(sed -n '/^df_gb()/,/^}/p' "$script")"
eval "$(sed -n '/^size_to_gb()/,/^}/p' "$script")"
eval "$(sed -n '/^clean_app_caches()/,/^}/p' "$script")"
eval "$(sed -n '/^empty_trash()/,/^}/p' "$script")"

# The data volume under HOME must be measured, not macOS's sealed root volume.
df() {
  [[ "$1" == -Pk && "$2" == "$HOME" ]]
  printf 'Filesystem 1024-blocks Used Available Capacity Mounted on\n'
  printf '/dev/disk3s5 11718750 9765625 1953125 83%% /System/Volumes/Data\n'
}
[[ "$(df_gb)" == '사용 10.0GB · 여유 2.0GB · 사용률 83%' ]]
[[ "$(size_to_gb '5000MB')" == '5.0GB' ]]
[[ "$(size_to_gb '1GiB')" == '1.1GB' ]]

fixture=$(mktemp -d)
trap 'sudo -n rm -rf -- "$fixture" 2>/dev/null || rm -rf -- "$fixture"' EXIT
home="$fixture/home"
app="$home/Library/Application Support/Slack"
mkdir -p "$home/.hidden/.nested" "$app/Cache/.nested" "$app/Service Worker/CacheStorage" "$fixture/outside"
touch "$home/.hidden/.nested/empty" "$app/Cache/.nested/empty" "$app/Service Worker/CacheStorage/state" "$fixture/outside/keep"
printf old > "$home/.hidden/.nested/stale"
touch -t 202001010000 "$home/.hidden/.nested/stale"
printf recent > "$home/.hidden/.nested/recent"
ln -s "$fixture/outside" "$app/GPUCache"

audit=$(HOME="$home" /bin/bash "$script" --audit)
[[ "$audit" == *'.hidden/.nested/empty'* && "$audit" == *'.hidden/.nested/stale'* ]]
[[ "$audit" != *'.hidden/.nested/recent'* ]]
[[ -f "$app/Cache/.nested/empty" && ! -e "$home/cronjob" ]]

log() { :; }
pgrep() { return "$mock_pgrep_status"; }
lsof() { return "$mock_lsof_status"; }
mock_lsof_status=1
mock_pgrep_status=0
HOME="$home" clean_app_caches Slack
[[ -f "$app/Cache/.nested/empty" ]]
mock_pgrep_status=2
HOME="$home" clean_app_caches Slack
[[ -f "$app/Cache/.nested/empty" ]]
mock_pgrep_status=1
mock_lsof_status=0
HOME="$home" clean_app_caches Slack
[[ -f "$app/Cache/.nested/empty" ]]
mock_lsof_status=1
HOME="$home" clean_app_caches Slack
[[ -d "$app/Cache" && ! -e "$app/Cache/.nested/empty" ]]
[[ -f "$app/Service Worker/CacheStorage/state" && -f "$fixture/outside/keep" ]]
[[ -f "$home/.hidden/.nested/empty" && -f "$home/.hidden/.nested/stale" ]]

mkdir -p "$fixture/trash/ordinary"
if [[ "$(uname -s)" == Darwin ]] && sudo -n true 2>/dev/null; then
  sudo -n mkdir "$fixture/trash/root-owned"
fi
empty_trash "$fixture/trash"
[[ ! -e "$fixture/trash/ordinary" ]]
[[ ! -e "$fixture/trash/root-owned" ]]
