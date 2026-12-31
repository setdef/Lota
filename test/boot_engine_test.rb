# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require_relative "callback_helper"
require_relative "fake_engine"
require "lota/cli"
require "tmpdir"

module Lota
  # What BootSequence asks of the engine as it starts a game, which is what
  # love.boot and love.init ask (vendor/love/src/modules/love/boot.lua:43-456).
  # FakeEngine answers for the engine, so these games open nothing.
  class BootEngineTest < Minitest::Test
    include CallbackHelper
    include FakeEngine

    def setup
      super
      @directory = Dir.mktmpdir("lota-boot-test")
      @output = Lota.deprecation_output?
      @load_path = $LOAD_PATH.dup
      write("main.rb", "def Lota.boot_engine_main = true\n")
    end

    def teardown
      Lota.deprecation_output = @output
      $LOAD_PATH.replace(@load_path)
      FileUtils.remove_entry(@directory)
      super
    end

    def write(name, source)
      File.write(File.join(@directory, name), source)
    end

    # Starts the game in +game+ with Lota.conf as +conf+, and returns what
    # the engine was asked.
    def start(game = BootSequence.new(@directory), answers: {}, &conf)
      define_callback(:conf, &conf) if conf
      with_engine(answers) { game.init }
    end

    # The arguments of each call recorded as +name+.
    def asked(calls, name) = calls.filter_map { |called, *arguments| arguments if called == name }

    # boot.lua:152-154 and 453-454.
    def test_a_folder_without_code_is_an_error_that_names_the_file_to_add
      File.delete(File.join(@directory, "main.rb"))
      menu = File.join(@directory, "menu.rb")

      { @directory => "main.rb", menu => "menu.rb" }.each do |path, name|
        error = assert_raises(RuntimeError) { start(BootSequence.new(nil, [path])) }

        assert_equal "No code to run at #{path}\nYour game might be packaged incorrectly.\n" \
          "Make sure #{name} is at the top level of the zip or folder.", error.message
      end

      write("conf.rb", "")
      start
    end
  end
end
