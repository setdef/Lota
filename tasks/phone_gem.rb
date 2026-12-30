# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require "open3"
require "rbconfig"
require "rubygems/package"

# The folder of the files Lota's gem packages, which a phone project's
# Gemfile names as its lota gem (doc/guide/phones.md). A gem named by its
# path carries its whole folder into the app, so the folder holds the
# gem's files, unpacked, and not the clone's.
class PhoneGem
  # Raised when the gem cannot be built.
  class Failure < StandardError; end

  # The specification the gem is built from.
  GEMSPEC = "lota.gemspec"

  # [root] The clone.
  # [out] The folder to build the gem in, and to unpack it in as lota/.
  def initialize(root:, out:)
    @root = root
    @out = File.expand_path(out, root)
  end

  # Builds the gem and unpacks it, with its specification, in place of
  # any earlier one, as #folder. Returns the folder.
  def build
    gem = File.join(@out, "lota.gem")
    FileUtils.mkdir_p(@out)
    package(gem)
    package = Gem::Package.new(gem)
    FileUtils.rm_rf(folder)
    package.extract_files(folder)
    File.write(File.join(folder, GEMSPEC), package.spec.to_ruby)
    folder
  end

  # The folder the gem unpacks to, which a phone project's Gemfile names.
  def folder
    File.join(@out, "lota")
  end

  # Builds +gem+ with gem build, outside the bundle rake may run in, as a
  # developer's own gem build in the clone runs.
  private def package(gem)
    command = [RbConfig.ruby, File.join(RbConfig::CONFIG["bindir"], "gem"), "build", GEMSPEC, "--output", gem]
    output, status = unbundled { Open3.capture2e(*command, chdir: @root) }
    raise Failure, "gem build #{GEMSPEC} failed:\n#{output}" unless status.success?
  end

  private def unbundled(&)
    defined?(Bundler) ? Bundler.with_unbundled_env(&) : yield
  end
end
