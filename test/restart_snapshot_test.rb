# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require_relative "replaced_method"
require "lota/restart"
require "tmpdir"

module Lota
  # A game that restarts in the same process starts again with what it
  # defined taken away, as LÖVE's next run starts with a fresh Lua state.
  # Each test loads a game's file from a folder of its own, as Lota::Boot
  # loads main.rb, and restores the snapshot taken before it.
  class RestartSnapshotTest < Minitest::Test
    include ReplacedMethod

    def setup
      super
      @directory = Dir.mktmpdir("lota-snapshot-test")
      $LOAD_PATH.unshift(@directory)
    end

    def teardown
      $LOAD_PATH.delete(@directory)
      FileUtils.remove_entry(@directory)
      super
    end

    # Writes +code+ as the game's file +name+ and requires it.
    def load_game(code, name: "game_file")
      File.write(File.join(@directory, "#{name}.rb"), code)
      require name
    end

    def test_the_constants_methods_and_files_the_game_defined_go
      snapshot = Restart::Snapshot.new
      load_game(<<~RUBY)
        class SnapshotTestPlayer; end
        SNAPSHOT_TEST_SPEED = 3
        module Lota
          class SnapshotTestEnemy; end
        end
        def snapshot_test_helper = 1
      RUBY

      snapshot.restore(@directory)

      refute ::Object.const_defined?(:SnapshotTestPlayer)
      refute ::Object.const_defined?(:SNAPSHOT_TEST_SPEED)
      refute Lota.const_defined?(:SnapshotTestEnemy, false)
      refute ::Object.private_method_defined?(:snapshot_test_helper)
      assert require("game_file"), "the game's file loads again"
      snapshot.restore(@directory)
    end

    # A run with no game, the no-game screen's (Lota::NoGame), has no
    # folder: the callbacks it set on Lota go, and no file is taken for
    # the game's.
    def test_with_no_folder_only_what_was_set_on_lota_goes
      snapshot = Restart::Snapshot.new
      load_game(<<~RUBY)
        class SnapshotTestScreen; end
        def Lota.snapshot_test_screen_draw = :screen
      RUBY

      snapshot.restore(nil)

      refute_respond_to Lota, :snapshot_test_screen_draw
      assert ::Object.const_defined?(:SnapshotTestScreen), "no file was the game's"
      refute require("game_file"), "the file stays loaded"
    ensure
      ::Object.__send__(:remove_const, :SnapshotTestScreen) if ::Object.const_defined?(:SnapshotTestScreen)
      $LOADED_FEATURES.delete(File.realpath(File.join(@directory, "game_file.rb")))
    end

    def test_the_callbacks_and_instance_variables_the_game_set_on_lota_go_back
      Lota.define_singleton_method(:snapshot_test_kept) { :lota }
      snapshot = Restart::Snapshot.new
      load_game(<<~RUBY)
        def Lota.snapshot_test_draw = :game
        def Lota.snapshot_test_kept = :game
        Lota.instance_variable_set(:@snapshot_test_level, 2)
      RUBY

      snapshot.restore(@directory)

      refute_respond_to Lota, :snapshot_test_draw
      assert_equal :lota, Lota.snapshot_test_kept, "a callback Lota had before is put back"
      refute Lota.instance_variable_defined?(:@snapshot_test_level)
    ensure
      Lota.singleton_class.remove_method(:snapshot_test_kept)
    end

    def test_the_games_globals_are_cleared
      snapshot = Restart::Snapshot.new
      load_game("$snapshot_test_score = 10\n")

      snapshot.restore(@directory)
      # This file names no global of the game's, which Ruby would make as it
      # read the file, before the snapshot.
      load_game("SNAPSHOT_TEST_SEEN = [$snapshot_test_score]\n", name: "reader")

      assert_equal [nil], ::Object.const_get(:SNAPSHOT_TEST_SEEN)
    ensure
      snapshot&.restore(@directory)
    end

    def test_what_was_defined_elsewhere_stays
      snapshot = Restart::Snapshot.new
      ::Object.const_set(:SnapshotTestElsewhere, 1)

      snapshot.restore(@directory)

      assert_equal 1, ::Object.const_get(:SnapshotTestElsewhere)
    ensure
      ::Object.__send__(:remove_const, :SnapshotTestElsewhere)
    end

    # A global's name may hold any letter, as a French player's $été does.
    def test_a_global_named_with_letters_beyond_ascii_goes
      snapshot = Restart::Snapshot.new
      load_game("$snapshot_test_été = 3\n")

      snapshot.restore(@directory)

      assert_nil eval("$snapshot_test_été", nil, __FILE__, __LINE__)
    end

    # Ruby records no file for an alias of a method it defines itself, so
    # Lota cannot tell that the game made it, and it stays.
    def test_an_alias_of_a_method_ruby_defines_stays
      snapshot = Restart::Snapshot.new
      load_game("alias snapshot_test_say puts\n")

      snapshot.restore(@directory)

      assert ::Object.private_method_defined?(:snapshot_test_say)
    ensure
      ::Object.__send__(:remove_method, :snapshot_test_say)
    end

    # What Lota has still to load stays unloaded.
    def test_a_snapshot_loads_nothing_lota_has_still_to_load
      Lota.autoload(:SnapshotTestLazy, File.join(@directory, "lazy.rb"))
      File.write(File.join(@directory, "lazy.rb"), "raise 'loaded'\n")

      Restart::Snapshot.new

      assert Lota.autoload?(:SnapshotTestLazy)
    ensure
      Lota.__send__(:remove_const, :SnapshotTestLazy)
    end

    # The names are Ruby's to change, so they are read from the library.
    def test_the_english_names_are_the_ones_rubys_library_adds
      source = File.read($LOAD_PATH.resolve_feature_path("English").last)
      added = source.scan(/^\s*alias\s+(\$\w+)/).flatten.map(&:to_sym)

      assert_equal added.sort, Restart::Snapshot::ENGLISH.sort
    end

    # A game, or a library it loads, may give a read-only global or one that
    # takes no nil another name.
    def test_a_global_that_cannot_be_set_to_nil_stays
      snapshot = Restart::Snapshot.new
      load_game("alias $snapshot_test_process $$\nalias $snapshot_test_output $>\n$snapshot_test_after = 1\n")

      snapshot.restore(@directory)

      assert_equal Process.pid, eval("$snapshot_test_process", nil, __FILE__, __LINE__)
      assert_same eval("$>"), eval("$snapshot_test_output", nil, __FILE__, __LINE__)
      assert_nil eval("$snapshot_test_after", nil, __FILE__, __LINE__)
    end

    # A constant of Lota's may only point to a module of another's, whose
    # instance variables are not Lota's to take away.
    def test_a_module_lota_only_points_to_keeps_what_it_holds
      outside = Module.new
      ::Object.const_set(:SnapshotTestOutside, outside)
      Lota.const_set(:SnapshotTestPointer, outside)
      snapshot = Restart::Snapshot.new
      outside.instance_variable_set(:@kept, true)

      snapshot.restore(@directory)

      assert outside.instance_variable_get(:@kept)
    ensure
      Lota.__send__(:remove_const, :SnapshotTestPointer)
      ::Object.__send__(:remove_const, :SnapshotTestOutside)
    end

    # Ruby records no place for some constants, so Lota cannot tell that the
    # game made one, and it stays.
    def test_a_constant_ruby_records_no_place_for_stays
      snapshot = Restart::Snapshot.new
      load_game("SNAPSHOT_TEST_PLACELESS = 1\n")

      replacing(::Object, :const_source_location, -> (*) { [] }) { snapshot.restore(@directory) }

      assert ::Object.const_defined?(:SNAPSHOT_TEST_PLACELESS)
    ensure
      ::Object.__send__(:remove_const, :SNAPSHOT_TEST_PLACELESS)
    end
  end
end
