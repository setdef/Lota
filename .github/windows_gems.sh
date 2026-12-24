#!/bin/bash
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Installs each gem named, unless it is there already, into the gems of the
# Ruby on PATH, without Bundler, whose Gemfile holds gems that Ruby would
# have to compile. It knows the gems Lota's Windows checks use: rice, which
# builds the extensions, at the version ext/lota/extconf.rb builds with;
# minitest; simplecov, which merges what the tests cover, and rubocop, since
# lib/lota/rubocop.rb ships in every platform's gem for a game's own
# RuboCop to load, both at the version Gemfile.lock locks; and
# desktop_input_lock, from its tag, as the Gemfile takes it. Run it with
# bash from the checkout's root.
set -eu
# This Ruby's RubyGems (tasks/gem_command.rb), from any folder.
gem_command=$(cygpath -m "$PWD/tasks/gem_command.rb")

install() {
  ruby "$gem_command" list --installed "$1" --version "$2" > /dev/null ||
    ruby "$gem_command" install "$1" --version "$2" --no-document
}

for name in "$@"; do
  case "$name" in
    rice) install rice 4.12.0 ;;
    minitest) install minitest '~> 6.0' ;;
    simplecov) install simplecov "$(ruby -e 'print File.read("Gemfile.lock")[/^    simplecov \(([^)]+)\)/, 1]')" ;;
    rubocop) install rubocop "$(ruby -e 'print File.read("Gemfile.lock")[/^    rubocop \(([^)]+)\)/, 1]')" ;;
    desktop_input_lock)
      if ! ruby "$gem_command" list --installed desktop_input_lock --version 0.2.0 > /dev/null; then
        lock=$(mktemp -d)
        git clone --quiet --depth 1 --branch v0.2.0 https://github.com/setdef/DesktopInputLock.git "$lock"
        (cd "$lock" && ruby "$gem_command" build --quiet ./*.gemspec && ruby "$gem_command" install --local --no-document ./*.gem)
        rm -rf "$lock"
      fi
      ;;
    *)
      echo "$0: no gem of Lota's Windows checks is named $name" >&2
      exit 2
      ;;
  esac
done
