# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require "json"
require "rbconfig"

# A fuser in a folder of its own, for the tests of Lota::Fuser. A fuser is an
# app Fledge built, and Fledge builds for minutes, so a fake fledge stands in
# for it: it records its arguments, the files of its cache, and every file of
# the project as written, and prints a path, as Fledge prints each file it
# writes.
class FuserFixture
  # A game whose conf.rb names it and sets its identity, with a file in a
  # folder of its own.
  GAME = {
    "conf.rb" => "def Lota.conf(t)\n  t.window.title = \"Sample Game: Deluxe\"\n  t.identity = \"SampleGame\"\nend\n",
    "main.rb" => "require_relative \"lib/helper\"\n",
    "lib" => :directory,
    "lib/helper.rb" => "HELPER = true\n",
  }.freeze

  # What the fuser has beside its entry script that the new app gets too.
  FUSER = {
    "Gemfile" => "gem \"lota\"\n",
    "Gemfile.lock" => "lota (1.2.3) sha256=ab\n",
    "NOTICES.txt" => "Lota's notices\n",
  }.freeze

  # Where the project has the fuser's Lota gem.
  CACHED_GEM = "vendor/cache/lota-1.2.3-x86_64-linux-gnu.gem"

  # The fake fledge: records what it was given beside itself and prints the
  # path of an archive in its --out folder, or exits with the status that a
  # file beside it has. As <tt>fledge bundle</tt>, it writes in the lockfile
  # what it was given, and the entry of Lota that Bundler leaves there, or
  # exits with the status that another file has.
  FAKE_FLEDGE = <<~'RUBY'
    require "json"
    if ARGV.first == "bundle"
      exit Integer(File.read("#{__FILE__}.lock_status")) if File.file?("#{__FILE__}.lock_status")
      File.write("Gemfile.lock", "locked by #{ARGV.join(' ')}\nCHECKSUMS\n  lota (1.2.3-x86_64-linux-gnu)\n")
      exit
    end
    read = lambda do |folder|
      files = Dir.glob("**/*", File::FNM_DOTMATCH, base: folder).reject { |path| File.directory?(File.join(folder, path)) }
      files.sort.to_h { |path| [path, File.read(File.join(folder, path))] }
    end
    File.write("#{__FILE__}.json", JSON.dump("arguments" => ARGV, "cache" => read.call(ENV.fetch("XDG_CACHE_HOME")),
      "files" => read.call(ARGV.last), "environment" => ENV.to_h))
    warn "fledge build: what Fledge says"
    exit Integer(File.read("#{__FILE__}.status")) if File.file?("#{__FILE__}.status")
    puts File.join(ARGV[ARGV.index("--out") + 1], "Sample Game-x86_64-linux.tar.gz")
  RUBY

  # The folder of the fuser's entry script, the Lota gem's file, the folder
  # that Fledge writes to, and the command that runs the fake fledge.
  attr_reader :entry, :gem_file, :out, :fledge

  def initialize(folder)
    @entry = File.join(folder, "Fuser-x86_64-linux", "app")
    @out = File.join(folder, "out")
    @gem_file = write(folder, File.basename(CACHED_GEM), "Lota's gem")
    @fake = write(folder, "fledge", FAKE_FLEDGE)
    @fledge = [RbConfig.ruby, @fake]
    FUSER.merge("downloads/v1.2.3/SHA256SUMS" => "sums\n").each { |path, text| write(@entry, path, text) }
  end

  # Has the fake fledge fail with +status+.
  def fails_with(status) = File.write("#{@fake}.status", status.to_s)

  # Has the fake <tt>fledge bundle</tt> fail with +status+.
  def lock_fails_with(status) = File.write("#{@fake}.lock_status", status.to_s)

  # What the fake fledge recorded, or nil when it never ran.
  def record
    path = "#{@fake}.json"
    JSON.parse(File.read(path)) if File.file?(path)
  end

  private def write(folder, name, text)
    path = File.join(folder, name)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, text)
    path
  end
end
