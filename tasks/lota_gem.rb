# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require_relative "gem_kind"
require_relative "no_game_app"

# Builds the gem that developers install: Lota as a console app, which
# Fledge packs with its Ruby and writes as a gem
# (doc/contributors/design/packaging.md, "Lota is an app"). The app ships the
# library gem that NativeGem builds, and has its name, version, and
# platform, and so its file name. GemKind tells the two apart.
#
# Its one program is lota, whose script is SCRIPT. gem install gives the
# developer a command for it.
class LotaGem < NoGameApp
  # The name of the app, and of its gem.
  NAME = "lota"

  # The app's identity, and the folder in it that stands in for a game.
  IDENTITY = "Lota"

  # A console app has no identifier. Lota::Fuse asks for one.
  IDENTIFIER = "org.setdef.lota"

  # The library's specification, from which the gem's page has what Lota is
  # and who made it.
  SPECIFICATION = File.expand_path("../lota.gemspec", __dir__)

  # The script of the program lota.
  SCRIPT = <<~RUBY
    # frozen_string_literal: true

    # Written by LotaGem (tasks/lota_gem.rb): the lota program, on Lota's
    # Ruby (Lota::App).
    RubyVM::YJIT.enable if defined?(RubyVM::YJIT.enable)
    require "lota/app"

    module Lota
      exit App.call(ARGV)
    end
  RUBY

  # Prepares to build the gem into the folder +out+, as NoGameApp does.
  def initialize(gem_file, out, platform: LotaGem.this_platform)
    super(gem_file, out, name: NAME, identity: IDENTITY, identifier: IDENTIFIER, platform:)
  end

  # Builds the app, and returns the path of its gem for this platform. The
  # gem that Fledge writes for every other platform is deleted, since a
  # release has Lota's source gem in its place (Release#add_source_gem),
  # which phone builds take. Raises Error when the gem lacks the library.
  def call
    gems = super.select { |path| path.end_with?(".gem") }
    other, gem = gems.partition { |path| File.basename(path) == "#{NAME}-#{Lota::VERSION}.gem" }
    FileUtils.rm_f(other.flat_map { |path| [path, "#{path}.sha256"] })
    gem.fetch(0).tap { |path| check_library(path) }
  end

  # Raises Error unless the app's gem at +path+ has in it the very file of the
  # library gem that the app ships. A project of a developer's with gem "lota"
  # needs that file, since the app itself would put a second Ruby in theirs.
  # Lota's own commands never read it, so they would work without it.
  private def check_library(path)
    library = @gem_file || Fuse.installed_gem(@platform)
    return if GemKind.library(path) == File.binread(library)

    raise Error, "#{path} doesn't have in it the library it was built from, #{library}, which an app with gem \"lota\" in " \
      "its Gemfile needs."
  end

  # Writes the project of a game, with SCRIPT in place of the game's.
  private def write_project(settings, gem, gems)
    super
    File.write(File.join(project, "main.rb"), SCRIPT)
  end

  # Pins Lota, and takes out of the lockfile the Bundler that this computer
  # locked the project with, so that the app runs the one its Ruby has.
  private def pin_lota(gem)
    super
    lockfile = File.join(project, "Gemfile.lock")
    text = File.read(lockfile)
    File.write(lockfile, text.sub(/^  bundler \([^)]+\).*\n/, "").sub(/\nBUNDLED WITH\n.*\n/, ""))
  end

  # The nodes of a console app, of which Fledge writes a gem.
  private def fledge_nodes(name, identity, folder)
    spec = Gem::Specification.load(SPECIFICATION)
    kept = super.reject { |node| %w[kind identifier].include?(node.name) }
    [
      *kept,
      Node.build("program", "main.rb", properties: { "name" => NAME }),
      *page(spec),
      Node.build("packages", children: [Node.build("rubygems", NAME)]),
    ]
  end

  # What the gem's page shows, from the library's specification.
  private def page(spec)
    [
      Node.build("description", spec.summary),
      Node.build("long-description", spec.description),
      Node.build("publisher", spec.authors.join(", ")),
      Node.build("homepage", spec.homepage),
      Node.build("license", spec.license),
      Node.build("links", children: [
        Node.build("source", spec.metadata.fetch("source_code_uri")),
        Node.build("changelog", spec.metadata.fetch("changelog_uri")),
      ]),
    ]
  end
end
