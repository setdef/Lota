# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require "tmpdir"

module Lota
  # An app whose program is given --lota-check says whether the game's code
  # and the app's gems load, and opens no window (Lota::LoadCheck). Each game
  # here starts in a Ruby of its own, as an app's entry script starts it, in
  # a bundle of its own, as Fledge sets up an app's.
  class LoadCheckTest < Minitest::Test
    include NativeHelper

    # The gems a game here can ask for: dice loads, and broken raises.
    GEMS = {
      "dice" => "SIDES = 6\n",
      "broken" => "raise LoadError, \"no libdice\"\n",
    }.freeze

    # Checks the game of +files+, whose Gemfile asks for +gems+, and returns
    # what it printed and its exit status.
    def check(files, gems: %w[dice], fused: true)
      Dir.mktmpdir("lota-load-check") do |folder|
        write(folder, files.transform_keys { |name| "game/#{name}" })
        gems.each do |name|
          write(folder, "gems/#{name}/#{name}.gemspec" => gemspec(name), "gems/#{name}/lib/#{name}.rb" => GEMS.fetch(name))
        end
        write(folder, "Gemfile" => gems.map { |name| "gem #{name.dump}, path: \"gems/#{name}\"\n" }.join)
        environment = {
          "BUNDLE_GEMFILE" => File.join(folder, "Gemfile"),
          "BUNDLE_LOCKFILE" => File.join(folder, "Gemfile.lock"),
          "BUNDLE_APP_CONFIG" => folder,
          "BUNDLE_FROZEN" => "false",
        }
        script = "require \"bundler/setup\"\nrequire \"lota\"\n" \
          "exit Lota::Boot.new(#{File.join(folder, 'game').dump}, [\"--lota-check\"], fused: #{fused}).call"
        output, status = ruby_of_its_own("-e", script, environment:)
        [output, status.exitstatus]
      end
    end

    def write(folder, files)
      files.each do |name, text|
        path = File.join(folder, name)
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, text)
      end
    end

    def gemspec(name)
      "Gem::Specification.new(#{name.dump}, \"1.0\") { |gem| gem.summary = \"-\"; gem.authors = [\"-\"]; gem.files = [\"lib/#{name}.rb\"] }\n"
    end

    def test_a_game_whose_code_and_gems_load_passes_without_a_window
      main = "require \"dice\"\nputs \"window: \#{Lota::Window.open?}\"\ndef Lota.load(_) = puts(\"runs\")\n"
      output, status = check({ "conf.rb" => "def Lota.conf(t) = (t.window.title = \"Dice\")\n", "main.rb" => main })

      assert_equal 0, status, output
      assert_includes output, "window: false\n"
      assert_includes output, "The game's code loads, and so do the app's gems: dice.\n"
      refute_includes output, "runs"
    end

    # The check requires every gem itself, but only after main.rb.
    def test_a_file_that_main_requires_and_the_app_lacks_fails
      output, status = check({ "main.rb" => "require \"rainbow\"\n" })

      assert_equal 1, status, output
      assert_includes output, "The game's code or one of its gems doesn't load:\n"
      assert_includes output, "cannot load such file -- rainbow (LoadError)"
    end

    def test_a_conf_that_raises_fails
      output, status = check({ "conf.rb" => "raise \"not today\"\n", "main.rb" => "" })

      assert_equal 1, status, output
      assert_includes output, "not today (RuntimeError)"
    end

    def test_a_gem_that_main_never_requires_fails_when_it_does_not_load
      output, status = check({ "main.rb" => "" }, gems: %w[dice broken])

      assert_equal 1, status, output
      assert_includes output, "no libdice"
    end

    def test_a_game_that_draws_as_it_loads_reads_where_to_draw
      output, status = check({ "main.rb" => "CANVAS = Lota::Graphics::Canvas.new(8, 8)\n" })

      assert_equal 1, status, output
      assert_includes output, LoadCheck::WINDOWLESS
    end

    def test_a_game_that_exits_as_it_loads_fails
      output, status = check({ "main.rb" => "exit\n" })

      assert_equal 1, status, output
      assert_includes output, "(SystemExit)"
    end

    # LÖVE shows this warning in a dialog, which waits for a person.
    def test_a_game_made_for_another_version_is_warned_about_without_a_dialog
      output, status = check({ "conf.rb" => "def Lota.conf(t) = (t.version = \"0.9\")\n", "main.rb" => "" })

      assert_equal 0, status, output
      assert_includes output, "made for version '0.9'"
    end

    # lota takes only what love takes, so there the argument is the game's.
    def test_a_game_that_is_no_app_is_given_the_argument
      conf = "def Lota.conf(t) = (t.modules.window = t.modules.graphics = false)\n"
      main = "def Lota.load(arguments)\n  p arguments\n  Lota::Event.quit(3)\nend\n"
      output, status = check({ "conf.rb" => conf, "main.rb" => main }, fused: false)

      assert_equal 3, status, output
      assert_includes output, "[\"--lota-check\"]\n"
    end

    # The Gemfile of an app still lists the gems of a group that stayed out.
    def test_the_groups_to_load_are_those_whose_gems_for_this_platform_are_in_the_app
      gem = Struct.new(:groups, :should_include?)
      shared = gem.new(%i[default test], true)
      left_out = gem.new([:test], true)
      elsewhere = gem.new([:default], false)
      definition = Struct.new(:dependencies, :requested_dependencies, :groups)
        .new([shared, left_out, elsewhere], [shared], %i[default test])

      assert_equal [:default], LoadCheck.__send__(:shipped_groups, definition)
    end
  end
end
