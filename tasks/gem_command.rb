# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# RubyGems' gem command, on the Ruby that runs this file: ruby
# tasks/gem_command.rb install …. Lota's tools start RubyGems this way,
# never with Ruby's -S option, which looks on the PATH for a script named
# gem. Outfit's Ruby on Windows has only gem.cmd, so there that finds none,
# or another Ruby's, which it then runs.
module GemCommand
  # The command that runs +arguments+ with the RubyGems of this process's
  # Ruby.
  def self.command(*arguments) = [Gem.ruby, __FILE__, *arguments]
end

# Run as a program, as GemCommand.command runs it. A command that fails
# raises Gem::SystemExitException, which ends Ruby with its status.
if $PROGRAM_NAME == __FILE__
  require "rubygems/gem_runner"
  Gem::GemRunner.new.run(ARGV)
end
