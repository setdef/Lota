# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module App
    # A program that answers a question on its standard input within a time
    # limit. The question and the answer are each shorter than what a pipe
    # holds, so writing one never waits for whoever reads it.
    class BriefProgram
      # The error BriefProgram raises when it has no answer, with a message
      # that goes after the program's name.
      class Failure < StandardError; end

      # The seconds a program has. A Ruby answers in a tenth of one, but the
      # first program after a computer starts can take several.
      LIMIT = 10

      # Prepares to run +command+ in +folder+, with the environment +env+
      # alone.
      def initialize(env, command, folder, limit: LIMIT)
        @env = env
        @command = command
        @folder = folder
        @limit = limit
      end

      # What the program prints when it is given +question+. Raises Failure
      # when there is no such program, it fails, or it takes too long.
      def answer(question)
        IO.pipe do |output, theirs|
          waiter = start(question, theirs)
          theirs.close
          finish(waiter)
          output.readpartial(65_536)
        end
      rescue EOFError
        ""
      rescue SystemCallError => e
        raise Failure, "can't be run (#{e.class.name.to_s.delete_prefix('Errno::')})"
      end

      private def start(question, output)
        IO.pipe do |input, ours|
          ours.write(question)
          ours.close
          Process.detach(spawn(@env, *@command, in: input, out: output, err: File::NULL, chdir: @folder, unsetenv_others: true))
        end
      end

      # Waits for the process rather than for the end of its output, which
      # a process that it started can hold open.
      private def finish(waiter)
        unless waiter.join(@limit)
          Process.kill(:KILL, waiter.pid)
          raise Failure, "didn't answer in #{@limit} seconds"
        end

        status = waiter.value
        raise Failure, "failed (#{status})" unless status.success?
      end
    end
  end
end
