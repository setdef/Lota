# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../quiet_stderr"
require_relative "../replaced_method"
require_relative "../../ext/lota/phone/engine"
require_relative "../../ext/lota/phone/target"
require "digest"
require "stringio"
require "zlib"

# Lota::PhoneEngine fetches a phone's prebuilt engine from a release, by
# the SHA-256 the gem pins, and unpacks it. Its transport is a fake here,
# answering as a release's host does, so the test reaches no network.
class PhoneEngineTest < Minitest::Test
  include QuietStderr
  include TreeHelper
  include ReplacedMethod

  Answer = Lota::PhoneEngine::Answer
  TARGET = "android-x86_64"
  URL = "https://github.com/setdef/Lota/releases/download/v1.2.3/"

  # A tree of the engine files a gem carries, and their digest.
  def ext(root)
    write(root, "ext/CMakeLists.txt", "project(lota)\n")
    write(root, "ext/engine/CMakeLists.txt", "add_library(lota_engine)\n")
    write(root, "ext/engine/physics.patch", "--- a\n+++ b\n")
    File.join(root, "ext")
  end

  # A gzipped bundle holding +files+ and a manifest for +target+ built from
  # the engine files with +digest+.
  def bundle(digest:, target: TARGET, files: { "lib/liblota_engine.a" => "!<arch>\n" })
    manifest = JSON.generate({ "target" => target, "engine_digest" => digest })
    tar = StringIO.new(+"".b)
    Lota::PhoneEngine::Tar.write(tar, files.merge("manifest.json" => manifest))
    gzip = StringIO.new(+"".b)
    writer = Zlib::GzipWriter.new(gzip)
    writer.write(tar.string)
    writer.finish
    gzip.string
  end

  # A pin of +body+ as the bundle release v1.2.3 published.
  def pin(body, asset: Lota::PhoneEngine.asset(TARGET))
    "release v1.2.3\n#{Digest::SHA256.hexdigest(body)}  #{asset}\n"
  end

  # A host that answers from +routes+, a Hash of each URL to its Answer, and
  # records what was asked.
  def host(routes)
    asked = []
    transport = lambda do |uri|
      asked << uri.to_s
      routes.fetch(uri.to_s) { Answer.new(status: 404, location: nil, body: "") }
    end
    [transport, asked]
  end

  # The engine for TARGET, fetching from the pinned release unless +url+
  # names a mirror.
  def engine(ext, pin:, transport:, url: nil, out: StringIO.new, pause: -> (_) {})
    Lota::PhoneEngine.new(TARGET, ext:, pin:, url:, out:, transport:, pause:)
  end

  def test_fetch_follows_the_release_redirect_checks_the_pinned_sha256_and_unpacks_the_bundle
    in_tree do |root|
      ext = ext(root)
      body = bundle(digest: Lota::PhoneEngine.digest(ext), files: {
"lib/liblota_engine.a" => "engine",
"include/0/love/common/Object.h" => "#pragma once\n",
})
      transport, asked = host(
        "#{URL}lota-engine-android-x86_64.tar.gz" =>
          Answer.new(status: 302, location: "https://objects.example.com/asset?sig=1", body: ""),
        "https://objects.example.com/asset?sig=1" => Answer.new(status: 200, location: nil, body:)
      )

      folder = engine(ext, pin: pin(body), transport:).fetch(cache: File.join(root, "cache"))

      assert_equal File.join(root, "cache", Digest::SHA256.hexdigest(body), TARGET), folder
      assert_equal "engine", File.read(File.join(folder, "lib/liblota_engine.a"))
      assert_equal "#pragma once\n", File.read(File.join(folder, "include/0/love/common/Object.h"))
      assert_equal 2, asked.size
    end
  end

  def test_a_download_is_announced_on_standard_error_before_it_asks
    in_tree do |root|
      ext = ext(root)
      body = bundle(digest: Lota::PhoneEngine.digest(ext))
      said = nil
      transport = lambda do |_|
        said = $stderr.string.dup
        Answer.new(status: 200, location: nil, body:)
      end
      capture_io { engine(ext, pin: pin(body), transport:).fetch(cache: File.join(root, "cache")) }
      kept = File.join(root, "cache", Digest::SHA256.hexdigest(body))

      assert_equal "Lota is downloading its prebuilt engine for android-x86_64, lota-engine-android-x86_64.tar.gz, " \
        "from #{URL}lota-engine-android-x86_64.tar.gz, to keep it in #{kept}\n", said
    end
  end

  def test_a_redirect_and_a_second_try_are_announced_without_their_secrets
    in_tree do |root|
      ext = ext(root)
      body = bundle(digest: Lota::PhoneEngine.digest(ext))
      answers = [
        Answer.new(status: 503, location: nil, body: ""),
        Answer.new(status: 302, location: "https://stored.example.com/asset?token=secret#part", body: ""),
        Answer.new(status: 200, location: nil, body:),
      ]
      said = []
      transport = lambda do |_|
        said << $stderr.string.lines.last[/, from (.*), to keep it/, 1]
        answers.shift
      end
      capture_io do
        engine(ext, pin: pin(body), transport:, url: "https://me:password@mirror.example.com/lota/")
          .fetch(cache: File.join(root, "cache"))
      end

      asset = "https://mirror.example.com/lota/lota-engine-android-x86_64.tar.gz"
      assert_equal [asset, asset, "https://stored.example.com/asset"], said
    end
  end

  MIRROR = "https://me:hunter2@mirror.example.com/lota/?key=hunter2#hunter2"

  # What a developer reads of a fetch from +url+ that fails: the Failure
  # with its causes, and what was printed before it.
  def read_of_a_failed_fetch(answer, url: MIRROR)
    in_tree do |root|
      out = StringIO.new
      error = nil
      _, err = capture_io do
        error = assert_raises(Lota::PhoneEngine::Failure) do
          engine(ext(root), pin: pin("x"), transport: -> (uri) { answer.call(uri) }, url:, out:)
            .fetch(cache: File.join(root, "cache"))
        end
      end
      error.full_message(highlight: false) + out.string + err
    end
  end

  def answering(status, location: nil, body: "")
    -> (_) { Answer.new(status:, location:, body:) }
  end

  def assert_names_the_asset_without_the_password(read)
    assert_includes read, "https://mirror.example.com/lota/lota-engine-android-x86_64.tar.gz"
    refute_match(/hunter2/, read)
  end

  def test_a_missing_asset_is_reported_without_the_mirrors_password
    assert_names_the_asset_without_the_password(read_of_a_failed_fetch(answering(404)))
  end

  def test_a_server_that_stays_down_is_reported_without_the_mirrors_password
    assert_names_the_asset_without_the_password(read_of_a_failed_fetch(answering(503)))
  end

  def test_a_wrong_checksum_is_reported_without_the_mirrors_password
    assert_names_the_asset_without_the_password(read_of_a_failed_fetch(answering(200, body: "y")))
  end

  def test_redirects_without_end_are_reported_without_the_mirrors_password
    assert_names_the_asset_without_the_password(read_of_a_failed_fetch(answering(302, location: "?again=hunter2")))
  end

  def test_an_address_that_cannot_be_read_is_refused_without_quoting_it
    read = read_of_a_failed_fetch(answering(200), url: "https://me:hunter 2@mirror.example.com/lota/")

    assert_match(/--with-lota-engine-url is not an address/, read)
    refute_match(/hunter 2/, read)
  end

  def test_a_redirect_to_an_address_that_cannot_be_read_is_refused_without_quoting_it
    read = read_of_a_failed_fetch(answering(302, location: "https://stored.example.com/a b?sig=hunter2"))

    assert_match(/redirects to what is not an address/, read)
    assert_names_the_asset_without_the_password(read)
  end

  def test_fetch_refuses_bytes_other_than_the_pinned_ones_and_keeps_nothing
    in_tree do |root|
      ext = ext(root)
      body = bundle(digest: Lota::PhoneEngine.digest(ext))
      transport, = host("#{URL}lota-engine-android-x86_64.tar.gz" => Answer.new(status: 200, location: nil,
        body: "#{body}tampered"))

      error = assert_raises(Lota::PhoneEngine::Failure) do
        engine(ext, pin: pin(body), transport:).fetch(cache: File.join(root, "cache"))
      end

      assert_match(/not the #{Digest::SHA256.hexdigest(body)} this Lota pins/, error.message)
      assert_empty Dir.glob("**/*.{gz,a}", base: File.join(root, "cache"))
    end
  end

  def test_fetch_downloads_once_and_reuses_what_it_unpacked
    in_tree do |root|
      ext = ext(root)
      body = bundle(digest: Lota::PhoneEngine.digest(ext))
      transport, asked = host("#{URL}lota-engine-android-x86_64.tar.gz" => Answer.new(status: 200, location: nil,
        body:))
      engine = engine(ext, pin: pin(body), transport:)

      first = engine.fetch(cache: File.join(root, "cache"))
      second = engine.fetch(cache: File.join(root, "cache"))

      assert_equal first, second
      assert_equal 1, asked.size
    end
  end

  def test_fetch_refuses_a_bundle_built_from_other_engine_files
    in_tree do |root|
      ext = ext(root)
      body = bundle(digest: Lota::PhoneEngine.digest(ext))
      write(root, "ext/engine/physics.patch", "--- a\n+++ b\n@@ changed @@\n")
      transport, = host("#{URL}lota-engine-android-x86_64.tar.gz" => Answer.new(status: 200, location: nil,
        body:))

      error = assert_raises(Lota::PhoneEngine::Failure) do
        engine(ext, pin: pin(body), transport:).fetch(cache: File.join(root, "cache"))
      end

      assert_match(/built from other engine files/, error.message)
      assert_match(/--with-lota-source/, error.message)
    end
  end

  def test_fetch_refuses_a_bundle_for_another_target
    in_tree do |root|
      ext = ext(root)
      body = bundle(digest: Lota::PhoneEngine.digest(ext), target: "android-arm64-v8a")
      transport, = host("#{URL}lota-engine-android-x86_64.tar.gz" => Answer.new(status: 200, location: nil,
        body:))

      error = assert_raises(Lota::PhoneEngine::Failure) do
        engine(ext, pin: pin(body), transport:).fetch(cache: File.join(root, "cache"))
      end

      assert_match(/for android-arm64-v8a, not android-x86_64/, error.message)
      refute_path_exists File.join(root, "cache", Digest::SHA256.hexdigest(body), TARGET)
    end
  end

  def test_a_gem_that_pins_no_bundle_says_to_build_from_source
    in_tree do |root|
      transport, asked = host({})

      error = assert_raises(Lota::PhoneEngine::Failure) do
        engine(ext(root), pin: "", transport:).fetch(cache: File.join(root, "cache"))
      end

      assert_match(/pins no prebuilt engine for android-x86_64/, error.message)
      assert_match(/--with-lota-source=DIR/, error.message)
      assert_empty asked
    end
  end

  def test_a_server_error_is_tried_again_and_a_missing_asset_is_not
    in_tree do |root|
      ext = ext(root)
      body = bundle(digest: Lota::PhoneEngine.digest(ext))
      answers = [Answer.new(status: 503, location: nil, body: ""), Answer.new(status: 200, location: nil, body:)]
      waits = []
      engine(ext, pin: pin(body), transport: -> (_) { answers.shift }, pause: -> (seconds) { waits << seconds })
        .fetch(cache: File.join(root, "cache"))

      assert_equal [5], waits

      missing, = host({})
      error = assert_raises(Lota::PhoneEngine::Failure) do
        engine(ext, pin: pin(body), transport: missing, pause: -> (_) { flunk "retried a 404" })
          .fetch(cache: File.join(root, "other"))
      end
      assert_match(/answered 404/, error.message)
    end
  end

  def test_a_server_down_for_four_minutes_is_waited_out
    in_tree do |root|
      ext = ext(root)
      body = bundle(digest: Lota::PhoneEngine.digest(ext))
      waited = 0
      transport = lambda do |_|
        Answer.new(status: (waited < 240) ? 503 : 200, location: nil, body: (waited < 240) ? "" : body)
      end

      engine(ext, pin: pin(body), transport:, pause: -> (seconds) { waited += seconds })
        .fetch(cache: File.join(root, "cache"))

      assert_operator waited, :>=, 240
    end
  end

  def test_the_digest_covers_the_engine_files_and_not_the_extension
    in_tree do |root|
      ext = ext(root)
      before = Lota::PhoneEngine.digest(ext)
      write(root, "ext/native/graphics.cpp", "// the extension\n")

      assert_equal before, Lota::PhoneEngine.digest(ext)

      write(root, "ext/engine/dependencies_ios.cmake", "set(X 1)\n")

      refute_equal before, Lota::PhoneEngine.digest(ext)
    end
  end

  def test_sums_reads_what_sha256sum_writes_and_refuses_anything_else
    sha = "a" * 64

    assert_equal({ "x.tar.gz" => sha, "y.tar.gz" => sha },
      Lota::PhoneEngine.sums("#{sha}  x.tar.gz\n\n#{sha.upcase} *y.tar.gz\n"))
    assert_raises(Lota::PhoneEngine::Failure) { Lota::PhoneEngine.sums("not a checksum  x.tar.gz\n") }
  end

  # A clone's version names no release, so the pin names the one that
  # published the bundles, and a mirror stands in for it when asked.
  def test_the_pin_names_the_release_to_fetch_from_and_a_mirror_replaces_it
    in_tree do |root|
      ext = ext(root)
      body = bundle(digest: Lota::PhoneEngine.digest(ext))
      mirror = "https://mirror.example.com/lota/"
      transport, asked = host("#{mirror}lota-engine-android-x86_64.tar.gz" => Answer.new(status: 200, location: nil,
        body:))

      engine(ext, pin: pin(body), transport:, url: mirror).fetch(cache: File.join(root, "cache"))

      assert_equal ["#{mirror}lota-engine-android-x86_64.tar.gz"], asked

      error = assert_raises(Lota::PhoneEngine::Failure) do
        engine(ext, pin: pin(body).sub("release v1.2.3\n", ""), transport:).fetch(cache: File.join(root, "other"))
      end
      assert_match(/names no release to fetch lota-engine-android-x86_64.tar.gz from/, error.message)
    end
  end

  def test_pin_reads_one_release_and_the_checksums_and_pin_text_writes_them
    sha = "b" * 64
    text = Lota::PhoneEngine.pin_text("v0.5.0", "#{sha}  y.tar.gz\n#{sha}  x.tar.gz\n")

    assert_equal "release v0.5.0\n#{sha}  x.tar.gz\n#{sha}  y.tar.gz\n", text
    assert_equal Lota::PhoneEngine::Pin.new(release: "v0.5.0", sums: { "x.tar.gz" => sha, "y.tar.gz" => sha }),
      Lota::PhoneEngine.pin(text)
    assert_raises(Lota::PhoneEngine::Failure) { Lota::PhoneEngine.pin("release v1\nrelease v2\n") }
    assert_raises(Lota::PhoneEngine::Failure) { Lota::PhoneEngine.pin("release 0.0.1.dev\n") }
  end

  def test_the_cache_is_lotas_folder_in_the_users_cache
    assert_equal "/x/lota/phone-engine", Lota::PhoneEngine.cache({ "XDG_CACHE_HOME" => "/x", "HOME" => "/h" })
    assert_equal "/h/.cache/lota/phone-engine", Lota::PhoneEngine.cache({ "XDG_CACHE_HOME" => "", "HOME" => "/h" })
  end

  def test_a_target_lota_does_not_build_is_refused
    assert_raises(Lota::PhoneEngine::Failure) { Lota::PhoneEngine.new("android-armeabi-v7a", ext: "/x", pin: "") }
  end

  # A host that answers each request for the asset with +body+.
  def release(body)
    host("#{URL}#{Lota::PhoneEngine.asset(TARGET)}" => Answer.new(status: 200, location: nil, body:))
  end

  def test_an_unpacked_bundle_is_used_without_its_archive_and_checked_each_time
    in_tree do |root|
      ext = ext(root)
      body = bundle(digest: Lota::PhoneEngine.digest(ext))
      transport, asked = release(body)
      engine = engine(ext, pin: pin(body), transport:)
      folder = engine.fetch(cache: File.join(root, "cache"))
      File.delete(File.join(File.dirname(folder), engine.asset))

      assert_equal folder, engine.fetch(cache: File.join(root, "cache"))
      assert_equal 1, asked.size

      write(root, "ext/engine/physics.patch", "--- a\n+++ b\n@@ changed @@\n")
      assert_raises(Lota::PhoneEngine::Failure) { engine.fetch(cache: File.join(root, "cache")) }
    end
  end

  def test_a_downloaded_archive_is_unpacked_again_and_a_damaged_one_fetched_again
    in_tree do |root|
      ext = ext(root)
      body = bundle(digest: Lota::PhoneEngine.digest(ext))
      transport, asked = release(body)
      engine = engine(ext, pin: pin(body), transport:)
      folder = engine.fetch(cache: File.join(root, "cache"))
      archive = File.join(File.dirname(folder), engine.asset)
      FileUtils.rm_rf(folder)
      # What an interrupted build left half unpacked.
      write(File.dirname(folder), "#{TARGET}.part/stale", "")

      engine.fetch(cache: File.join(root, "cache"))

      assert_equal 1, asked.size
      refute_path_exists File.join(folder, "stale")

      FileUtils.rm_rf(folder)
      File.binwrite(archive, "half a download")
      engine.fetch(cache: File.join(root, "cache"))

      assert_equal 2, asked.size
    end
  end

  def test_a_redirect_may_give_a_path_on_the_same_host
    in_tree do |root|
      ext = ext(root)
      body = bundle(digest: Lota::PhoneEngine.digest(ext))
      transport, asked = host(
        "#{URL}#{Lota::PhoneEngine.asset(TARGET)}" => Answer.new(status: 307, location: "/stored/asset", body: ""),
        "https://github.com/stored/asset" => Answer.new(status: 200, location: nil, body:)
      )

      engine(ext, pin: pin(body), transport:).fetch(cache: File.join(root, "cache"))

      assert_equal "https://github.com/stored/asset", asked.last
    end
  end

  def test_a_folders_file_address_is_read_from_the_disk
    in_tree do |root|
      write(root, "asset", "bytes")

      assert_equal Answer.new(status: 200, location: nil, body: "bytes"),
        Lota::PhoneEngine.get(URI("file://#{root}/asset"))
    end
  end

  def test_the_targets_are_those_a_phones_ruby_is_read_as
    read = %w[x86_64-linux-android aarch64-linux-android].map { |arch| Lota::PhoneTarget.of(arch) }
    read << Lota::PhoneTarget.of("arm64-darwin") { true }
    read << Lota::PhoneTarget.of("arm64-darwin") { |macro| macro == "TARGET_OS_IOS" }

    assert_equal read.sort, Lota::PhoneEngine::TARGETS.sort
  end

  def test_the_digest_goes_by_the_files_names_and_not_the_order_they_are_listed_in
    in_tree do |root|
      ext = ext(root)
      patterns = Lota::PhoneEngine::DIGESTED
      before = Lota::PhoneEngine.digest(ext)

      assert_equal before, Lota::PhoneEngine.digest(ext, patterns.reverse)

      File.rename(File.join(ext, "engine/physics.patch"), File.join(ext, "engine/sound.patch"))

      refute_equal before, Lota::PhoneEngine.digest(ext)
    end
  end

  def test_pack_returns_the_bundles_sha256_and_writes_no_time_into_it
    in_tree do |root|
      path = File.join(root, "out/bundle.tar.gz")

      sha256 = Lota::PhoneEngine.pack(path, { "a" => "b" })

      assert_equal Digest::SHA256.file(path).hexdigest, sha256
      # gzip's MTIME, bytes 4 to 7 (RFC 1952, 2.3).
      assert_equal 1, File.binread(path)[4, 4].unpack1("V")
    end
  end

  # POSIX's ustar: folders before the files in them, and each header's
  # checksum the sum of its bytes, with the checksum's own read as spaces.
  def test_tar_writes_folders_first_and_each_headers_checksum
    tar = StringIO.new(+"".b)
    Lota::PhoneEngine::Tar.write(tar, { "b/c/file" => "" })
    headers = tar.string[0, 512 * 3].scan(/.{512}/m)

    assert_equal(["b/", "b/c/", "b/c/file"], headers.map { |header| header[0, 100].delete("\0") })
    headers.each do |header|
      spaced = header.dup.tap { |copy| copy[148, 8] = " " * 8 }
      assert_equal spaced.sum(0), header[148, 8].to_i(8)
    end
  end

  def test_tar_unpacks_a_folder_that_holds_nothing
    tar = StringIO.new(+"".b)
    Lota::PhoneEngine::Tar.write(tar, { "empty/file" => "" })

    in_tree do |root|
      Lota::PhoneEngine::Tar.extract(StringIO.new(tar.string[0, 512] + ("\0" * 1024)), root)

      assert_equal ["empty"], Dir.children(root)
      assert_empty Dir.children(File.join(root, "empty"))
    end
  end

  def test_sums_refuses_a_checksum_with_no_name
    assert_raises(Lota::PhoneEngine::Failure) { Lota::PhoneEngine.sums("#{'a' * 64}\n") }
  end

  def test_a_server_that_stays_down_is_given_up_on_after_every_wait
    in_tree do |root|
      ext = ext(root)
      waits = []
      transport = -> (_) { Answer.new(status: 500, location: nil, body: "") }

      error = assert_raises(Lota::PhoneEngine::Failure) do
        engine(ext, pin: pin("x"), transport:, pause: -> (seconds) { waits << seconds })
          .fetch(cache: File.join(root, "cache"))
      end

      assert_equal Lota::PhoneEngine::BACKOFF, waits
      assert_match(/did not download in 5 tries: .*answered 500/, error.message)
    end
  end

  def test_a_dropped_connection_is_tried_again
    in_tree do |root|
      ext = ext(root)
      body = bundle(digest: Lota::PhoneEngine.digest(ext))
      tries = 0
      transport = lambda do |_|
        raise Errno::ECONNRESET if (tries += 1) == 1

        Answer.new(status: 200, location: nil, body:)
      end

      engine(ext, pin: pin(body), transport:).fetch(cache: File.join(root, "cache"))

      assert_equal 2, tries
    end
  end

  def test_redirects_without_end_are_given_up_on
    in_tree do |root|
      asked = 0
      transport = lambda do |uri|
        asked += 1
        Answer.new(status: 302, location: uri.to_s, body: "")
      end

      error = assert_raises(Lota::PhoneEngine::Failure) do
        engine(ext(root), pin: pin("x"), transport:).fetch(cache: File.join(root, "cache"))
      end

      assert_match(/redirects more than 5 times/, error.message)
      assert_equal 6, asked
    end
  end

  def test_a_mirrors_address_needs_no_final_slash
    in_tree do |root|
      ext = ext(root)
      body = bundle(digest: Lota::PhoneEngine.digest(ext))
      transport, asked = host("https://mirror.example.com/lota/#{Lota::PhoneEngine.asset(TARGET)}" =>
        Answer.new(status: 200, location: nil, body:))

      engine(ext, pin: pin(body), transport:, url: "https://mirror.example.com/lota")
        .fetch(cache: File.join(root, "cache"))

      assert_equal 1, asked.size
    end
  end

  # Without a pin of its own a build reads the gem's, and without a
  # transport and a pause it asks the network and sleeps.
  def test_by_default_the_engine_reads_the_gems_pin_and_waits_by_sleeping
    pinned = Lota::PhoneEngine.pin(File.read(Lota::PhoneEngine::PIN)).sums.fetch(Lota::PhoneEngine.asset(TARGET))
    assert_equal pinned, Lota::PhoneEngine.new(TARGET, ext: "/x").sha256

    in_tree do |root|
      ext = ext(root)
      body = bundle(digest: Lota::PhoneEngine.digest(ext))
      answers = [Answer.new(status: 503, location: nil, body: ""), Answer.new(status: 200, location: nil, body:)]
      slept = []
      engine = Lota::PhoneEngine.new(TARGET, ext:, pin: pin(body), out: StringIO.new, transport: -> (_) { answers.shift })
      engine.define_singleton_method(:sleep) { |seconds| slept << seconds }

      engine.fetch(cache: File.join(root, "cache"))

      assert_equal [5], slept
    end
  end

  # A stand-in for Net::HTTP shows what Lota takes from a response, and not
  # what a server answers.
  def test_the_network_transport_takes_the_status_the_location_and_the_body_of_a_response
    response = Struct.new(:code, :headers, :body) do
      def [](name) = headers[name]
    end.new("302", { "location" => "https://example.com/next" }, "moved")
    asked = []
    get = -> (uri) do
      asked << uri
      response
    end

    replacing(Net::HTTP, :get_response, get) do
      assert_equal Answer.new(status: 302, location: "https://example.com/next", body: "moved"),
        Lota::PhoneEngine.get(URI("https://example.com/asset"))
    end
    assert_equal [URI("https://example.com/asset")], asked
  end

  def test_tar_unpacks_an_empty_file
    tar = StringIO.new(+"".b)
    Lota::PhoneEngine::Tar.write(tar, { "empty" => "", "full" => "f" })

    in_tree do |root|
      Lota::PhoneEngine::Tar.extract(StringIO.new(tar.string), root)

      assert_equal "", File.binread(File.join(root, "empty"))
      assert_equal "f", File.binread(File.join(root, "full"))
    end
  end

  def test_tar_refuses_a_path_its_header_cannot_hold
    ["#{'d' * 160}/name", "n" * 101, "dir/#{'n' * 101}"].each do |path|
      error = assert_raises(Lota::PhoneEngine::Failure, path) do
        Lota::PhoneEngine::Tar.write(StringIO.new(+"".b), { path => "" })
      end
      assert_match(/is too long for a tar archive/, error.message)
    end
  end

  def test_tar_refuses_what_is_not_a_ustar_archive
    in_tree do |root|
      error = assert_raises(Lota::PhoneEngine::Failure) do
        Lota::PhoneEngine::Tar.extract(StringIO.new("x" * 1024), root)
      end
      assert_match(/not a ustar archive/, error.message)
      assert_empty Dir.children(root)
    end
  end

  def test_tar_is_the_same_bytes_for_the_same_files_in_any_order_with_long_paths
    long = "include/3/#{'deep/' * 30}header.h"
    files = { "b.txt" => "b", "a/x.txt" => "x" * 700, long => "long" }
    one = StringIO.new(+"".b)
    two = StringIO.new(+"".b)

    Lota::PhoneEngine::Tar.write(one, files)
    Lota::PhoneEngine::Tar.write(two, files.to_a.reverse.to_h)

    assert_equal one.string, two.string
    in_tree do |root|
      Lota::PhoneEngine::Tar.extract(StringIO.new(one.string), root)

      assert_equal "x" * 700, File.read(File.join(root, "a/x.txt"))
      assert_equal "long", File.read(File.join(root, long))
      assert_equal "b", File.read(File.join(root, "b.txt"))
    end
  end

  def test_tar_refuses_a_path_outside_the_folder_and_a_link
    ["../escape.txt", "/etc/passwd", "a/../../b"].each do |path|
      tar = StringIO.new(+"".b)
      Lota::PhoneEngine::Tar.write(tar, { "ok.txt" => "" })
      block = tar.string.dup
      block[0, 100] = path.ljust(100, "\0")
      checksum_free = block[0, 512]

      in_tree do |root|
        assert_raises(Lota::PhoneEngine::Failure, path) do
          Lota::PhoneEngine::Tar.extract(StringIO.new(checksum_free + ("\0" * 1024)), root)
        end
        assert_empty Dir.children(root)
      end
    end

    link = StringIO.new(+"".b)
    Lota::PhoneEngine::Tar.write(link, { "ok.txt" => "" })
    linked = link.string.dup
    linked[156] = "2"
    in_tree do |root|
      assert_raises(Lota::PhoneEngine::Failure) { Lota::PhoneEngine::Tar.extract(StringIO.new(linked), root) }
    end
  end
end
