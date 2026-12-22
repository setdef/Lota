# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "date"
require "digest"
require "fileutils"
require "open3"
require "rbconfig"
require "rubygems/package"
require "tmpdir"
require_relative "changelog"
require_relative "gem_command"
require_relative "../ext/lota/phone/extension"

# A release of Lota: a tag on a commit CI proved, its notes, and one
# precompiled gem for each platform, published on GitHub
# (doc/contributors/releasing.md).
#
# A release picks a commit and writes nothing back first: the version is
# decided from the tags and the commit's CHANGELOG.md, stamped into the
# gems as CI builds them (#stamp), and the dated section reaches trunk
# afterward (#record). Everything a release needs is read from git at the
# commits and tags it names, never from the working tree's state, so a
# commit tagged after trunk moved on releases what it holds.
class Release
  # Raised when a release cannot be made as asked.
  class Refusal < StandardError; end

  # The file that holds Lota::VERSION.
  VERSION_FILE = "lib/lota/version.rb"

  # The changelog, in Keep a Changelog's format.
  CHANGELOG = "CHANGELOG.md"

  # The lockfile, which records the version of the gem it is the bundle of.
  LOCKFILE = "Gemfile.lock"

  # The lockfile of mise.toml's tools, whose downloads of Ruby name the
  # version of Ruby that CI and contributors use.
  LOCKED_TOOLS = "mise.lock"

  # A version a release can have: MAJOR.MINOR.PATCH, nothing more.
  NUMBER = /\A\d+\.\d+\.\d+\z/

  # A release tag: v and a NUMBER.
  TAG = /\Av\d+\.\d+\.\d+\z/

  # Lota::VERSION's assignment in VERSION_FILE, whose line may end in CRLF,
  # as a Windows checkout with core.autocrlf on has it.
  ASSIGNMENT = /^(\s*VERSION = ")([^"]*)(")(?=\r?$)/

  # The version of Ruby in the name of an archive outfit-rb/builds
  # publishes, such as ruby-4.1.0-preview2.macos.tar.gz.
  RUBY = %r{/outfit-rb/builds/releases/download/[^/"]+/ruby-([^/"]+?)\.[a-z0-9_]+\.tar\.gz"}

  # The file of checksums each release carries, in sha256sum's format.
  CHECKSUMS = "SHA256SUMS"

  # Where the gem pins the phone engines it fetches (Lota::PhoneEngine::PIN).
  ENGINES = "ext/lota/phone/engines.txt"

  # How a phone engine's asset name begins (Lota::PhoneEngine.asset).
  ENGINE_ASSET = "lota-engine-"

  # How a phone extension's asset name begins (Lota::PhoneExtension.asset).
  EXTENSION_ASSET = "lota-extension-"

  # The desktop apps a release carries, by the name of the artifacts
  # fuse.yml keeps each platform's in, KIND-PLATFORM: Lota's app, which
  # plays a .lota as LÖVE's app plays a .love (PlayerApp::NAME), and the
  # fuser (FuserApp::NAME).
  APPS = { "player" => "Lota", "fuser" => "Lota Fuser" }.freeze

  # What Fledge writes for an app named NAME, by platform, after NAME: the
  # archive a person unpacks and, but on Linux, the installer beside it
  # (Fledge's lib/fledge/installers.rb, at Lota::Fuse::FLEDGE_REF). Fledge
  # names a Linux platform without its -gnu.
  APP_FILES = {
    "arm64-darwin" => ["-arm64-darwin.tar.gz", "-arm64-darwin.dmg"],
    "x86_64-linux-gnu" => ["-x86_64-linux.tar.gz"],
    "aarch64-linux-gnu" => ["-aarch64-linux.tar.gz"],
    "x64-mingw-ucrt" => ["-x64-mingw-ucrt.zip", "-x64-mingw-ucrt-setup.exe"],
    "aarch64-mingw-ucrt" => ["-aarch64-mingw-ucrt.zip", "-aarch64-mingw-ucrt-setup.exe"],
  }.freeze

  # What else an app's artifact holds, which no release carries: the
  # lockfile of the project the app was built from, kept to show what it
  # shipped.
  APP_EXTRAS = ["fuse-project/Gemfile.lock"].freeze

  # A name GitHub stores an asset under unchanged.
  ASSET_NAME = /\A[A-Za-z0-9._-]+\z/

  # The specification Lota's gems are built from.
  GEMSPEC = "lota.gemspec"

  # What installing the source gem on a desktop prints as it stops
  # (ext/lota/extconf.rb), as rake package:check expects it too.
  SOURCE_REFUSAL = "Install Lota's precompiled gem instead"

  # [root] The repository.
  def initialize(root:)
    @root = root
  end

  # The version VERSION_FILE gives in the working tree.
  def version
    match = read(VERSION_FILE).match(ASSIGNMENT)
    raise Refusal, "#{VERSION_FILE} assigns no VERSION" unless match

    match[2]
  end

  # Sets +number+ as the version in VERSION_FILE and LOCKFILE of the
  # working tree, as a release's gems are built, and commits nothing.
  def stamp(number)
    raise Refusal, "#{number} is not a version, which is MAJOR.MINOR.PATCH" unless number.match?(NUMBER)

    current = version
    pattern = /^(\s+lota \()#{Regexp.escape(current)}(\))(?=\r?$)/
    lockfile = binread(LOCKFILE)
    raise Refusal, "#{LOCKFILE} records no lota #{current}" unless lockfile.match?(pattern)

    binwrite(LOCKFILE, lockfile.gsub(pattern) { "#{Regexp.last_match(1)}#{number}#{Regexp.last_match(2)}" })
    binwrite(VERSION_FILE, binread(VERSION_FILE).sub(ASSIGNMENT) { "#{Regexp.last_match(1)}#{number}#{Regexp.last_match(3)}" })
  end

  # Pins the phone engines that the release +tag+ published in ENGINES of
  # the working tree, with its phone extensions if it published them, and
  # commits nothing. +sums+ is a SHA256SUMS in sha256sum's format, such as
  # the release's own, of which only the engines' and the extensions'
  # lines count. A phone build from the tree then fetches each engine, and
  # each extension, from that release by its checksum (Lota::PhoneEngine,
  # Lota::PhoneExtension). Refuses sums whose engines, or extensions, are
  # not one for each of Lota::PhoneEngine::TARGETS.
  def pin_engines(tag, sums)
    raise Refusal, "#{tag} is not a release tag, which is v and MAJOR.MINOR.PATCH" unless tag.match?(TAG)

    engines = bundle_sums(sums, ENGINE_ASSET)
    check_bundles(engines.keys, "engines") { |target| Lota::PhoneEngine.asset(target) }
    extensions = bundle_sums(sums, EXTENSION_ASSET)
    check_bundles(extensions.keys, "extensions") { |target| Lota::PhoneExtension.asset(target) } unless extensions.empty?
    pinned = engines.merge(extensions)
    text = Lota::PhoneEngine.pin_text(tag, pinned.map { |name, sha256| "#{sha256}  #{name}\n" }.join)
    FileUtils.mkdir_p(File.dirname(File.join(@root, ENGINES)))
    binwrite(ENGINES, text)
  rescue Lota::PhoneEngine::Failure => e
    raise Refusal, e.message
  end

  # Pins the phone engines that the release +tag+ published, as its
  # SHA256SUMS +sums+ lists them, as CI's bookkeeping does on trunk after
  # a release, unless ENGINES names that release already or the release
  # published no engines. Returns whether it pinned them.
  def pin_published_engines(tag, sums)
    return false if pinned_release == tag || bundle_sums(sums, ENGINE_ASSET).empty?

    pin_engines(tag, sums)
    true
  rescue Lota::PhoneEngine::Failure => e
    raise Refusal, e.message
  end

  # The release ENGINES names in the working tree, or nil when there is no
  # ENGINES or it names none.
  def pinned_release
    path = File.join(@root, ENGINES)
    File.file?(path) ? Lota::PhoneEngine.pin(File.read(path)).release : nil
  rescue Lota::PhoneEngine::Failure => e
    raise Refusal, e.message
  end

  # Checks that +from+, the folder of phone-engine.yml's phone-engines
  # artifact, holds one engine for each of Lota::PhoneEngine::TARGETS and
  # the SHA256SUMS that workflow wrote for them, then puts them in +dir+,
  # a release #assemble made, as #add_bundles does. Returns their names.
  def add_engines(dir, from)
    add_bundles(dir, from, Lota::PhoneEngine::TARGETS.map { |target| Lota::PhoneEngine.asset(target) })
  end

  # Checks that +from+, the folder of phone-engine.yml's phone-extensions
  # artifact, holds one extension for each of Lota::PhoneEngine::TARGETS
  # and the SHA256SUMS that workflow wrote for them, then puts them in
  # +dir+, a release #assemble made, as #add_bundles does. Returns their
  # names.
  def add_extensions(dir, from)
    add_bundles(dir, from, Lota::PhoneEngine::TARGETS.map { |target| Lota::PhoneExtension.asset(target) })
  end

  # Checks that +from+, the folder the release job downloads fuse.yml's
  # app artifacts into, one folder each, holds an artifact of each of
  # APPS for each of +platforms+, each holding exactly the archive and the
  # installer Fledge writes for that app there (APP_FILES), beside
  # APP_EXTRAS, then copies those files into +dir+, a release #assemble
  # made, and adds their lines to its SHA256SUMS, as a LÖVE release
  # carries LÖVE's app. GitHub stores an asset whose name has a space
  # under another name, so each file is named with a period for each
  # space, the fuser's <tt>Lota.Fuser-arm64-darwin.dmg</tt>, and the
  # SHA256SUMS lists the name a person downloads. Refuses before it
  # changes anything. Returns the names.
  def add_apps(dir, from, platforms)
    unknown = platforms - APP_FILES.keys
    raise Refusal, "Lota builds no app for #{unknown.join(', ')}" unless unknown.empty?

    files = APPS.flat_map { |kind, name| platforms.flat_map { |platform| app_files(from, kind, name, platform) } }.to_h
    bad = files.keys.grep_v(ASSET_NAME)
    raise Refusal, "#{bad.join(', ')} is not a name GitHub keeps" unless bad.empty?

    published = Lota::PhoneEngine.sums(File.read(File.join(dir, CHECKSUMS)))
    clash = files.keys & (Dir.children(dir) + published.keys)
    raise Refusal, "#{dir} already holds #{clash.join(', ')}" unless clash.empty?

    sums = files.to_h { |name, path| [name, Digest::SHA256.file(path).hexdigest] }
    files.each { |name, path| FileUtils.cp(path, File.join(dir, name)) }
    File.write(File.join(dir, CHECKSUMS), published.merge(sums).sort.map { |name, sha256| "#{sha256}  #{name}\n" }.join)
    files.keys
  rescue Lota::PhoneEngine::Failure => e
    raise Refusal, e.message
  end

  # Builds Lota's source gem from the working tree, which #stamp has set
  # to the version +number+, into +dir+, a release #add_engines made, with
  # the phone engines dir's SHA256SUMS lists pinned in it for the release
  # v+number+ (#pin_engines), so a phone build from the gem alone fetches
  # the engines that release publishes. The pin is written into the
  # working tree, as the version is, and committed nowhere; the gem
  # carries it whether git tracks it or not. Checks that the gem holds
  # that version and pin, and that installing it on this computer stops,
  # as the source gem's install does on every desktop (ext/lota/extconf.rb),
  # then adds its line to the SHA256SUMS. Returns its name.
  def add_source_gem(dir, number)
    raise Refusal, "#{VERSION_FILE} is #{version}, not #{number}; stamp the version first" unless version == number

    name = "lota-#{number}.gem"
    gem = File.join(dir, name)
    raise Refusal, "#{dir} already holds #{name}" if File.exist?(gem)

    checksums = File.join(dir, CHECKSUMS)
    published = Lota::PhoneEngine.sums(File.read(checksums))
    pin_engines("v#{number}", File.read(checksums))
    Dir.mktmpdir("lota-source-gem") do |work|
      built = File.join(work, name)
      build_source_gem(built)
      check_source_gem(built, number, read(ENGINES), work)
      FileUtils.mv(built, gem)
    end
    File.write(checksums, published.merge(name => sha256(dir, name)).sort.map { |file, sha| "#{sha}  #{file}\n" }.join)
    name
  rescue Lota::PhoneEngine::Failure => e
    raise Refusal, e.message
  end

  # Checks that +from+ holds exactly the files +names+ and a SHA256SUMS
  # that lists each of them alone, each file the bytes its line names,
  # then copies them into +dir+, a release #assemble made, and adds their
  # lines to its SHA256SUMS, so the release's one SHA256SUMS lists every
  # file it publishes. Refuses before it changes anything. Returns +names+.
  def add_bundles(dir, from, names)
    present = Dir.children(from).sort
    wanted = (names + [CHECKSUMS]).sort
    raise Refusal, "#{from} is not #{names.join(', ')} and #{CHECKSUMS}:#{difference(present, wanted)}" unless
      present == wanted

    sums = Lota::PhoneEngine.sums(File.read(File.join(from, CHECKSUMS)))
    unless sums.keys.sort == names.sort
      raise Refusal, "#{from}/#{CHECKSUMS} does not list #{names.join(', ')} alone:#{difference(sums.keys, names)}"
    end

    names.each do |name|
      actual = sha256(from, name)
      raise Refusal, "#{name} has SHA-256 #{actual}, not the #{sums.fetch(name)} #{from}/#{CHECKSUMS} names" unless
        actual == sums.fetch(name)
    end
    published = Lota::PhoneEngine.sums(File.read(File.join(dir, CHECKSUMS)))
    clash = names & (Dir.children(dir) + published.keys)
    raise Refusal, "#{dir} already holds #{clash.join(', ')}" unless clash.empty?

    names.each { |name| FileUtils.cp(File.join(from, name), File.join(dir, name)) }
    File.write(File.join(dir, CHECKSUMS), published.merge(sums).sort.map { |name, sha256| "#{sha256}  #{name}\n" }.join)
    names
  rescue Lota::PhoneEngine::Failure => e
    raise Refusal, e.message
  end

  # The repository's release tags, oldest version first.
  def tags
    sorted(git("tag", "--list", "v*").split)
  end

  # The commit +tag+ points at, or nil when there is no such tag.
  def tagged(tag)
    output, status = Open3.capture2("git", "rev-parse", "--quiet", "--verify", "refs/tags/#{tag}^{commit}", chdir: @root)
    status.success? ? output.chomp : nil
  end

  # The full name of the commit +ref+ names.
  def commit(ref)
    git("rev-parse", "--verify", "#{ref}^{commit}").chomp
  end

  # The release tags on the commit +ref+ names itself, oldest first.
  def on(ref)
    sorted(git("tag", "--list", "v*", "--points-at", ref).split)
  end

  # The release tags on +sha+ or on a commit after it, oldest first: the
  # releases that already hold it.
  def covering(sha)
    sorted(git("tag", "--list", "v*", "--contains", sha).split)
  end

  # The newest release tag on a commit before +sha+, or nil: the release
  # whose notes +sha+'s notes follow. Tags on +sha+ itself are not before
  # it.
  def previous(sha)
    sha = commit(sha)
    sorted(git("tag", "--list", "v*", "--merged", sha).split).reject { |tag| tagged(tag) == sha }.last
  end

  # The file at +path+ as commit +ref+ has it, or nil when it has none.
  def show(ref, path)
    output, status = Open3.capture2("git", "show", "#{ref}:#{path}", chdir: @root, binmode: true)
    status.success? ? output.force_encoding(Encoding::UTF_8) : nil
  end

  # The CHANGELOG.md entries +sha+ adds since the release before it: those
  # of its [Unreleased] that the previous release's [Unreleased] did not
  # list. A commit tagged before the last release's dated section reached
  # trunk still lists that release's entries, and they are not its own.
  def added(sha)
    previous = previous(sha)
    entries = changelog(sha).unreleased
    previous ? Changelog.added(entries, changelog(previous).unreleased) : entries
  end

  # The notes of a release of +sha+: what it adds, as a section's body.
  def notes(sha)
    entries = added(sha)
    raise Refusal, "#{CHANGELOG} at #{sha[0, 12]} lists nothing new since #{previous(sha) || 'the start'}" if entries.empty?

    Changelog.body(entries)
  end

  # The versions of Ruby LOCKED_TOOLS names at +ref+, each once: none when
  # it is missing, and more than one when the platforms' downloads differ.
  def rubies(ref)
    show(ref, LOCKED_TOOLS).to_s.scan(RUBY).flatten.uniq.sort
  end

  # The day +tag+ was made, in UTC.
  def date(tag)
    seconds = git("for-each-ref", "--format=%(creatordate:unix)", "refs/tags/#{tag}").strip
    raise Refusal, "there is no tag #{tag}" if seconds.empty?

    Time.at(Integer(seconds)).utc.to_date
  end

  # The working tree's CHANGELOG.md with a dated section for each release
  # tag it has none for, oldest first, each listing what its commit added
  # and taking exactly that out of [Unreleased]. Returns the text and the
  # versions recorded. It reads only the tags, so it gives the same text
  # however often it runs, and puts back any section a failed push left
  # out.
  def record
    log = Changelog.new(read(CHANGELOG))
    recorded = tags.filter_map do |tag|
      number = tag.delete_prefix("v")
      next if log.released(number)

      log = log.record(number, date(tag), added(tag), changelog(tag).unreleased)
      number
    end
    [log.to_s, recorded]
  end

  # How the working tree's CHANGELOG.md disagrees with the tags: for each
  # release tag, a missing dated section, or one that lists other than
  # what the release added. A section CI did not write, from before
  # releases were recorded, must match the tag's own section word for
  # word.
  def check_changelog
    log = Changelog.new(read(CHANGELOG))
    tags.filter_map do |tag|
      number = tag.delete_prefix("v")
      own = changelog(tag).released_text(number)
      if !log.released(number)
        "#{CHANGELOG} has no section for #{number}, which #{tag} released"
      elsif own ? log.released_text(number) != own : sorted_entries(log.released(number)) != sorted_entries(added(tag))
        "#{CHANGELOG}'s section for #{number} lists other than #{tag} released"
      end
    end
  end

  # Checks that +dir+ holds exactly one gem of +number+ for each of
  # +platforms+, each the gem its <tt>.sha256</tt> file names by its
  # SHA-256, and replaces those files with one SHA256SUMS for them all.
  # Returns the gems' names.
  def assemble(dir, number, platforms)
    expected = platforms.map { |platform| "lota-#{number}-#{platform}.gem" }
    check_contents(dir, expected)
    platforms.zip(expected).each { |platform, gem| check_gem(dir, gem, number, platform) }
    File.write(File.join(dir, CHECKSUMS), expected.sort.map { |gem| "#{sha256(dir, gem)}  #{gem}\n" }.join)
    expected.each { |gem| File.delete(File.join(dir, "#{gem}.sha256")) }
    expected
  end

  # Writes the files under +path+ as they are at +ref+ into +dir+.
  def export(ref, path, dir)
    git("ls-tree", "-r", "--name-only", ref, "--", path).lines(chomp: true).each do |file|
      target = File.join(dir, file)
      FileUtils.mkdir_p(File.dirname(target))
      File.binwrite(target, git("show", "#{ref}:#{file}"))
    end
  end

  private def changelog(ref)
    text = show(ref, CHANGELOG) or raise Refusal, "#{ref} has no #{CHANGELOG}"
    Changelog.new(text)
  end

  private def sorted_entries(entries)
    entries.sort_by { |entry| [entry.heading.to_s, entry.text] }
  end

  # The release tags among +names+, oldest version first.
  private def sorted(names)
    names.grep(TAG).sort_by { |tag| Gem::Version.new(tag.delete_prefix("v")) }
  end

  private def check_contents(dir, expected)
    present = Dir.children(dir).sort
    wanted = expected.flat_map { |gem| [gem, "#{gem}.sha256"] }.sort
    return if present == wanted

    raise Refusal, "#{dir} is not one verified gem for each platform:#{difference(present, wanted)}"
  end

  # Builds the gem GEMSPEC describes at +path+, with ENGINES among its
  # files, in a Ruby of its own outside any bundle, as gem build runs.
  private def build_source_gem(path)
    script = 'spec = Gem::Specification.load(ARGV[0]); spec.files |= [ARGV[1]]; require "rubygems/package"; ' \
      "Gem::Package.build(spec, false, false, ARGV[2])"
    output, status = unbundled do
      Open3.capture2e(RbConfig.ruby, "-e", script, GEMSPEC, ENGINES, path, chdir: @root)
    end
    raise Refusal, "building #{File.basename(path)} failed:\n#{output}" unless status.success? && File.file?(path)
  end

  # Checks the source gem at +path+ is lota +number+ for every platform,
  # carries ENGINES as +pin+, and stops when it is installed here, as it
  # does on every desktop, with the message that names the precompiled
  # gems. +work+ is a folder to unpack and install it in.
  private def check_source_gem(path, number, pin, work)
    package = Gem::Package.new(path)
    spec = package.spec
    found = [spec.name, spec.version.to_s, spec.platform.to_s]
    raise Refusal, "#{File.basename(path)} holds #{found.join(' ')}, not lota #{number} ruby" unless
      found == ["lota", number, "ruby"]

    package.extract_files(File.join(work, "unpacked"))
    packed = File.join(work, "unpacked", ENGINES)
    raise Refusal, "#{File.basename(path)} does not carry the pin #{ENGINES} wrote" unless
      File.file?(packed) && File.read(packed) == pin

    home = File.join(work, "gems")
    output, status = unbundled do
      Open3.capture2e({ "GEM_HOME" => home, "GEM_PATH" => home }, *GemCommand.command, "install", "--norc",
        "--local", "--no-document", "--install-dir", home, path, chdir: work)
    end
    raise Refusal, "#{File.basename(path)} installed here; a source gem must stop and name the precompiled gems" if
      status.success?
    raise Refusal, "#{File.basename(path)} did not stop with its message:\n#{output}" unless
      output.include?(SOURCE_REFUSAL)
  end

  private def unbundled(&)
    defined?(Bundler) ? Bundler.with_unbundled_env(&) : yield
  end

  # The lines of the SHA256SUMS +text+ whose name begins with +prefix+,
  # ENGINE_ASSET or EXTENSION_ASSET, by name.
  private def bundle_sums(text, prefix)
    Lota::PhoneEngine.sums(text).select { |name, _| name.start_with?(prefix) }
  end

  # The files of the artifact KIND-PLATFORM in +from+ that a release
  # carries, the app +name+'s for +platform+, as pairs of the name each is
  # published under and its path. Refuses an artifact that is missing, or
  # that is not those files and APP_EXTRAS.
  private def app_files(from, kind, name, platform)
    artifact = "#{kind}-#{platform}"
    folder = File.join(from, artifact)
    raise Refusal, "#{from} has no artifact #{artifact}" unless File.directory?(folder)

    wanted = APP_FILES.fetch(platform).map { |suffix| "#{name}#{suffix}" }
    present = Dir.glob("**/*", base: folder).select { |path| File.file?(File.join(folder, path)) }.sort
    unless present == (wanted + APP_EXTRAS).sort
      raise Refusal, "#{artifact} is not #{wanted.join(', ')} and #{APP_EXTRAS.join(', ')}:" \
        "#{difference(present, wanted + APP_EXTRAS)}"
    end

    wanted.map { |file| [file.tr(" ", "."), File.join(folder, file)] }
  end

  # What is missing from +present+, and what it has beyond +wanted+.
  private def difference(present, wanted)
    missing = wanted - present
    extra = present - wanted
    "#{" missing #{missing.join(', ')};" unless missing.empty?}#{" unexpected #{extra.join(', ')};" unless extra.empty?}"
      .chomp(";")
  end

  # Refuses +pinned+, the names of a kind of bundle, the +noun+, unless
  # they are the asset the block gives for each of Lota::PhoneEngine::TARGETS.
  private def check_bundles(pinned, noun, &asset)
    assets = Lota::PhoneEngine::TARGETS.map(&asset)
    missing = assets - pinned
    extra = pinned - assets
    return if missing.empty? && extra.empty?

    raise Refusal, "the phone #{noun}' checksums are not one for each target:" \
      "#{" lacks #{missing.join(', ')};" unless missing.empty?}" \
      "#{" names #{extra.join(', ')}, which Lota does not build;" unless extra.empty?}".chomp(";")
  end

  private def check_gem(dir, gem, number, platform)
    spec = Gem::Package.new(File.join(dir, gem)).spec
    found = [spec.name, spec.version.to_s, spec.platform.to_s]
    raise Refusal, "#{gem} holds #{found.join(' ')}, not lota #{number} #{platform}" unless found == ["lota", number, platform]

    recorded = File.read(File.join(dir, "#{gem}.sha256")).split.first
    actual = sha256(dir, gem)
    raise Refusal, "#{gem} has SHA-256 #{actual}, not the #{recorded} its delivery verified" unless actual == recorded
  end

  private def sha256(dir, gem)
    Digest::SHA256.file(File.join(dir, gem)).hexdigest
  end

  private def git(*arguments)
    output, status = Open3.capture2e("git", *arguments, chdir: @root)
    raise Refusal, "git #{arguments.join(' ')} failed:\n#{output}" unless status.success?

    output
  end

  private def read(path)
    File.read(File.join(@root, path), encoding: Encoding::UTF_8)
  end

  private def binread(path)
    File.binread(File.join(@root, path))
  end

  # Writes bytes as they are, so that Windows' Ruby, which writes a text
  # file's newlines as CRLF, leaves the file's LFs alone.
  private def binwrite(path, content)
    File.binwrite(File.join(@root, path), content)
  end
end
