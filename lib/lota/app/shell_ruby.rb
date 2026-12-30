# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "brief_program"
require_relative "ruby_build"

module Lota
  module App
    # The Ruby that a developer's shell runs in a game's folder, which is
    # the one whose +bundle+ installed the game's gems.
    #
    # Only that Ruby knows where they are. The folder depends on where the
    # Ruby is, which a version manager chooses, and on GEM_HOME, and the
    # +ruby+ on the PATH may be a version manager's program that picks one by
    # the folder it is run in.
    class ShellRuby
      # The program that the Ruby is given: RubyBuild's file, and a line that
      # prints its report.
      QUESTION = "#{File.read(File.join(__dir__.to_s, 'ruby_build.rb'))}\nputs Lota::App::RubyBuild.report\n".freeze

      # The ShellRuby that the +ruby+ on the PATH of +env+, the environment
      # of the developer's shell, is in the game's +folder+.
      #
      # RUBYOPT and RUBYLIB are left out: they could have it load, and
      # print, something else, and neither says where gems are.
      def self.in(folder, env)
        new(folder, BriefProgram.new(env.reject { |name, _| name.match?(/\ARUBY/i) }, %w[ruby -], folder))
      end

      # Prepares to ask +program+, a BriefProgram, for its report in +folder+.
      def initialize(folder, program)
        @folder = folder
        @program = program
        @failure = "printed something else than Lota asked it for"
      end

      # The folders of its gems, first the one it installs them in, or none
      # unless it's the same build as the Ruby that runs this. The gems of
      # another Ruby never reach a game.
      def gems
        _, _, facts, *folders = report
        (facts == RubyBuild.facts) ? folders : []
      end

      # What a developer can do about a missing gem.
      def advice
        return "To install the game's gems, run bundle install in #{@folder}." if gems.any?

        "In #{@folder}, the command ruby #{finding}. A game's gems have to be installed with Ruby #{RUBY_VERSION} from " \
          "https://github.com/outfit-rb/builds: install that Ruby, and run bundle install with it there."
      end

      private def finding
        heading, description, = report
        return "runs #{description}" if heading == RubyBuild::HEADING

        @failure
      end

      private def report
        @report ||= @program.answer(QUESTION).lines(chomp: true)
      rescue BriefProgram::Failure => e
        @failure = e.message
        @report = []
      end
    end
  end
end
