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
  # What a person reads when RubyGems or Bundler takes Lota's source gem on a
  # desktop (ext/lota/extconf.rb stops there).
  class NoBuildTest < Minitest::Test
    def text_for(platform)
      Lota::NoBuild.message(Gem::Platform.new(platform))
    end

    def test_it_says_which_computers_lota_has_a_build_for
      text = text_for("x86_64-linux-musl")

      assert_includes text, "Lota #{Lota::VERSION} wasn't installed."
      assert_includes text, "This computer's platform is x86_64-linux-musl."
      assert_equal Fuse::PLATFORMS, text.scan(/^    (\S+) +(?:macOS|Linux|Windows) /).flatten
    end

    # A Gemfile.lock can lock the source gem alone on a computer that has a
    # build.
    def test_it_gives_the_platform_as_lotas_gems_have_it
      { "x86_64-linux" => "x86_64-linux-gnu", "x64-mingw-ucrt" => "x64-mingw-ucrt", "arm64-darwin-25" => "arm64-darwin" }
        .each { |local, platform| assert_includes text_for(local), "bundle lock --add-platform #{platform}\n" }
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
