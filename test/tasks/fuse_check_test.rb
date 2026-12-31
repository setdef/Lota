# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require "digest"
require "rbconfig"
require "lota/version"
require "lota/notices"
require_relative "../../tasks/lovetest_image"

# .github/fuse_check.rb, run as .github/fuser_apps.sh runs it: on what an
# app that the fuser made printed when it ran, and on the notices it
# carries. The apps here are stand-ins, a folder and a text apiece, so
# these show what the check passes and fails, and not what an app prints.
class FuseCheckTest < Minitest::Test
  include TreeHelper

  parallelize_me!

  SCRIPT = File.join(ROOT, ".github/fuse_check.rb")
  SCREENSHOT = File.join(ROOT, "vendor/love/testing/output/expected/love.test.graphics.captureScreenshot-1.png")

  # The script's exit status, the lines of its output, and the checks it
  # reports as failed.
  def check(*, dir: ROOT)
    output, status = Open3.capture2e(RbConfig.ruby, SCRIPT, *, chdir: dir)
    [status.exitstatus, output.lines(chomp: true), output.scan(/^FAILED: (.*)$/).flatten]
  end

  # What a game of test/games prints, with +lines+ besides.
  def printed(identity:, fused: true, directory: "/home/you/.local/share/#{identity}", lines: [])
    said = [
      "fused: #{fused}",
      "identity: #{identity}",
      "saved: true",
      "OpenAL Soft: 1 source playing",
      "save directory: #{directory}",
      "yjit: true",
    ]
    (said + lines).map { |line| "#{line}\n" }.join
  end

  # The check of +game+ that quit with +status+ and printed +output+.
  def run_of(game, output, status: "3", errors: nil, backend: nil)
    in_tree do |root|
      arguments = [status, write(root, "out", output), game]
      arguments += [write(root, "err", errors), backend] if errors
      check(*arguments)
    end
  end

  # What test/games/fuse prints, over its two runs.
  def fuse_output(screenshot: SCREENSHOT, runs: ["run: 41 nil", "run: 41 41.0"])
    printed(identity: "FuseCheck", lines: [*runs, "screenshot: #{screenshot}"])
  end

  def test_an_app_that_did_what_its_game_asks_passes_and_says_each_check
    status, lines, failed = run_of("fuser", printed(identity: "FuserCheck", lines: ["helper from the app: true"]))

    assert_equal [0, []], [status, failed], lines.join("\n")
    assert_equal [
      "ok: it quit with 3",
      "ok: it ran fused",
      "ok: its identity is t.identity",
      "ok: it saved a file",
      "ok: it played its sound",
      "ok: it saves under its identity alone",
      "ok: it printed helper from the app: true",
      "yjit: true",
    ], lines
  end

  # Each way an app can miss, and the one check that says so.
  def test_each_thing_an_app_does_not_do_fails_its_check
    good = printed(identity: "FuserCheck", lines: ["helper from the app: true"])
    {
      "it ran fused" => good.sub("fused: true", "fused: false"),
      "its identity is t.identity" => good.sub("identity: FuserCheck", "identity: Lota"),
      "it saved a file" => good.sub("saved: true", "saved: false"),
      "it played its sound" => good.sub("1 source playing", "0 sources playing"),
      "it saves under its identity alone" => good.sub("share/FuserCheck", "share/Lota/FuserCheck"),
      "it printed helper from the app: true" => good.sub("helper from the app: true", "helper from the app: false"),
    }.each do |named, output|
      status, _, failed = run_of("fuser", output)

      assert_equal [1, [named]], [status, failed], named
    end

    elsewhere = run_of("fuser", good.sub("share/FuserCheck", "share/other"))

    assert_equal [1, ["it saves under its identity alone"]], [elsewhere[0], elsewhere[2]]
    status, _, failed = run_of("fuser", good, status: "0")

    assert_equal [1, ["it quit with 3"]], [status, failed]
  end

  def test_a_windows_save_directory_is_split_at_its_backslashes
    output = printed(identity: "FuserCheck", directory: "C:\\Users\\you\\AppData\\Roaming\\FuserCheck",
      lines: ["helper from the app: true"])

    assert_equal 0, run_of("fuser", output).first
  end

  def test_an_app_that_lota_played_runs_unfused_and_saves_under_lotas_folder
    good = printed(identity: "FuserCheck", fused: false, directory: "/home/you/.local/share/lota/fusercheck",
      lines: ["helper from the app: false"])
    status, lines, failed = run_of("played", good)

    assert_equal [0, []], [status, failed], lines.join("\n")
    assert_includes lines, "ok: it ran unfused"
    # macOS and Windows name their folders with capitals.
    assert_equal 0, run_of("played", good.sub("lota/fusercheck", "Lota/FuserCheck")).first
    status, _, failed = run_of("played", good.sub("share/lota/fusercheck", "share/fusercheck"))

    assert_equal [1, ["it saves under its identity in Lota's folder"]], [status, failed]
  end

  # Each game's identity, and the lines only its gems print.
  def test_every_game_has_its_identity_and_its_gems_lines
    {
      "fuse_gems" => ["FuseCheckGems", ["rainbow: 3.0.0", "rainbow from the app: true", 'rainbow says: "\e[31mok\e[0m"']],
      "fuse_path_gems" => [
        "FuseCheckPathGems",
        [
          "sample_helper: 0.1.0",
          "sample_helper from the app: true",
          'sample_helper says: "OK!"',
          "sample_tool in the app: false",
        ],
      ],
      "fuse_native" => ["FuseCheckNative", ["fast_blank: true false", "fast_blank from the app: true"]],
    }.each do |game, (identity, lines)|
      status, said, failed = run_of(game, printed(identity:, lines:))

      assert_equal [0, []], [status, failed], said.join("\n")
      _, _, missing = run_of(game, printed(identity:))

      assert_equal lines.map { |line| "it printed #{line}" }, missing
    end
  end

  def test_the_restarting_game_passes_with_its_two_runs_and_its_screenshot
    status, lines, failed = run_of("fuse", fuse_output)

    assert_equal [0, []], [status, failed], lines.join("\n")
    assert_includes lines, "screenshot: 0 pixels differ"
  end

  def test_the_restarting_game_fails_unless_it_restarts_once_in_its_process_with_its_value
    restarted = "it restarted once, with the value it chose"
    {
      ["run: 41 nil"] => [restarted, "each run was the same process"],
      ["run: 41 nil", "run: 41 41.0", "run: 41 41.0"] => [restarted, "each run was the same process"],
      ["run: 41 41.0", "run: 41 41.0"] => [restarted],
      ["run: 41 nil", "run: 41 nil"] => [restarted],
      ["run: 41 nil", "run: 57 41.0"] => ["each run was the same process"],
    }.each do |runs, named|
      _, _, failed = run_of("fuse", fuse_output(runs:))

      assert_equal named, failed, runs.inspect
    end
  end

  # +image+ as an 8-bit RGBA PNG (RFC 2083), with no filter on a row.
  def png(image)
    rows = image.pixels.each_slice(image.width).map { |row| "\0#{row.flatten.pack('C*')}" }.join
    chunks = {
      "IHDR" => [image.width, image.height, 8, 6, 0, 0, 0].pack("NNC5"),
      "IDAT" => Zlib.deflate(rows),
      "IEND" => "",
    }
    LovetestImage::SIGNATURE + chunks.map do |type, data|
      [data.bytesize].pack("N") + type + data + [Zlib.crc32(type + data)].pack("N")
    end.join
  end

  def test_a_screenshot_that_differs_says_how_many_pixels_and_the_first_ten
    expected = LovetestImage.read(SCREENSHOT)
    pixels = expected.pixels.each_with_index.map do |(red, green, blue, alpha), index|
      (index < 12) ? [255 - red, green, blue, alpha] : [red, green, blue, alpha]
    end
    in_tree do |root|
      File.binwrite(File.join(root, "shot.png"), png(expected.with(pixels:)))
      status, lines, failed = run_of("fuse", fuse_output(screenshot: File.join(root, "shot.png")))

      assert_equal [1, ["its screenshot is the image Lövetest's captureScreenshot test expects"]], [status, failed]
      assert_includes lines, "screenshot: 12 pixels differ"
      assert_equal 10, lines.grep(/\A  at \d+,\d+: /).size
      assert_includes lines, "  at 0,0: #{pixels.first.join(',')}, not #{expected.pixels.first.join(',')}"
    end
  end

  def test_a_screenshot_that_is_missing_or_no_image_fails
    named = "its screenshot is the image Lövetest's captureScreenshot test expects"
    in_tree do |root|
      not_png = write(root, "shot.png", "not an image")
      status, lines, failed = run_of("fuse", fuse_output(screenshot: not_png))

      assert_equal [1, [named]], [status, failed]
      assert_includes lines, "screenshot: #{not_png} is not a PNG"
      assert_equal [named], run_of("fuse", fuse_output(screenshot: File.join(root, "none.png"))).last
      assert_equal [named], run_of("fuse", printed(identity: "FuseCheck", lines: ["run: 41 nil", "run: 41 41.0"])).last
    end
  end

  def test_with_the_errors_and_a_backend_openal_soft_must_have_opened_a_device_through_it
    output = printed(identity: "FuserCheck", lines: ["helper from the app: true"])
    errors = "[ALSOFT] (II) Initialized backend \"wasapi\"\n[ALSOFT] (II) Created device 0x1, \"Speakers\"\n"
    status, lines, = run_of("fuser", output, errors:, backend: "wasapi")

    assert_equal 0, status, lines.join("\n")
    assert_includes lines, "ok: OpenAL Soft chose its wasapi backend"
    assert_includes lines, "ok: OpenAL Soft opened a device"
    assert_equal ["OpenAL Soft chose its pulse backend"], run_of("fuser", output, errors:, backend: "pulse").last
    none = "[ALSOFT] (II) Initialized backend \"wasapi\"\n"

    assert_equal ["OpenAL Soft opened a device"], run_of("fuser", output, errors: none, backend: "wasapi").last
  end

  # A folder holding the notices that Lota writes for +platform+, and every
  # file they name, as an app made by the fuser holds them. Yields the
  # folder and the path of NOTICES.txt, once +license+, the components'
  # credit or their list is changed by the block given to #change.
  def app(platform: "arm64-darwin", components: notices_components, texts: license_texts)
    in_tree do |root|
      folder = File.join(root, "app")
      archive = write(folder, "gem/sources/openal-soft-1.24.3.tar.bz2", "source")
      components = components.map do |component|
        source = component.source
        component = component.with(source: source.with(sha256: Digest::SHA256.file(archive).hexdigest)) if source
        component.within("app/gem")
      end
      components.each { |component| write(root, component.file, "binary") }
      notices = Lota.const_get(:Notices).new(components:, texts:, platform:, gem_folder: "app/gem").text
      write(root, "app/NOTICES.txt", notices)
      write(root, "notices/NOTICES.txt", "Ruby")
      yield root, File.join(folder, "NOTICES.txt")
    end
  end

  def component(name, license:, file: "lib/lota/native.so", separate: false, version: nil, credit: nil, source: nil)
    Lota.const_get(:Notices)::Component.new(name:, version:, license:, copyright: ["2026 Someone"], credit:, file:,
      separate:, source:)
  end

  def notices_components
    credit = "Portions of this software are copyright © 2024 The FreeType Project (www.freetype.org). All rights " \
      "reserved. This software is based in part of the work of the FreeType Team."
    source = Lota.const_get(:Notices)::Source.new(file: "sources/openal-soft-1.24.3.tar.bz2",
      url: "https://openal-soft.org/openal-soft-1.24.3.tar.bz2", sha256: "", license: ["LGPL-2.0-or-later"])
    [
      component("LÖVE", version: "12.0", license: ["Zlib"]),
      component("FreeType", version: "2.13.3", license: ["FTL OR (MIT AND Zlib)"], credit:),
      component("OpenAL Soft", version: "1.24.3", license: ["LGPL-2.0-or-later"], file: "lib/lota/libraries/openal",
        separate: true, source:),
    ]
  end

  def license_texts
    { "AGPL-3.0-or-later" => "GNU AFFERO GENERAL PUBLIC LICENSE\n" }.merge(
      %w[Zlib FTL MIT LGPL-2.0-or-later].to_h { |id| [id, "The text of #{id}\n"] }
    )
  end

  # The checks that fail once NOTICES.txt has +from+ replaced by +to+, on
  # every occurrence.
  def failed_with(from, to)
    app do |root, path|
      text = File.read(path, encoding: Encoding::UTF_8)
      assert_includes text, from
      File.write(path, text.gsub(from) { to })
      status, _, failed = check("notices", root, "arm64-darwin")

      assert_equal 1, status
      return failed
    end
  end

  def test_notices_that_lota_writes_pass_and_print_all_but_the_copyrights_and_license_texts
    %w[arm64-darwin x64-mingw-ucrt].each do |platform|
      app(platform:) do |root, _|
        status, lines, failed = check("notices", root, platform)

        assert_equal [0, []], [status, failed], lines.join("\n")
        assert_includes lines, "OpenAL Soft 1.24.3"
        refute_includes lines, "  Copyright 2026 Someone"
        refute_includes lines, "==== Zlib ===="
        assert_includes lines, "ok: every path it names is in the app (4)"
        assert_includes lines, "ok: it holds the text of every license it names (5)"
      end
    end
  end

  def test_each_thing_the_notices_lack_fails_its_check
    {
      ["This app is for arm64-darwin. ", "This app is for another. "] => "it was written for arm64-darwin",
      ["Lota #{Lota::VERSION}\n  Copyright", "Lota\n  Copyright"] => "it opens with Lota's own license statement",
      ["GNU AFFERO GENERAL PUBLIC LICENSE", "GPL"] => "it holds the AGPL's text",
      ["LÖVE 12.0\n", "LOVE 12.0\n"] => "it names LÖVE",
      ["work of the FreeType Team.", "work."] => "it credits FreeType in its license's words",
      ["A library of its own, app/gem", "Compiled into Lota's extension, app/gem"] =>
        "it names OpenAL Soft, a library of its own",
      ["==== Zlib ====", "==== zlib ===="] => "it holds the text of every license it names (5)",
    }.each do |(from, to), named|
      assert_equal [named], failed_with(from, to), named
    end
  end

  def test_the_source_of_openal_soft_must_be_there_and_be_the_archive_named
    app do |root, _|
      File.write(File.join(root, "app/gem/sources/openal-soft-1.24.3.tar.bz2"), "another")

      assert_equal ["that source is the archive it names"], check("notices", root, "arm64-darwin").last
      File.delete(File.join(root, "app/gem/sources/openal-soft-1.24.3.tar.bz2"))

      gone = [
        "it says where OpenAL Soft's source is",
        "that source is the archive it names",
        "every path it names is in the app (4)",
      ]

      assert_equal gone, check("notices", root, "arm64-darwin").last
    end

    failed = failed_with("  Source: app/gem/sources/openal-soft-1.24.3.tar.bz2\n", "")

    assert_equal ["it says where OpenAL Soft's source is", "that source is the archive it names"], failed
  end

  def test_an_app_without_fledges_notices_or_a_named_file_fails
    app do |root, _|
      File.delete(File.join(root, "notices/NOTICES.txt"))

      assert_equal ["Fledge's notices/NOTICES.txt is beside its app folder"], check("notices", root, "arm64-darwin").last
    end
    app do |root, _|
      File.delete(File.join(root, "app/gem/lib/lota/native.so"))

      assert_equal ["every path it names is in the app (4)"], check("notices", root, "arm64-darwin").last
    end
  end

  # Notices that name no paths name nothing to look for.
  def test_notices_that_name_too_few_paths_fail
    app do |root, path|
      File.write(path, File.read(path, encoding: Encoding::UTF_8).gsub(/^.*(In this app|Source): .*\n/, "")
        .gsub(/^(Compiled into|A library of its own).*\n/, ""))

      assert_includes check("notices", root, "arm64-darwin").last, "every path it names is in the app (0)"
    end
  end

  def test_an_app_without_its_notices_fails_that_alone
    in_tree do |root|
      status, lines, failed = check("notices", root, "arm64-darwin")

      assert_equal [1, ["the app holds app/NOTICES.txt"]], [status, failed], lines.join("\n")
    end
  end

  # An expression of licenses names each, and needs each one's text.
  def test_each_license_of_an_expression_needs_its_text
    failed = failed_with("==== MIT ====", "==== mit ====")

    assert_equal ["it holds the text of every license it names (5)"], failed
  end

  def test_the_screenshot_to_match_is_the_one_lovetest_names
    assert_equal File.basename(SCREENSHOT), LovetestImage::SCREENSHOT
  end
end
