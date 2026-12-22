# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "bundler"
require "fileutils"
require "tmpdir"

# A checkout of HEAD in a temporary folder, for a check that changes the
# files it reads while others read them here (rake
# red_before_green:apart). It is a worktree of this clone, so it has the
# clone's history, and it shares this checkout's LÖVE and gems, which it
# only reads.
class CheckoutApart
  # What the checkout has none of its own of: a submodule.
  LOVE = "vendor/love"

  # [root] The checkout whose HEAD it holds.
  def initialize(root)
    @root = File.expand_path(root)
  end

  # Makes the checkout, yields its folder and the environment to run a
  # program there in, and removes it. Answers what the block does.
  def open
    Dir.mktmpdir("lota-apart-") do |dir|
      checkout = File.join(File.realpath(dir), "lota")
      git("worktree", "add", "--quiet", "--detach", checkout, "HEAD")
      link(File.join(@root, LOVE), File.join(checkout, LOVE))
      yield checkout, environment
    ensure
      # The link goes first, so that nothing removes LÖVE through it.
      unlink(File.join(checkout, LOVE)) if checkout
      git("worktree", "remove", "--force", checkout) if checkout && File.exist?(checkout)
    end
  end

  # Without this process's Bundler, whose Gemfile puts this checkout's lib
  # on the load path: a file the check took away there would be found here.
  private def environment
    Bundler.unbundled_env.merge("BUNDLE_PATH" => File.join(@root, "vendor/bundle"))
  end

  private def git(*)
    system("git", *, chdir: @root, exception: true)
  end

  # Windows lets anyone make a junction, and only some make a symbolic link.
  private def link(target, path)
    return unless File.directory?(target)

    FileUtils.mkdir_p(File.dirname(path))
    FileUtils.rmdir(path) if File.directory?(path)
    return File.symlink(target, path) unless Gem.win_platform?

    system("cmd", "/c", "mklink", "/J", path.tr("/", "\\"), target.tr("/", "\\"), out: File::NULL, exception: true)
  end

  private def unlink(path)
    return File.unlink(path) if File.symlink?(path)

    FileUtils.rmdir(path) if Gem.win_platform? && File.directory?(path)
  end
end
