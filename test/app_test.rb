# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require_relative "replaced_method"
require "lota/app"

module Lota
  # What Lota's app does around the lota program, short of running a game:
  # the environment it gives one, and what it makes of the answer of the
  # developer's Ruby. test/app_bundle_test.rb runs games.
  class AppTest < Minitest::Test
    include ReplacedMethod

    RUBY = App::OwnRuby.new(folder: "/app/gems")

    # A program that answers each question with +answer+, or raises it.
    Answering = Struct.new(:reply) do
      def answer(_question)
        reply.is_a?(Exception) ? raise(reply) : reply
      end
    end

    def test_another_rubys_variables_are_left_out_and_bundlers_settings_stay
      others = %w[RUBYOPT RUBYLIB GEM_HOME GEMRC BUNDLER_VERSION BUNDLE_BIN_PATH].to_h { |name| [name, "another"] }
      kept = { "BUNDLE_GEMS__EXAMPLE__COM" => "a:b", "HOME" => "/home/you" }
      separator = File::PATH_SEPARATOR

      assert_equal(
        kept.merge(
          "GEM_HOME" => "/games",
          "GEM_PATH" => "/app/gems#{separator}/games#{separator}/yours",
          "PATH" => "#{RbConfig::CONFIG.fetch('bindir')}#{separator}/bin"
        ),
        RUBY.environment({ **others, **kept, "PATH" => "/bin" }, ["/games", "/yours"])
      )
    end

    def test_without_other_gems_rubygems_has_lotas_folder_alone
      assert_equal %w[/app/gems /app/gems], RUBY.environment({}).values_at("GEM_HOME", "GEM_PATH")
    end

    def test_the_shells_environment_is_without_what_fledges_launcher_put_on_the_path
      ours = RbConfig::CONFIG.fetch("bindir")
      path = lambda { |*folders| folders.join(File::PATH_SEPARATOR) }

      assert_equal({ "PATH" => path["/shims", ours] }, RUBY.shell_environment({ "PATH" => path[ours, "/shims", ours] }))
      assert_equal({ "PATH" => "/shims", "A" => "b" }, RUBY.shell_environment({ "Path" => path[ours, "/shims"], "A" => "b" }))
      assert_equal({ "PATH" => "/shims" }, RUBY.shell_environment({ "PATH" => "/shims" }))
      assert_equal({}, RUBY.shell_environment({}))
    end

    # The ShellRuby of a game in /game whose ruby prints +lines+.
    def shell_ruby(*lines)
      App::ShellRuby.new("/game", Answering.new(lines.map { |line| "#{line}\n" }.join))
    end

    def report(facts: App::RubyBuild.facts, description: RUBY_DESCRIPTION)
      [App::RubyBuild::HEADING, description, facts, "/home/gems", "/yours", "/home/gems"]
    end

    def test_a_ruby_of_the_same_build_gives_its_gems
      ruby = shell_ruby(*report)

      assert_equal ["/home/gems", "/yours", "/home/gems"], ruby.gems
      assert_equal "To install the game's gems, run bundle install in /game.", ruby.advice
    end

    def test_this_ruby_reports_itself_as_the_same_build
      ruby = shell_ruby(*App::RubyBuild.report)

      assert_equal [Gem.dir, *Gem.path], ruby.gems
    end

    # An extension of a Ruby whose lengths are of another width crashes this one.
    def test_another_build_gives_no_gems_and_is_named
      width = RbConfig::SIZEOF.fetch("rb_len_t")
      ruby = shell_ruby(*report(facts: App::RubyBuild.facts.sub(/#{width}\z/, "4"), description: "ruby 4.1.0 [mine]"))

      assert_empty ruby.gems
      assert_equal "In /game, the command ruby runs ruby 4.1.0 [mine]. A game's gems have to be installed with Ruby #{RUBY_VERSION} from " \
        "https://github.com/outfit-rb/builds: install that Ruby, and run bundle install with it there.", ruby.advice
    end

    def test_an_answer_to_another_question_gives_no_gems
      ruby = shell_ruby("hello", *report)

      assert_empty ruby.gems
      assert_includes ruby.advice, "the command ruby printed something else than Lota asked it for."
    end

    # An extension of one doesn't load in the other, or crashes it.
    def test_builds_for_another_computer_or_with_another_kind_of_libruby_differ
      build = RbConfig::CONFIG.merge("arch" => "x86_64-linux", "LIBRUBY_RELATIVE" => "no")
      others = [{ "arch" => "aarch64-linux" }, { "LIBRUBY_RELATIVE" => "yes" }]

      assert_equal 3, [build, *others.map { |other| build.merge(other) }].map { |it| App::RubyBuild.facts(it) }.uniq.size
    end

    # A version manager picks a Ruby by its own variables, and RUBYOPT could
    # have that Ruby load and print anything.
    def test_the_shells_ruby_is_asked_in_the_games_folder_without_what_ruby_reads
      asked = nil
      shell = { "PATH" => "/shims", "RUBYOPT" => "-w", "rubylib" => "/lib", "MISE_RUBY_VERSION" => "4.1.0" }
      program = -> (*given) { (asked = given) && Answering.new("") }
      ruby = replacing(App::BriefProgram, :new, program) { App::ShellRuby.in("/game", shell) }

      assert_equal [{ "PATH" => "/shims", "MISE_RUBY_VERSION" => "4.1.0" }, %w[ruby -], "/game"], asked
      assert_includes ruby.advice, "In /game, "
    end

    def test_a_ruby_that_gives_no_answer_gives_no_gems_and_says_why
      failure = App::BriefProgram::Failure.new("didn't answer in 10 seconds")
      ruby = App::ShellRuby.new("/game", Answering.new(failure))

      assert_empty ruby.gems
      assert_includes ruby.advice, "In /game, the command ruby didn't answer in 10 seconds. "
    end
  end
end
