# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require "lota/fuse"
require "tmpdir"
require_relative "../../ext/lota/no_build"

module Lota
  # What a person reads when RubyGems, Bundler, or fledge build takes Lota's
  # source gem for a desktop (ext/lota/extconf.rb stops there).
  class NoBuildTest < Minitest::Test
    def text_for(platform)
      Lota::NoBuild.message(Gem::Platform.new(platform))
    end

    def test_where_lota_has_no_build_it_lists_the_builds_and_no_command
      text = text_for("x86_64-linux-musl")

      assert_includes text, "Lota #{Lota::VERSION} has no build for x86_64-linux-musl."
      assert_equal Fuse::PLATFORMS, text.scan(/^    (\S+) +(?:macOS|Linux|Windows) /).flatten
      refute_includes text, "bundle"
    end

    # A Gemfile.lock that Bundler wrote on one system can lock the source gem
    # alone for another that has a build.
    def test_where_lota_has_a_build_it_says_how_to_lock_it
      { "x86_64-linux" => "x86_64-linux-gnu", "x64-mingw-ucrt" => "x64-mingw-ucrt", "arm64-darwin-25" => "arm64-darwin" }
        .each do |local, platform|
          text = text_for(local)

          assert_includes text, "Lota #{Lota::VERSION} has a build for #{platform} ("
          assert_includes text, "bundle lock --add-platform #{platform}\n"
          refute_includes text, "has no build"
        end
    end

    # fledge build --target runs extconf.rb on one computer for another, and
    # installs nothing on either.
    def test_it_says_nothing_of_this_computer_or_of_an_install
      %w[x86_64-linux-musl x64-mingw-ucrt].each do |platform|
        refute_match(/this computer|wasn't installed/i, text_for(platform))
      end
    end

    def test_it_says_what_the_gem_is_for
      %w[x86_64-linux-musl x64-mingw-ucrt].each { |platform| assert_includes text_for(platform), Lota::NoBuild::PURPOSE }
    end

    # What NoBuild.stop prints for a gem or a clone in +root+.
    def stopped(root)
      _, err = capture_io { assert_raises(SystemExit) { Lota::NoBuild.stop(root) } }
      err
    end

    def test_a_clone_is_told_to_fetch_loves_sources_and_a_gem_is_not
      Dir.mktmpdir do |root|
        assert_equal Lota::NoBuild.message, stopped(root)
        File.write(File.join(root, ".git"), "gitdir: elsewhere")

        assert_equal "Lota builds LÖVE's engine from vendor/love. Run git submodule update --init in #{root}.\n", stopped(root)
      end
    end
  end
end
