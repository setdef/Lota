# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../replaced_method"
require_relative "../../ipad/prepare"
require "json"
require "yaml"

# What the iOS kit's workflow makes of a game's repository and its inputs,
# which ipad/prepare.rb reads from KIT_ variables (doc/guide/ios-kit.md).
class IosKitLayoutTest < Minitest::Test
  include TreeHelper
  include ReplacedMethod

  def setup
    @before = ENV.to_h.select { |name, _| name.start_with?("KIT_") }
    @before.each_key { |name| ENV.delete(name) }
    @root = File.realpath(Dir.mktmpdir("lota-kit"))
    @repository = File.join(@root, "sample-game")
    @project = File.join(@root, "project")
    @json = File.join(@root, "kit.json")
    write(@repository, "main.rb", "puts 1\n")
  end

  def teardown
    ENV.delete_if { |name, _| name.start_with?("KIT_") }
    ENV.update(@before)
    FileUtils.rm_rf(@root)
  end

  # Runs layout for the game, with the inputs given as the workflow gives
  # them, and an icon unless the test gives another, since a plain one takes
  # the longest of all that layout does.
  def layout(**inputs)
    unless inputs.key?(:icon)
      KitIcon.write(File.join(@repository, "icon.png"), 1024, 1024, "")
      inputs[:icon] = "icon.png"
    end
    ENV.update("KIT_GAME_CLONE" => @repository, "KIT_PROJECT" => @project, "KIT_JSON" => @json, "KIT_LOTA_GEM" => "/lota")
    inputs.except(:expecting_refusal).each { |name, value| ENV["KIT_#{name.upcase}"] = value }
    @output, @errors = capture_io do
      @stopped = nil
      KitPrepare.layout
    rescue SystemExit => e
      @stopped = e
    end
    flunk "layout stopped: #{@errors}" if @stopped && !inputs[:expecting_refusal]
    JSON.parse(File.read(@json)) unless @stopped
  end

  # What layout says as it stops.
  def refusal(**inputs)
    layout(expecting_refusal: true, **inputs)

    assert_equal 1, @stopped&.status, "layout went on"
    @errors
  end

  def project(path) = File.read(File.join(@project, path))

  def plist = project(".lota-ios/host/Host/Info.plist").gsub(/<!--.*?-->/m, "")

  def test_without_a_program_the_game_is_booted_fused_from_a_folder_of_its_own
    write(@repository, "assets/a.txt", "a")
    %w[.git .bundle vendor/bundle vendor/cache].each { |left_out| write(@repository, "#{left_out}/x") }
    write(@repository, "vendor/kept.rb")

    layout

    game = File.join(@project, "game/sample-game")
    assert_equal "a", File.read(File.join(game, "assets/a.txt"))
    assert_path_exists File.join(game, "vendor/kept.rb")
    %w[.git .bundle vendor/bundle vendor/cache].each { |left_out| refute_path_exists File.join(game, left_out) }
    assert_includes project("main.rb"), %(Lota::Boot.new(File.join(__dir__, "game", "sample-game"), ARGV, fused: true).call)
  end

  def test_the_game_is_the_folder_game_path_names
    write(@repository, "games/pong/main.rb")

    settings = layout(game_path: "games/pong")

    assert_path_exists File.join(@project, "game/pong/main.rb")
    refute_path_exists File.join(@project, "game/pong/games")
    assert_equal "games/pong", settings.fetch("game_path")
  end

  # A link's target is what the game reads, and a link to nothing would stop
  # the copy.
  def test_a_link_to_a_file_is_copied_as_the_file_and_a_link_to_nothing_is_left_out
    File.symlink("main.rb", File.join(@repository, "linked.rb"))
    File.symlink("nothing", File.join(@repository, "dangling"))

    layout

    linked = File.join(@project, "game/sample-game/linked.rb")
    refute File.symlink?(linked)
    assert_equal "puts 1\n", File.read(linked)
    refute File.symlink?(File.join(@project, "game/sample-game/dangling"))
    refute_path_exists File.join(@project, "game/sample-game/dangling")
  end

  def test_a_link_to_a_folder_of_the_game_is_copied_as_the_folder
    write(@repository, "shared/a.txt", "a")
    File.symlink("shared", File.join(@repository, "assets"))

    layout

    assets = File.join(@project, "game/sample-game/assets")
    refute File.symlink?(assets)
    assert_equal "a", File.read(File.join(assets, "a.txt"))
  end

  # The game folder's links may lead anywhere in its repository.
  def test_a_link_to_a_folder_beside_the_game_in_the_repository_is_copied
    write(@repository, "games/pong/main.rb")
    write(@repository, "shared/a.txt", "a")
    File.symlink("../../shared", File.join(@repository, "games/pong/assets"))

    layout(game_path: "games/pong")

    assert_equal "a", project("game/pong/assets/a.txt")
  end

  def test_what_the_app_leaves_out_stays_out_through_a_link_too
    write(@repository, "games/pong/main.rb")
    write(@repository, "games/pong/vendor/bundle/x")
    write(@repository, "games/pong/vendor/kept.rb")
    write(@repository, ".git/config", "secret")
    File.symlink("vendor", File.join(@repository, "games/pong/libraries"))
    File.symlink("../../.git", File.join(@repository, "games/pong/history"))
    File.symlink("../../.git/config", File.join(@repository, "games/pong/config.txt"))

    layout(game_path: "games/pong")

    assert_path_exists File.join(@project, "game/pong/libraries/kept.rb")
    %w[libraries/bundle history config.txt].each { |path| refute_path_exists File.join(@project, "game/pong", path) }
  end

  def test_a_link_that_leads_out_of_the_repository_stops_the_kit
    write(@root, "secret.txt", "secret")
    write(@root, "secrets/key", "key")
    { "notes.txt" => "../secret.txt", "keys" => "../secrets" }.each do |link, target|
      File.symlink(target, File.join(@repository, link))

      assert_includes refusal, "::error::#{link} is a link that leads out of the game's repository, " \
        "so the kit can't take what it leads to; put the file or folder itself in its place, or remove the link\n", link
      refute_path_exists File.join(@project, "game/sample-game", link)
      File.delete(File.join(@repository, link))
    end
  end

  def test_a_link_out_of_the_repository_in_a_linked_folder_stops_the_kit
    write(@root, "secret.txt", "secret")
    write(@repository, "games/pong/main.rb")
    write(@repository, "shared/a.txt")
    File.symlink("../../secret.txt", File.join(@repository, "shared/notes.txt"))
    File.symlink("../../shared", File.join(@repository, "games/pong/assets"))

    assert_includes refusal(game_path: "games/pong"), "games/pong/assets/notes.txt is a link that leads out"
  end

  # A named program's project has no fledge.kdl of the game's, but takes the
  # version from it.
  def test_a_version_is_not_read_from_outside_the_repository
    write(@root, "fledge.kdl", %(version "9.9.9"\n))
    File.symlink("../fledge.kdl", File.join(@repository, "fledge.kdl"))

    assert_includes refusal(program: "main.rb"), "fledge.kdl is a link that leads out"
  end

  def test_folders_that_link_to_each_other_stop_the_kit
    %w[a b].each { |folder| write(@repository, "#{folder}/x") }
    File.symlink("../b", File.join(@repository, "a/to_b"))
    File.symlink("../a", File.join(@repository, "b/to_a"))

    assert_match %r{::error::(a/to_b/to_a|b/to_a/to_b) is a link to a folder that it is in, so a copy of the game would never end; remove the link\n}, refusal
  end

  def test_a_link_to_a_folder_above_the_game_stops_the_kit
    write(@repository, "games/pong/main.rb")
    File.symlink("..", File.join(@repository, "games/pong/up"))

    assert_includes refusal(game_path: "games/pong"), "games/pong/up is a link to a folder that it is in"
  end

  def test_links_that_lead_to_each_other_and_to_nothing_are_left_out
    File.symlink("two", File.join(@repository, "one"))
    File.symlink("one", File.join(@repository, "two"))

    layout

    %w[one two].each { |name| refute_path_exists File.join(@project, "game/sample-game", name) }
  end

  def test_an_earlier_project_is_taken_away
    write(@project, "stale.txt")

    layout

    refute_path_exists File.join(@project, "stale.txt")
  end

  # fledge.kdl is what fledge ios project reads.
  def test_fledge_is_told_the_app_its_program_and_the_host
    write(@repository, "fledge.kdl", %(name "Other"\nversion "2.3.4"\n))

    layout(display_name: "Sample Game", identifier: "org.example.pong")

    kdl = project("fledge.kdl")
    assert_includes kdl, %(name "SampleGame"\n)
    assert_includes kdl, %(version "2.3.4"\n)
    assert_includes kdl, %(program "main.rb" kind="windowed" identifier="org.example.pong" icon=".lota-ios/icon"\n)
    assert_includes kdl, %(ios {\n    host ".lota-ios/host"\n})
    assert_match(/^ship-ignored "Gemfile" "game" "main.rb"$/, kdl)
  end

  def test_an_app_of_a_game_that_states_no_version_is_1_0_0
    write(@repository, "fledge.kdl", %(name "Other"\n))

    assert_equal "1.0.0", layout.fetch("version")
  end

  def test_the_gemfile_asks_for_the_checkout_and_the_fledge_that_lota_builds_with
    layout

    gemfile = project("Gemfile")
    assert_includes gemfile, %(gem "lota", path: "/lota"\n)
    assert_includes gemfile, %(gem "fledge", "#{Lota.const_get(:Fuse).fledge_version}", group: :development\n)
  end

  def test_names_left_empty_come_from_the_repositorys_name
    settings = layout(game_repository: "someone/Sample-game")

    assert_equal "Sample-game", settings.fetch("display_name")
    assert_equal "SampleGame", settings.fetch("app_name")
    assert_equal "com.example.SampleGame", settings.fetch("identifier")
  end

  def test_without_a_repositorys_name_the_folder_gives_the_display_name
    assert_equal "sample-game", layout.fetch("display_name")
  end

  def test_an_app_name_is_the_display_names_ascii_letters_and_digits
    assert_equal "Eclair2", KitPrepare.app_name_for("éclair 2")
    assert_equal "DPong", KitPrepare.app_name_for("3D pong")
    assert_equal "LotaGame", KitPrepare.app_name_for("ゲーム")
  end

  def test_a_developers_app_name_is_the_targets
    assert_equal "Pong2", layout(app_name: "Pong2").fetch("app_name")
  end

  # A character that a folder can't have on every system is one no test can
  # give a folder on Windows.
  def test_the_games_folder_in_the_app_is_one_every_system_takes
    assert_equal "a_b_", KitPrepare.folder_name("a:b?. .")
    assert_equal "lotagame", KitPrepare.folder_name("...")
  end

  # The name goes into project.yml, which XcodeGen reads as YAML.
  def test_the_name_under_the_icon_is_any_text_on_one_line
    name = %(Say "hi": 100% #1 \\ ゲーム)

    layout(display_name: name)

    # Fledge fills the target's name in before XcodeGen reads the file.
    spec = YAML.safe_load(project(".lota-ios/host/project.yml").sub("@@NAME@@", "App"))
    assert_equal name, spec.dig("targets", "App", "settings", "base", "APP_DISPLAY_NAME")
  end

  def test_a_display_name_with_what_no_name_holds_stops_the_kit_with_what_one_may
    ["\n", "\r", "\t", "\u007F", "\u0085", "\u009F", "\u2028", "\u2029", "\uFFFE", "\uFFFF"].each do |character|
      name = "Sample#{character}Game"

      assert_includes refusal(display_name: name), "::error::display_name #{name.inspect} has a character that a name " \
        "can't hold: a name is any text but line breaks, control characters, U+FFFE, and U+FFFF", character.inspect
    end
  end

  # Fledge fills its marks anywhere in project.yml, and the kit fills its own
  # in README.txt.
  def test_a_display_name_that_reads_as_a_mark_stays_as_it_is
    name = "@@NAME@@ @APP_NAME@ @NO_SUCH_MARK@"

    layout(display_name: name, app_name: "Pong")
    ENV.update("KIT_XCODE" => "Xcode 99")
    capture_io { KitPrepare.finish(@project) }

    written = project(".lota-ios/host/project.yml")
    assert_equal 1, written.scan(/@@[A-Z_]+@@/).size
    assert_equal name, YAML.safe_load(written.sub("@@NAME@@", "App")).dig("targets", "App", "settings", "base", "APP_DISPLAY_NAME")
    assert_includes project("README.txt"), "# #{name} for iPhone and iPad"
  end

  def test_an_app_name_that_no_target_takes_stops_the_kit
    ["1Pong", "Sample Game", "a_b"].each do |name|
      assert_includes refusal(app_name: name), "app_name #{name.inspect}", name
    end
  end

  def test_an_identifier_that_is_not_reverse_dns_stops_the_kit
    ["pong", "com..pong", "com.example.po_ng"].each do |identifier|
      assert_includes refusal(identifier:), "identifier #{identifier.inspect}", identifier
    end
  end

  def test_the_app_turns_as_the_developer_says_on_each_device
    settings = layout(orientations: "iPhone: portrait; ipad: landscape-left, upside-down landscape-left")

    assert_equal %w[UIInterfaceOrientationPortrait], settings.fetch("orientations").fetch("iphone")
    assert_equal %w[UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationPortraitUpsideDown],
      settings.fetch("orientations").fetch("ipad")
    assert_match %r{<key>UISupportedInterfaceOrientations</key>\s*<array>\s*<string>UIInterfaceOrientationPortrait</string>\s*</array>}, plist
  end

  def test_orientations_without_a_device_set_both
    chosen = KitPrepare.orientations("landscape")

    assert_equal %w[UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight], chosen.fetch("iphone")
    assert_equal chosen.fetch("iphone"), chosen.fetch("ipad")
  end

  def test_by_default_an_iphone_stays_upright_side_up_and_an_ipad_turns_every_way
    chosen = KitPrepare.orientations("")

    assert_equal KitPrepare::ORIENTATIONS.values_at("portrait", "landscape").flatten, chosen.fetch("iphone")
    assert_equal KitPrepare::ORIENTATIONS.fetch("all"), chosen.fetch("ipad")
  end

  def test_orientations_the_kit_does_not_know_stop_it
    { "watch: all" => %(unknown device "watch"), "iphone: ," => %(none given in ","), "sideways" => %(unknown "sideways") }.each do |text, why|
      assert_includes refusal(orientations: text), "orientations: #{why}", text
    end
  end

  def test_the_app_has_the_audio_category_and_status_bar_asked_for
    settings = layout(audio_category: "solo-ambient", hide_status_bar: "true")

    assert_match %r{<key>LotaAudioSessionCategory</key>\s*<string>soloAmbient</string>}, plist
    assert_includes plist, "UIStatusBarHidden"
    assert_equal ["solo-ambient", true], settings.values_at("audio_category", "hide_status_bar")
  end

  def test_an_audio_category_the_kit_does_not_know_stops_it
    assert_includes refusal(audio_category: "loud"), %(audio_category "loud")
  end

  # A host that changed in a way the kit doesn't know of would otherwise
  # ship without the setting.
  def test_a_host_the_kit_cannot_set_stops_it
    _, errors = capture_io do
      assert_raises(SystemExit) do
        KitPrepare.kit_plist("<plist/>", "Info.plist", hide_status_bar: false, audio: "", iphone: [], ipad: [])
      end
    end

    assert_includes errors, "Info.plist has 0 matches"
  end

  def test_a_game_path_that_leaves_the_repository_stops_the_kit
    ["..", "a/../..", "/etc"].each do |path|
      assert_includes refusal(game_path: path), "leads out of the repository", path
    end
  end

  def test_a_game_path_that_is_no_folder_of_the_repository_stops_the_kit
    write(@root, "outside/main.rb")
    File.symlink(File.join(@root, "outside"), File.join(@repository, "link"))

    ["main.rb", "nowhere", "link"].each do |path|
      assert_includes refusal(game_path: path, game_repository: "someone/pong"), "game_path #{path} is not a folder in someone/pong", path
    end
  end

  def test_a_folder_with_no_main_rb_stops_the_kit
    File.delete(File.join(@repository, "main.rb"))

    assert_includes refusal, ". has no main.rb"
  end

  def test_a_named_program_runs_from_the_games_folder_as_the_project
    write(@repository, "bin/play.rb")
    write(@repository, "notes.txt")
    %w[Gemfile Gemfile.lock gems.rb gems.locked fledge.kdl .ruby-version mise.toml .tool-versions].each do |name|
      write(@repository, name, "the game's\n")
    end
    write(@repository, ".git/x")

    settings = layout(program: "bin/play.rb")

    assert_path_exists File.join(@project, "notes.txt")
    assert_includes project("fledge.kdl"), %(program "bin/play.rb")
    %w[Gemfile fledge.kdl].each { |name| refute_includes project(name), "the game's" }
    %w[Gemfile.lock gems.rb gems.locked .ruby-version mise.toml .tool-versions .git].each do |name|
      refute_path_exists File.join(@project, name)
    end
    assert_includes @output, "::notice::the game's own ./Gemfile gives way"
    assert_equal "bin/play.rb, the game's own program", settings.fetch("program")
  end

  def test_a_game_with_no_gemfile_gets_no_notice_of_one
    layout(program: "main.rb")

    refute_includes @output, "::notice::"
  end

  def test_a_program_outside_the_games_folder_or_missing_stops_the_kit
    ["../main.rb", "/main.rb"].each do |program|
      assert_includes refusal(program:), "leads out of the game folder", program
    end
    assert_includes refusal(program: "play.rb"), "program play.rb is not a file in ."
  end

  def test_the_icon_is_the_1024_pixel_png_that_a_folder_or_a_pattern_names
    KitIcon.write(File.join(@repository, "small.png"), 512, 512, "")
    FileUtils.mkdir_p(File.join(@repository, "art"))
    KitIcon.write(File.join(@repository, "art/a-small.png"), 512, 512, "")
    KitIcon.write(File.join(@repository, "art/big.png"), 1024, 1024, "")

    ["art", "art/*.png", "art/big.png"].each do |icon|
      settings = layout(icon:)

      assert_equal "art/big.png from the game repository", settings.fetch("icon"), icon
      assert_equal false, settings.fetch("icon_generated"), icon
      assert_equal File.binread(File.join(@repository, "art/big.png")), File.binread(File.join(@project, ".lota-ios/icon-1024.png")), icon
      refute_includes @output, "::warning::", icon
    end
  end

  def test_an_icon_with_an_alpha_channel_is_warned_of
    file = File.join(@repository, "clear.png")
    KitIcon.write(file, 1024, 1024, "")
    bytes = File.binread(file)
    bytes.setbyte(25, 6)
    File.binwrite(file, bytes)

    layout(icon: "clear.png")

    assert_includes @output, "::warning::clear.png has an alpha channel"
  end

  # The workflow takes a plain icon and says why, rather than stop.
  def test_without_a_usable_icon_the_app_gets_a_plain_one_and_the_run_says_why
    write(@repository, "text.png", "not a picture")
    KitIcon.write(File.join(@repository, "small.png"), 512, 256, "")
    plain = -> (path) { File.binwrite(path, "plain") }

    replacing(KitIcon, :plain, plain) do
      {
        "" => "no icon was named",
        "nowhere.png" => "nowhere.png names no PNG file in the game repository",
        "../outside.png" => "../outside.png names no PNG file in the game repository",
        "*t.png" => "*t.png has no PNG of 1024 by 1024 pixels (found text.png not a PNG)",
        "small.png" => "small.png has no PNG of 1024 by 1024 pixels (found small.png 512x256)",
      }.each do |icon, why|
        settings = layout(icon:)

        assert_equal true, settings.fetch("icon_generated"), icon
        assert_includes @output, "::warning::#{why}, so the app's icon is a plain generated one", icon
        assert_equal "plain", project(".lota-ios/icon-1024.png"), icon
      end
    end
  end

  # An icon outside the game's folder, which the copy of the game never
  # meets.
  def test_an_icon_that_a_link_takes_out_of_the_repository_stays_out_and_the_run_says_why
    write(@repository, "games/pong/main.rb")
    KitIcon.write(File.join(@root, "outside.png"), 1024, 1024, "")
    File.symlink("../outside.png", File.join(@repository, "link.png"))

    replacing(KitIcon, :plain, -> (path) { File.binwrite(path, "plain") }) { layout(icon: "link.png", game_path: "games/pong") }

    assert_includes @output, "::warning::link.png is a link that leads out of the game's repository " \
      "(put the PNG itself in its place), so the app's icon is a plain generated one"
    assert_equal "plain", project(".lota-ios/icon-1024.png")
  end

  def test_a_plain_icon_is_a_disc_on_one_color
    path = File.join(@root, "plain.png")

    KitIcon.plain(path, side: 8, background: [1, 2, 3], disc: [4, 5, 6])

    assert_equal [8, 8, false], KitIcon.size(path)
    data = File.binread(path)
    rows = Zlib::Inflate.inflate(data[41, data[33, 4].unpack1("N")]).bytes.each_slice(25).map { |row| row.drop(1).each_slice(3).to_a }
    assert_equal [1, 2, 3], rows[0][0]
    assert_equal [4, 5, 6], rows[4][4]
  end

  def test_a_file_too_short_or_of_another_kind_is_no_png
    write(@root, "short", "\x89PNG")
    write(@root, "empty")
    write(@root, "other", "x" * 40)

    %w[short empty other].each { |name| assert_nil KitIcon.size(File.join(@root, name)), name }
  end

  def test_questions_that_name_an_answer_type_are_numbered_with_blanks
    text = <<~TEXT
      # The playtest

      Does it move? | y/n
      Is it loud? | yes/no + text
      How was it? | rating
      Which ship? | choice: red/ blue
      What broke? | text
    TEXT

    body, types = nil
    out, = capture_io { body, types = KitPrepare.questionnaire(text) }

    assert_equal <<~TEXT, body
      1. Does it move? (y/n)
         Answer:
         Note:

      2. Is it loud? (y/n)
         Answer:
         Note:

      3. How was it? (1 to 5)
         Answer:
         Note:

      4. Which ship? (red / blue)
         Answer:
         Note:

      5. What broke?
         Answer:
         Note:
    TEXT
    assert_equal ["y/n", "yes/no + text", "rating", "choice: red/ blue", "text"], types
    assert_includes out, "kit_questions: 5 questions"
  end

  def test_questions_written_any_other_way_are_copied_as_they_are
    ["How was it?\nAnd the sound? | y/n\n", "# nothing yet\n"].each do |text|
      assert_equal [text, []], KitPrepare.questionnaire(text)
    end
  end

  def test_the_developers_questions_come_from_their_repository
    write(@repository, "questions.txt", "Does it move? | y/n\n")

    settings = layout(questions: "questions.txt")

    assert_includes settings.fetch("questions_text"), "1. Does it move? (y/n)"
    assert_equal ["y/n"], settings.fetch("question_types")
  end

  def test_questions_that_are_no_file_of_the_repository_stop_the_kit
    write(@root, "outside.txt")

    ["nowhere.txt", "../outside.txt"].each do |questions|
      assert_includes refusal(questions:), "kit_questions #{questions} is not a file", questions
    end
  end

  def test_questions_that_a_link_takes_out_of_the_repository_stop_the_kit
    write(@root, "outside.txt")
    File.symlink("../outside.txt", File.join(@repository, "questions.txt"))

    # A named program, since the game's own copy refuses the link first.
    write(@repository, "games/pong/main.rb")

    assert_includes refusal(questions: "questions.txt", game_path: "games/pong"), "questions.txt is a link that leads out"
  end

  # What the kit's reader opens first.
  def test_finishing_the_project_writes_what_the_kit_was_made_of
    layout(display_name: "Sample Game", game_repository: "someone/pong", game_ref: "v1", game_sha: "abc123",
      lota_repository: "setdef/Lota", lota_ref: "v0.9.1", lota_sha: "def456", run_id: "42",
      run_url: "https://example.com/runs/42", orientations: "iphone: portrait upside-down; ipad: landscape",
      audio_category: "ambient", hide_status_bar: "true")
    ENV.update("KIT_XCODE" => "Xcode 99", "KIT_BUILT_WITH" => "Built on a Mac")

    capture_io { KitPrepare.finish(@project) }

    readme = project("README.txt")
    assert_includes readme, "# Sample Game for iPhone and iPad"
    assert_includes readme, "**Xcode 99 or newer.**"
    assert_includes readme, "On an iPhone it turns to portrait, portrait upside down; on an iPad to landscape left, landscape right."
    assert_includes readme, "Its sound category is #{KitPrepare::AUDIO_PROSE.fetch('ambient')}."
    assert_includes readme, KitPrepare::STATUS_BAR_PROSE.fetch(true)
    assert_includes readme, "gh run download 42 -R setdef/Lota -n ios-kit"
    results = project("SampleGame-results.txt")
    assert_includes results, "Game someone/pong v1, commit abc123"
    assert_includes results, File.read(File.join(ROOT, "ipad/questions.txt"), encoding: "UTF-8").chomp
    info = project("BUILD-INFO.txt")
    assert_includes info, "Sample Game (SampleGame, com.example.SampleGame), version 1.0.0\n"
    assert_includes info, "Lota setdef/Lota v0.9.1, commit def456\n"
    assert_includes info, "Built on a Mac\n"
  end

  def test_the_results_file_asks_the_developers_own_questions
    write(@repository, "questions.txt", "Does it move? | y/n\n")
    layout(questions: "questions.txt", run_repository: "someone/pong")

    capture_io { KitPrepare.finish(@project) }

    assert_includes project("SampleGame-results.txt"), "1. Does it move? (y/n)"
    assert_includes project("README.txt"), "-R someone/pong"
  end

  # A mark left in the text would reach the person who opens the kit.
  def test_a_mark_that_nothing_fills_stops_the_kit
    _, errors = capture_io do
      assert_raises(SystemExit) { KitPrepare.fill("@APP_NAME@ @NEW_MARK@ @@NAME@@", { "APP_NAME" => "A" }, "README.txt") }
    end

    assert_includes errors, "README.txt has marks no one filled: @NEW_MARK@"
  end
end
