#!/bin/bash
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Usage: .github/windows_ruby.sh ARCH CACHE
#
# Makes the Ruby .github/windows_ruby.env pins for ARCH (x64 or arm64)
# ready under the folder CACHE, and prints its bin folder. It downloads
# the archive once, refuses it unless its SHA-256 is the pinned one,
# unpacks it into CACHE/<the SHA-256's first 16 digits>, which later runs
# reuse, and refuses a Ruby whose RbConfig::CONFIG["ruby_version"] is not
# the pinned one. The folder's name is short because Bundler clones a gem
# from git, as lota fuse does Fledge, into the Ruby's own gem folder, and
# Git for Windows cannot write a clone's pack files under a path of more
# than 260 characters (MAX_PATH): with the whole SHA-256 in the path, a
# clone of Fledge failed with "Filename too long" on Windows. The Windows
# jobs (.github/actions/windows-ruby), the Windows checks
# (.github/windows_checks.sh), and the pre-push hook on Windows
# (.githooks/pre-push) all take their Ruby from here.
#
# The caller puts the bin folder first on PATH. A shell script runs
# RubyGems as ruby tasks/gem_command.rb, since this Ruby's command for it
# is gem.cmd, and a shell could find another Ruby's under the name gem.
set -euo pipefail
arch=${1:?usage: windows_ruby.sh ARCH CACHE}
cache=${2:?usage: windows_ruby.sh ARCH CACHE}
here=$(cd "$(dirname "$0")" && pwd)

value() {
  local line
  line=$(grep -E "^${arch}_$1=" "$here/windows_ruby.env" | tail -1) || true
  [ -n "$line" ] || { echo "windows_ruby.sh: windows_ruby.env names no ${arch}_$1" >&2; exit 1; }
  echo "${line#*=}"
}
url=$(value url)
sha256=$(value sha256)
ruby_version=$(value ruby_version)

# Each run unpacks into a folder of its own and renames it into place,
# so two runs at once never see half a Ruby.
home="$cache/${sha256:0:16}"
if [ ! -d "$home" ]; then
  mkdir -p "$cache"
  work=$(mktemp -d "$cache/.unpack.XXXXXX")
  trap 'rm -rf "$work"' EXIT
  echo "windows_ruby.sh: downloading $url" >&2
  curl --fail --location --silent --show-error --retry 3 --connect-timeout 30 --max-time 600 -o "$work/ruby.tar.gz" "$url"
  actual=$(sha256sum "$work/ruby.tar.gz" | cut -d' ' -f1)
  if [ "$actual" != "$sha256" ]; then
    echo "windows_ruby.sh: $url has SHA-256 $actual, not the pinned $sha256" >&2
    exit 1
  fi
  mkdir "$work/ruby"
  tar -xzf "$work/ruby.tar.gz" -C "$work/ruby" --strip-components=1
  # Another run may have put the same Ruby in place first.
  if ! mv -T "$work/ruby" "$home" && [ ! -d "$home" ]; then
    echo "windows_ruby.sh: cannot move $url's Ruby into $home" >&2
    exit 1
  fi
fi

bin="$home/bin"
actual=$("$bin/ruby.exe" -e 'print RbConfig::CONFIG["ruby_version"]')
if [ "$actual" != "$ruby_version" ]; then
  echo "windows_ruby.sh: $url is Ruby $actual, not the pinned $ruby_version" >&2
  exit 1
fi
echo "$bin"
