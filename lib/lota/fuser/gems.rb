# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "bundler"
require_relative "../fuse/game_gems"
require_relative "../fuse/git"
require_relative "../fuse/groups"

module Lota
  class Fuser
    # The gems that a game with a Gemfile needs in its app, beside Lota, and
    # the project that asks for them.
    #
    # The person who gives the fuser a game may have no Ruby, no network, no
    # Git, and no compiler, and may not have made the game. So Gems tells
    # what the game lacks, or this computer, before anything is downloaded,
    # and whoever reads it learns which gem it is about and what to do.
    # Fledge tells of a gem that doesn't compile, since only a build finds
    # that out.
    #
    # A game whose Gemfile lists only its developer's tools, in groups that
    # the app doesn't get, needs none, and neither does one that asks for
    # Lota alone. Which groups a gem is in is in the Gemfile and in no
    # lockfile, so Bundler evaluates the Gemfile, in this process, which
    # runs the game's conf.rb too.
    class Gems
      # The status Bundler ends with when it can't reach a server
      # (Bundler::HTTPError).
      UNREACHABLE = 17

      # Where a person reads what the gems of a game need of a computer.
      GUIDE = "https://github.com/setdef/Lota/blob/trunk/doc/guide/sharing.md#a-game-with-gems"

      # Where each release of Lota has its fuser.
      RELEASES = "https://github.com/setdef/Lota/releases"

      # The gems of the game unpacked in the folder +game+, from the archive
      # whose file is called +archive+, for an app for +platform+, one of
      # Fuse::PLATFORMS, made on a computer with +git+, a Fuse::Git.
      def initialize(game, archive, platform: Fuse.platform_name(Fuse.this_platform).to_s, git: Fuse::Git.new(Fuse.this_platform))
        @game = game
        @archive = archive
        @platform = platform
        @git = git
        @groups = Fuse::Groups.of(game)
        @lockfile = File.join(game, "Gemfile.lock")
      end

      # The names of the gems that the app gets because the Gemfile asks for
      # them, but for Lota.
      def names
        shipped - ["lota"]
      end

      # Raises Fuser::Error, saying what to do, when the game was made with
      # another Lota, or needs gems that this fuser can't get for it.
      def check
        check_lota
        return if names.empty?

        check_locked
        check_ruby
        check_group
        check_git
      end

      # What to say before the network is asked for anything.
      def announcement
        "#{@archive} uses gems (#{listed}). Bundler and Fledge get them over the network, from where its Gemfile.lock says."
      end

      # Writes into +project+ its Gemfile, its lockfile, its Bundler settings,
      # and what the game's <tt>vendor/cache</tt> holds. The game's copy is at
      # the path +at+ there.
      def write(project, at:)
        bundle.write(project)
        File.write(File.join(project, "Gemfile"), "# Written by the Lota fuser.\n#{bundle.gemfile(at)}")
        FileUtils.mkdir_p(File.join(project, ".bundle"))
        File.write(File.join(project, ".bundle", "config"), @groups.config)
      end

      # Locks the project for this computer, by yielding the words of each
      # Bundler command, for which the block returns the status it ended
      # with. Raises Fuser::Error when one fails.
      def lock
        bundle.lock_commands.each do |words|
          status = yield words
          refuse(failure(status)) unless status.zero?
        end
      end

      # Raises Fuser::Error for +error+, which the game's conf.rb raised, when
      # it may have required one of the gems. The fuser doesn't have them, so
      # it would name the app for the archive, though the app itself starts.
      def check_conf(error)
        return unless error.is_a?(LoadError)

        refuse("#{@archive}'s conf.rb raised #{error.class}: #{error.message}\nThe fuser reads conf.rb for the app's name, and doesn't " \
          "have the game's gems (#{listed}) then. If conf.rb needs one of them, require it in main.rb instead, and make #{@archive} again.")
      end

      # What to say when Fledge can't build the project, after what Fledge
      # says, which doesn't always have the name of the gem that it is about.
      def build_advice
        "\nThe game uses gems (#{listed}). When one of them didn't compile, this computer needs a C compiler: #{GUIDE}"
      end

      private def check_lota
        return unless File.file?(@lockfile)

        others = bundle.locked.versions("lota") - [VERSION]
        return if others.empty?

        made = others.join(", ")
        refuse("#{@archive}'s Gemfile.lock locks Lota #{made}, and this fuser makes apps with Lota #{VERSION}.\nUse the fuser of Lota " \
          "#{made}, from #{RELEASES}, or move the game to Lota #{VERSION}: in its folder, run bundle update lota. Then make #{@archive} again.")
      end

      private def check_locked
        unless File.file?(@lockfile)
          refuse("#{@archive} has a Gemfile and no Gemfile.lock, so the fuser can't tell which versions of its gems (#{listed}) the game " \
            "runs with.\nIn the game's folder, run bundle install. Then make #{@archive} again, with Gemfile.lock in it.")
        end
        return if bundle.locked.covers?(@platform)

        refuse("#{@archive}'s Gemfile.lock doesn't lock the game's gems (#{listed}) for this computer's platform, #{@platform}.\nIn the " \
          "game's folder, run bundle lock --add-platform #{@platform}. Then make #{@archive} again.")
      end

      # The fuser's Ruby is the one in the app.
      private def check_ruby
        asked = definition.ruby_version or return
        return unless asked.diff(::Bundler::RubyVersion.system)

        refuse("#{@archive}'s Gemfile asks for Ruby #{asked.versions.join(', ')}, and an app runs on Ruby #{RUBY_VERSION}.\nIn the Gemfile, write " \
          "ruby \"~> #{RUBY_VERSION}\", and run bundle install in the game's folder. Then make #{@archive} again.")
      end

      # The app would lack Lota, since the project asks for it only when the
      # Gemfile doesn't, and Bundler refuses a gem that is asked for twice.
      private def check_group
        return if shipped.include?("lota") || definition.dependencies.none? { |gem| gem.name == "lota" }

        refuse("#{@archive}'s Gemfile has gem \"lota\" in a group that the app doesn't get.\nDelete that line, since every app has Lota, or " \
          "move it out of the group, and run bundle install in the game's folder. Then make #{@archive} again.")
      end

      # Bundler fetches every gem from Git that the Gemfile lists, one in a
      # group that stays out of the app too.
      private def check_git
        gems = bundle.locked.git
        return if gems.empty? || @git.there?

        install = @platform.include?("darwin") ? "Apple's command line tools, which have it: xcode-select --install" : "it from https://git-scm.com"
        refuse("#{@archive}'s Gemfile takes #{gems.join(', ')} from Git, and this computer has no Git.\nInstall #{install}. Then give " \
          "#{@archive} to the fuser again.")
      end

      # What to say of a Bundler that ended with +status+.
      private def failure(status)
        if status == UNREACHABLE
          return "the game's gems (#{listed}) come over the network, and Bundler couldn't reach a server that has them.\nConnect this " \
            "computer to the network. Then give #{@archive} to the fuser again."
        end

        "Bundler couldn't lock the game's gems (#{listed}), and says above why.\nWhen bundle install fails in the game's folder too, fix " \
          "that there, and make #{@archive} again."
      end

      private def listed
        names.join(", ")
      end

      # The names of all that the app gets because the Gemfile asks for it.
      private def shipped
        @shipped ||= definition.dependencies.select { |gem| gem.should_include? && @groups.ship?(gem.groups) }.map(&:name).uniq
      end

      private def bundle
        @bundle ||= Fuse::GameGems.new(@game, @platform)
      end

      private def definition
        @definition ||= read_gemfile
      end

      # The Gemfile, as Bundler reads it. A Gemfile is Ruby, which can raise
      # anything.
      private def read_gemfile
        ::Bundler.ui.silence { ::Bundler::Dsl.evaluate(Pathname.new(File.join(@game, "Gemfile")), Pathname.new(@lockfile), {}) }
      rescue StandardError, ScriptError => e
        refuse("Bundler can't read #{@archive}'s Gemfile:\n#{e.message.strip}\nFix that in the game's folder. Then make #{@archive} again, with " \
          "each file that its Gemfile reads in it.")
      end

      private def refuse(message)
        raise Error, message
      end
    end
  end
end
