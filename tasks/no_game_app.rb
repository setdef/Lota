# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require "lota/fuse"

module Lota
  # An app that ships Lota and no game of its own, built as lota fuse builds
  # a game, with Lota::Fuse and the Fledge it pins. Lota::Fuse builds a game's
  # folder, so this writes one that names the app and never runs. A subclass
  # gives the app its entry script and its nodes of fledge.kdl.
  class ::NoGameApp < Fuse
    # Prepares to build the app +name+, of the +identity+ and +identifier+
    # given, into the folder +out+, with the version of the Lota it ships. It
    # ships the Lota gem at +gem_file+, or, for +nil+, the one RubyGems
    # installed for this platform (Lota::Fuse.installed_gem). +platform+ is
    # the RubyGems platform it is built for, this computer's.
    def initialize(gem_file, out, name:, identity:, identifier:, platform: Fuse.this_platform)
      folder = File.join(File.expand_path(out), "app")
      FileUtils.rm_rf(folder)
      FileUtils.mkdir_p(folder)
      files(name, identity).each { |file, text| File.write(File.join(folder, file), text) }
      options = Fuse.options(out: File.expand_path(out), identifier:, app_version: Lota::VERSION)
      super(folder, options, platform:, gem_file:)
    end

    # The files of the folder that stands in for a game: its conf.rb names the
    # app, and its main.rb, which Lota::Fuse asks of every game, never runs.
    private def files(name, identity)
      {
        "conf.rb" => <<~RUBY,
          # frozen_string_literal: true

          # Written by #{self.class} (tasks). Read only as the app is built, for
          # its name and identity; a game played in the app reads its own.
          def Lota.conf(t)
            t.identity = #{identity.dump}
            t.title = #{name.dump}
          end
        RUBY
        "main.rb" => <<~RUBY,
          # frozen_string_literal: true

          # Written by #{self.class} (tasks). The app has no game of its own, so
          # its entry script never loads this file.
        RUBY
      }
    end
  end
end
