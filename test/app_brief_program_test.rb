# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require_relative "replaced_method"
require "lota/app/shell_ruby"
require "tmpdir"

module Lota
  # Programs that answer Lota within a time limit, or don't. Each here is a
  # Ruby, run in a folder of its own.
  class AppBriefProgramTest < Minitest::Test
    include ReplacedMethod

    ENVIRONMENT = ENV.to_h.reject { |name, _| name.match?(/\ARUBY/) }.merge("GREETING" => "hello").freeze

    # A program that runs +script+ and has +limit+ seconds.
    def program(*script, limit: 60)
      App::BriefProgram.new(ENVIRONMENT, [RbConfig.ruby, "--disable=gems", *script], Dir.tmpdir, limit:)
    end

    # The message of the failure that a program ends in.
    def failure(program)
      assert_raises(App::BriefProgram::Failure) { program.answer("") }.message
    end

    def test_it_gives_what_the_program_prints_in_its_folder_and_environment
      question = 'puts ENV["GREETING"], Dir.pwd == File.realpath(Dir.tmpdir)'

      assert_equal %w[hello true], program("-").answer("require 'tmpdir'; #{question}").lines(chomp: true)
    end

    # Such as the BUNDLE_GEMFILE of the app that Lota is.
    def test_it_keeps_lotas_other_variables_from_the_program
      environment = ENVIRONMENT.except("LOTA_TEST_HOME")
      asked = App::BriefProgram.new(environment, [RbConfig.ruby, "--disable=gems", "-"], Dir.tmpdir, limit: 60)

      assert ENV.key?("LOTA_TEST_HOME")
      assert_equal "false\n", asked.answer('$stdout.binmode.puts ENV.key?("LOTA_TEST_HOME")')
    end

    def test_a_program_that_prints_nothing_gives_nothing
      assert_equal "", program("-e", "").answer("")
    end

    def test_a_program_that_never_answers_is_ended
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

      assert_equal "didn't answer in 0.2 seconds", failure(program("-e", "sleep", limit: 0.2))
      assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 30
    end

    def test_a_program_that_never_answers_does_not_go_on_running
      waiter = nil
      detach = Process.method(:detach)
      replacing(Process, :detach, -> (pid) { waiter = detach.call(pid) }) { failure(program("-e", "sleep", limit: 0.2)) }

      assert waiter.join(30), "it still runs"
    ensure
      Process.kill(:KILL, waiter.pid) if waiter&.alive?
    end

    # The time limit is the one that Lota gives a developer's Ruby.
    def test_a_ruby_that_lota_asks_tells_its_build_and_where_its_gems_are
      ruby = App::ShellRuby.new(Dir.tmpdir, App::BriefProgram.new(ENVIRONMENT, [RbConfig.ruby, "-"], Dir.tmpdir))

      refute_empty ruby.gems
    end

    def test_a_program_that_fails_is_said_to
      assert_match(/\Afailed \(.*exit 7\)\z/, failure(program("-e", "exit 7")))
    end

    def test_a_program_that_is_not_there_is_said_to_be_missing
      missing = App::BriefProgram.new({ "PATH" => "" }, ["no-such-program"], Dir.tmpdir)

      assert_equal "can't be run (ENOENT)", failure(missing)
    end
  end
end
