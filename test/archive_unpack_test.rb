# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require_relative "replaced_method"

module Lota
  # Archive unpacks a game into the cache once, and again only when what is
  # there isn't whole. LÖVE's filesystem reads the archive a process starts
  # with and no other, so here a folder answers for it, and
  # test/native/lota_run_test.rb plays a real archive.
  class ArchiveUnpackTest < Minitest::Test
    include ReplacedMethod

    FILES = { "main.rb" => "puts 1\n", "data/level.txt" => "ab\r\n\0", "data/deep/two.txt" => "" }.freeze
    Entry = Struct.new(:type)

    def setup
      @root = Dir.mktmpdir("lota-unpack-")
      @tree = File.join(@root, "tree")
      FILES.each { |name, text| put(File.join(@tree, name), text) }
      @archive = File.join(@root, "game.lota")
      File.write(@archive, "an archive")
      @cache = File.join(@root, "cache/games")
      @memory = Archive.instance_variable_get(:@unpacked)
    end

    def teardown
      Archive.instance_variable_set(:@unpacked, @memory)
      FileUtils.rm_rf(@root)
    end

    def put(path, text)
      FileUtils.mkdir_p(File.dirname(path))
      File.binwrite(path, text)
    end

    # What LÖVE's filesystem answers of the archive, from @tree. +elsewhere+
    # lists the entries that the save directory has.
    def answers(elsewhere)
      tree = @tree
      archive = @archive
      kinds = { "file" => :file, "directory" => :directory, "link" => :symlink }
      {
        source: -> { archive },
        directory_items: -> (folder) { Dir.children(File.join(tree, folder)).reverse },
        real_directory: -> (name) { [elsewhere.include?(name) ? "/saves" : archive, nil] },
        info: -> (name) { File.exist?(File.join(tree, name)) ? Entry.new(kinds.fetch(File.ftype(File.join(tree, name)))) : nil },
        read: -> (name) { [File.binread(File.join(tree, name)), nil] },
      }
    end

    def with_tree(replaced, &block)
      (name, answer), *rest = replaced.to_a
      return block.call unless name

      replacing(Lota::Filesystem, name, answer) { with_tree(rest, &block) }
    end

    def unpack(elsewhere: [], windows: false, **others)
      with_tree(answers(elsewhere).merge(others)) { Archive.new(@archive).unpack(@cache, windows:) }
    end

    def files_in(folder)
      Dir.glob("**/*", File::FNM_DOTMATCH, base: folder).reject { |name| File.directory?(File.join(folder, name)) }
        .to_h { |name| [name, File.binread(File.join(folder, name))] }
    end

    def test_every_file_is_unpacked_as_it_is_into_a_folder_named_for_the_archives_contents
      game = unpack

      assert_equal File.join(@cache, Digest::SHA256.hexdigest("an archive")[0, 16], "game"), game
      assert_equal FILES, files_in(game)
      assert_equal game, Archive.unpacked(@archive)
      assert_equal [File.basename(File.dirname(game))], Dir.children(@cache)
    end

    def test_an_empty_folder_is_unpacked_too
      Dir.mkdir(File.join(@tree, "empty"))

      assert_equal [true, []], File.join(unpack, "empty").then { |folder| [File.directory?(folder), Dir.children(folder)] }
    end

    def test_what_the_save_directory_has_stays_there
      put(File.join(@tree, "save.txt"), "mine")

      assert_equal FILES, files_in(unpack(elsewhere: ["save.txt"]))
    end

    def test_a_game_unpacked_before_is_not_unpacked_again
      game = unpack
      before = File.stat(game).ino

      assert_equal game, unpack(directory_items: -> (_) { raise "it read the archive again" })
      assert_equal before, File.stat(game).ino
    end

    # A player, or a disk that filled up, can leave less than there was.
    def test_a_game_that_is_not_whole_is_unpacked_again
      damages = [
        -> (game) { File.delete(File.join(game, "main.rb")) },
        -> (game) { File.write(File.join(game, "main.rb"), "") },
        -> (game) { FileUtils.rm_rf(File.join(game, "data/deep")) },
        -> (game) { File.delete(*Dir[File.join(File.dirname(game), "*")].select { |path| File.file?(path) }) },
        -> (game) { Dir[File.join(File.dirname(game), "*")].select { |path| File.file?(path) }.each { |path| File.write(path, "other\n") } },
      ]

      damages.each do |damage|
        damage.call(unpack)

        assert_equal FILES, files_in(unpack)
      end
    end

    # A cache holds the game whole or not at all.
    def test_a_game_that_is_refused_leaves_nothing_behind
      put(File.join(@tree, "engine.so"), "")
      error = assert_raises(Archive::Refused) { unpack }

      assert_equal "Cannot play the game in '#{@archive}': its entry \"engine.so\" is native code, which a game in one file " \
        "cannot hold.", error.message
      assert_empty Dir.children(@cache)
    end

    def test_an_entry_with_no_kind_or_that_cannot_be_read_is_refused_by_its_name
      broken = assert_raises(Archive::Refused) { unpack(read: -> (_) { [nil, "bad CRC"] }) }
      unknown = assert_raises(Archive::Refused) { unpack(info: -> (_) {}) }

      assert_match(/its entry "data.*\.txt" cannot be read: bad CRC\z/, broken.message)
      assert_match(/its entry "data" cannot be read from the archive\.\z/, unknown.message)
    end

    def test_the_length_of_paths_counts_on_windows_where_long_ones_are_off
      put(File.join(@tree, "#{'n' * 240}.txt"), "")
      short = Archive.new(@archive)
      unpacks = -> (windows) { with_tree(answers([])) { short.unpack(@cache, windows:) } }
      short.define_singleton_method(:long_paths?) { |_| false }

      assert_match(/longer than the \d+ Windows allows/, assert_raises(Archive::Refused) { unpacks.call(true) }.message)
      assert_includes files_in(unpacks.call(false)).keys, "#{'n' * 240}.txt"
    end
  end
end
