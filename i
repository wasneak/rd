#!/bin/sh
# Mac + Linux:  curl -fsSL https://wasneak.github.io/rd/i | bash
# Asks for the page password, unlocks the setup files and runs the right one.
# With no keyboard attached, pass it in as RD_PASSWORD.
main() {
  set -eu
  base="${RD_BASE:-https://wasneak.github.io/rd}"
  case "$(uname -s)" in
    Darwin) run=setup-client-mac.sh ;;
    Linux)  run=setup-client-linux.sh ;;
    *) echo "Mac or Linux only. On Windows, in PowerShell:  irm $base/w | iex" >&2; exit 1 ;;
  esac
  command -v bash >/dev/null || { echo "bash is required" >&2; exit 1; }
  enc="enc -aes-256-cbc -pbkdf2 -iter 600000 -md sha256 -pass env:RD_PW"
  echo x | RD_PW=x openssl $enc >/dev/null 2>&1 \
    || { echo "openssl is missing or too old here; install or update it and try again" >&2; exit 1; }

  dir=$(mktemp -d)
  trap '{ stty echo </dev/tty; } 2>/dev/null || true; rm -rf "$dir"' EXIT
  trap 'exit 130' INT TERM
  if command -v curl >/dev/null; then curl -fsSL "$base/setup.enc" -o "$dir/setup.enc"
  else wget -qO "$dir/setup.enc" "$base/setup.enc"; fi || { echo "couldn't download $base/setup.enc" >&2; exit 1; }

  # stdin is this script when piped, so read from the real keyboard.
  if (: </dev/tty) 2>/dev/null; then tty=/dev/tty; else tty=/dev/null; fi
  tries=0
  while :; do
    if [ -n "${RD_PASSWORD:-}" ]; then pw=$RD_PASSWORD
    elif [ "$tty" = /dev/tty ]; then
      printf 'Setup password: ' >/dev/tty
      stty -echo </dev/tty; IFS= read -r pw </dev/tty || pw=; stty echo </dev/tty
      echo >/dev/tty
    else echo "no keyboard to ask for the password; set RD_PASSWORD" >&2; exit 1; fi
    if RD_PW="$pw" openssl $enc -d -in "$dir/setup.enc" -out "$dir/setup.tgz" 2>/dev/null \
       && tar -xzof "$dir/setup.tgz" -C "$dir" 2>/dev/null; then break; fi
    echo "wrong password" >&2
    tries=$((tries + 1))
    if [ -n "${RD_PASSWORD:-}" ] || [ "$tries" -ge 3 ]; then exit 1; fi
  done
  unset pw RD_PASSWORD
  if [ -n "${RD_CHECK:-}" ]; then [ -s "$dir/$run" ] && echo "unlocked $run"; exit; fi   # used by the tests
  bash "$dir/$run" <"$tty"
}
main
