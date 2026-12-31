# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Lays out the project that fledge ios project turns into the iOS kit, and
# finishes the Xcode project it writes, for any Lota game in a public
# repository (.github/workflows/ios-kit.yml).
#
# A game repository holds a game folder, and Fledge builds a project: a
# Gemfile, a fledge.kdl, and a program. With no program named, the kit's
# project is laid out as the fuser's is (lib/lota/fuser.rb): the game folder
# copied into game/NAME and an entry script, main.rb, that boots it
# fused. With a program named, the project is the game folder itself and
# Fledge runs that program, which boots the game as it likes. Either way
# the kit adds Lota (KIT_LOTA_GEM, a path gem) and the Fledge that Lota's
# tools build with (Lota::Fuse::FLEDGE_REF) to a Gemfile of its own, and, in
# .lota-ios/, the iOS host Lota's gem carries (ext/lota/phone/host/ios),
# with the kit's settings in it, and the app's icon.
#
#   ruby prepare.rb layout          # settings from the KIT_ variables below
#   ruby prepare.rb finish PROJECT  # README.txt, the results file, BUILD-INFO.txt
#
# layout writes KIT_JSON, what it resolved, which finish reads.
require "fileutils"
require "json"
require "yaml"
require_relative "icon"
require_relative "repository"
require_relative "../lib/lota/fuse"

module Lota
  module ::KitPrepare
    HERE = __dir__
    # The iOS host in Lota's gem, which a game's own phone project copies
    # (doc/guide/phones.md).
    HOST = File.expand_path("../ext/lota/phone/host/ios", __dir__)
    # A named program's project is the game folder, so the files that pin a
    # desktop's Ruby and gems give way to the kit's.
    REPLACED = %w[Gemfile Gemfile.lock gems.rb gems.locked fledge.kdl .ruby-version mise.toml .tool-versions].freeze
    KIT_FOLDER = ".lota-ios"
    # Info.plist's keys for an app that hides the status bar: at launch, and
    # then whatever SDL asks of the window's view controller.
    STATUS_BAR_HIDDEN = "\t<key>UIStatusBarHidden</key>\n\t<true/>\n\t<key>UIViewControllerBasedStatusBarAppearance</key>\n\t<false/>\n"
    ORIENTATIONS = {
      "portrait" => %w[UIInterfaceOrientationPortrait],
      "upside-down" => %w[UIInterfaceOrientationPortraitUpsideDown],
      "landscape-left" => %w[UIInterfaceOrientationLandscapeLeft],
      "landscape-right" => %w[UIInterfaceOrientationLandscapeRight],
      "landscape" => %w[UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight],
      "all" => %w[
        UIInterfaceOrientationPortrait
        UIInterfaceOrientationPortraitUpsideDown
        UIInterfaceOrientationLandscapeLeft
        UIInterfaceOrientationLandscapeRight
  ],
    }.freeze
    # What the name under the icon can't hold: control characters and line
    # breaks, and two code points that YAML can't hold.
    NOT_IN_A_NAME = /[\p{Cc}\u2028\u2029\uFFFE\uFFFF]/
    DEFAULT_ORIENTATIONS = { "iphone" => "portrait landscape", "ipad" => "all" }.freeze
    # What README.txt says of the status bar, by hide_status_bar.
    STATUS_BAR_PROSE = {
      true => "The app hides the status bar, though a game whose window is not fullscreen (`t.window.fullscreen`) may still show it.",
      false => "The status bar is hidden while the game's window is fullscreen (`t.window.fullscreen`) or borderless.",
    }.freeze
    # The host's LotaAudioSessionCategory for each audio_category: none,
    # which leaves the category to the game as in LÖVE, when the input is
    # empty, and iOS's default category by name.
    AUDIO = { "" => "", "ambient" => "ambient", "solo-ambient" => "soloAmbient", "playback" => "playback", "default" => "soloAmbient" }.freeze
    AUDIO_PROSE = {
      "" => "left to the game, as in LÖVE: playback, which the silent switch does not mute, mixing with other apps' audio unless t.audio.mixwithsystem is false",
      "ambient" => "ambient: it mixes with other apps' audio, and the silent switch mutes it",
      "solo-ambient" => "solo ambient: it stops other apps' audio, and the silent switch mutes it",
      "playback" => "playback: it stops other apps' audio and plays through the silent switch",
      "default" => "the system's default (solo ambient): it stops other apps' audio, and the silent switch mutes it",
    }.freeze

    module_function def env(name, default = "")
      value = ENV.fetch(name, "").strip
      value.empty? ? default : value
    end

    module_function def fail!(message)
      warn "::error::#{message}"
      exit 1
    end

    module_function def notice(message)
      puts "::notice::#{message}"
    end

    # An identifier-safe target name from a display name: its ASCII letters
    # and digits, each word capitalized, as "Sample Game" becomes
    # "SampleGame".
    module_function def app_name_for(display)
      ascii = display.unicode_normalize(:nfkd).encode("US-ASCII", undef: :replace, invalid: :replace, replace: "")
      name = ascii.split(/[^A-Za-z0-9]+/).reject(&:empty?).map { |word| word[0].upcase + word[1..] }.join.sub(/\A\d+/, "")
      name.empty? ? "LotaGame" : name
    end

    module_function def orientations(text)
      chosen = DEFAULT_ORIENTATIONS.dup
      text.split(";").map(&:strip).reject(&:empty?).each do |part|
        device, list = part.include?(":") ? part.split(":", 2).map(&:strip) : [nil, part]
        devices = device ? [device.downcase] : %w[iphone ipad]
        fail!("orientations: unknown device #{device.inspect}; use iphone: or ipad:") unless (devices - %w[iphone ipad]).empty?
        devices.each { |each| chosen[each] = list }
      end
      chosen.transform_values do |list|
        names = list.split(/[\s,]+/).reject(&:empty?)
        fail!("orientations: none given in #{list.inspect}") if names.empty?
        names.flat_map { |name| ORIENTATIONS.fetch(name.downcase) { fail!("orientations: unknown #{name.inspect}; use #{ORIENTATIONS.keys.join(', ')}") } }.uniq
      end
    end

    # The PNG of 1024 pixels a side that +icon+ names in +repository+ (a folder, a glob pattern, or a file), or nil, and why.
    module_function def find_icon(repository, icon)
      return [nil, "no icon was named"] if icon.empty?

      path = File.join(repository.root, icon)
      candidates = if File.directory?(path) then Dir.glob(File.join(path, "*.png"))
      elsif icon.match?(/[*?\[{]/) then Dir.glob(path)
      else [path]
      end
      candidates = candidates.select { |file| File.file?(file) }.sort
      out, candidates = candidates.partition { |file| !repository.holds?(file) }
      if candidates.empty?
        link = out.find { |file| repository.leads_out?(file) }
        return [nil, "#{repository.leading_out(link)} (put the PNG itself in its place)"] if link

        return [nil, "#{icon} names no PNG file in the game repository"]
      end

      sizes = candidates.to_h { |file| [file, KitIcon.size(file)] }
      found = sizes.find { |_, size| size && size[0] == 1024 && size[1] == 1024 }
      return [found[0], nil] if found

      [nil, "#{icon} has no PNG of 1024 by 1024 pixels (found #{sizes.map { |file, size| "#{File.basename(file)} #{size ? size.first(2).join('x') : 'not a PNG'}" }.join(', ')})"]
    end

    # Copies the game's folder +game+ to +to+, without the paths that
    # +skip+ names in it, and without what no app holds.
    module_function def copy_game(repository, game, to, skip = [])
      left_out = Fuse::LEFT_OUT.map { |path| File.join(game, path) }
      repository.copy(game, to, skip: left_out + skip.map { |path| File.join(game, path) },
        left_out: left_out + [File.join(repository.root, ".git")])
    rescue KitRepository::BadLink => e
      fail!(e.message)
    end

    module_function def entry_script(folder)
      <<~RUBY
        # frozen_string_literal: true

        # Written by the iOS kit's workflow. Starts the game in
        # game/#{folder} fused, as a shipped game starts.
        RubyVM::YJIT.enable if defined?(RubyVM::YJIT.enable)
        require "lota"
        exit Lota::Boot.new(File.join(__dir__, "game", #{folder.inspect}), ARGV, fused: true).call
      RUBY
    end

    # The name of the game's folder in the app, for one named +basename+ in
    # its repository, with what Windows, macOS, or Linux takes in no folder
    # name made an underscore.
    module_function def folder_name(basename)
      name = basename.gsub(Fuse::UNSAFE, "_").sub(/[. ]+\z/, "")
      name.empty? ? "lotagame" : name
    end

    module_function def plist_strings(names)
      names.map { |name| "\t\t<string>#{name}</string>\n" }.join
    end

    # Replaces the one match of +pattern+ in +text+ with +replacement+, and
    # fails, naming +file+, unless there is exactly one: the host is Lota's,
    # so a change to it that the kit does not know of stops the kit.
    module_function def replace_once(text, pattern, replacement, file)
      count = text.scan(pattern).size
      fail!("#{file} has #{count} matches of #{pattern.inspect}, not one") unless count == 1
      text.sub(pattern) { replacement.call(Regexp.last_match) }
    end

    # The gem's Info.plist with the kit's settings: the name under the icon
    # from the target's APP_DISPLAY_NAME, the status bar, the audio
    # session's category, and the orientations.
    module_function def kit_plist(text, file, hide_status_bar:, audio:, iphone:, ipad:)
      text = replace_once(text, %r{(<key>CFBundleDisplayName</key>\s*<string>)\$\(PRODUCT_NAME\)(</string>)},
        -> (m) { "#{m[1]}$(APP_DISPLAY_NAME)#{m[2]}" }, file)
      if hide_status_bar
        text = replace_once(text, %r{\t<key>UILaunchScreen</key>\n\t<dict/>\n}, -> (m) { "#{m[0]}#{STATUS_BAR_HIDDEN}" }, file)
      end
      text = replace_once(text, %r{(<key>LotaAudioSessionCategory</key>\s*<string>)(</string>)},
        -> (m) { "#{m[1]}#{audio}#{m[2]}" }, file)
      text = replace_once(text, %r{(<key>UISupportedInterfaceOrientations</key>\s*<array>\n).*?(\t</array>)}m,
        -> (m) { "#{m[1]}#{plist_strings(iphone)}#{m[2]}" }, file)
      replace_once(text, %r{(<key>UISupportedInterfaceOrientations~ipad</key>\s*<array>\n).*?(\t</array>)}m,
        -> (m) { "#{m[1]}#{plist_strings(ipad)}#{m[2]}" }, file)
    end

    # Fills each @MARK@ of +text+ from +values+, in one pass, so that a value
    # that reads as a mark stays as it is. A doubled mark is Fledge's.
    module_function def fill(text, values, file)
      left = []
      text = text.gsub(/@@[A-Z_]+@@|@([A-Z][A-Z_]+)@/) do |mark|
        name = Regexp.last_match(1)
        next mark unless name

        values.fetch(name) { left << mark }
      end
      fail!("#{file} has marks no one filled: #{left.uniq.join(', ')}") unless left.empty?
      text
    end

    # +text+ as a YAML string in which Fledge finds no mark, since it fills
    # its marks, such as @@NAME@@, anywhere in the file.
    module_function def yaml_string(text)
      JSON.generate(text).gsub("@", "\\u0040")
    end

    module_function def layout
      repository = KitRepository.new(File.realpath(env("KIT_GAME_CLONE")))
      clone = repository.root
      game_path = env("KIT_GAME_PATH", ".")
      fail!("game_path #{game_path.inspect} leads out of the repository") if game_path.split("/").include?("..") || game_path.start_with?("/")
      game = File.join(clone, game_path)
      folder_here = File.directory?(game) && repository.holds?(game)
      unless folder_here
        fail!("game_path #{game_path} is not a folder in #{env('KIT_GAME_REPOSITORY')}")
      end
      game = File.realpath(game)
      project = env("KIT_PROJECT")
      FileUtils.rm_rf(project)
      FileUtils.mkdir_p(project)

      display = env("KIT_DISPLAY_NAME", File.basename(env("KIT_GAME_REPOSITORY", File.basename(clone))))
      if display.match?(NOT_IN_A_NAME)
        fail!("display_name #{display.inspect} has a character that a name can't hold: " \
          "a name is any text but line breaks, control characters, U+FFFE, and U+FFFF")
      end
      app_name = env("KIT_APP_NAME", app_name_for(display))
      fail!("app_name #{app_name.inspect} is not a name Xcode's target takes: letters and digits, a letter first") unless app_name.match?(/\A[A-Za-z][A-Za-z0-9]*\z/)
      identifier = env("KIT_IDENTIFIER", "com.example.#{app_name}")
      fail!("identifier #{identifier.inspect} is not reverse-DNS: letters, digits, and hyphens, between dots") unless identifier.match?(/\A[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+\z/)
      chosen = orientations(env("KIT_ORIENTATIONS"))
      audio = env("KIT_AUDIO_CATEGORY")
      fail!("audio_category #{audio.inspect} is not empty or one of #{AUDIO.keys.reject(&:empty?).join(', ')}") unless AUDIO.key?(audio)
      hide_status_bar = env("KIT_HIDE_STATUS_BAR") == "true"
      program = env("KIT_PROGRAM")

      if program.empty?
        fail!("#{game_path} has no main.rb, so there is no game to boot") unless File.file?(File.join(game, "main.rb"))
        folder = folder_name(File.basename(game))
        copy_game(repository, game, File.join(project, "game", folder))
        File.write(File.join(project, "main.rb"), entry_script(folder))
        program_path = "main.rb"
        program_note = "main.rb, written by the kit, boots game/#{folder} fused"
      else
        fail!("program #{program.inspect} leads out of the game folder") if program.split("/").include?("..") || program.start_with?("/")
        fail!("program #{program} is not a file in #{game_path}") unless File.file?(File.join(game, program))
        copy_game(repository, game, project, REPLACED)
        notice("the game's own #{File.join(game_path, 'Gemfile')} gives way to the kit's, which asks for Lota and Fledge alone") if File.file?(File.join(game, "Gemfile"))
        program_path = program
        program_note = "#{program}, the game's own program"
      end

      version = "1.0.0"
      config = File.join(game, "fledge.kdl")
      fail!(repository.refusal_to_follow(config)) if repository.leads_out?(config)
      version = File.read(config, encoding: "UTF-8")[/^version[ \t]+"([^"]+)"/, 1] || version if File.file?(config)

      kit = File.join(project, KIT_FOLDER)
      host = File.join(kit, "host")
      FileUtils.mkdir_p(kit)
      FileUtils.cp_r(HOST, host)
      plist = File.join(host, "Host", "Info.plist")
      File.write(plist, kit_plist(File.read(plist), plist, hide_status_bar:, audio: AUDIO.fetch(audio),
        iphone: chosen.fetch("iphone"), ipad: chosen.fetch("ipad")))
      # XcodeGen merges this over Fledge's part of the project, and Fledge
      # fills its marks here too (Fledge's docs/reference/fledge-kdl.md, "ios").
      File.write(File.join(host, "project.yml"), <<~SPEC)
        include:
          - fledge-spec.yml
        targets:
          @@NAME@@:
            settings:
              base:
                APP_DISPLAY_NAME: #{yaml_string(display)}
      SPEC
      icon_input = env("KIT_ICON")
      icon, why = find_icon(repository, icon_input)
      icon_file = File.join(kit, "icon-1024.png")
      if icon
        FileUtils.cp(icon, icon_file)
        _, _, alpha = KitIcon.size(icon)
        puts "::warning::#{File.basename(icon)} has an alpha channel, which the App Store refuses in an app icon" if alpha
        icon_note = "#{icon.delete_prefix(File.join(clone, ''))} from the game repository"
      else
        KitIcon.plain(icon_file)
        puts "::warning::#{why}, so the app's icon is a plain generated one (an orange disc on blue)"
        icon_note = "a plain generated icon, an orange disc on blue, since #{why}"
      end

      lota_gem = env("KIT_LOTA_GEM")
      fledge_ref = Fuse::FLEDGE_REF
      File.write(File.join(project, "Gemfile"), <<~RUBY)
        # frozen_string_literal: true

        # Written by the iOS kit's workflow: Lota from the kit's checkout,
        # and Fledge, which builds the Xcode project.
        source "https://rubygems.org"

        gem "lota", path: #{lota_gem.inspect}
        gem "fledge", #{Fuse.fledge_version.inspect}, group: :development
      RUBY
      node = Fuse::Node
      program_node = { "kind" => "windowed", "identifier" => identifier, "icon" => "#{KIT_FOLDER}/icon" }
      # The app holds the game as the repository has it, and Fledge would
      # leave out a file the repository tracks that its .gitignore names,
      # since the copy here is in no repository.
      shipped = Dir.children(project).sort - [KIT_FOLDER]
      File.write(File.join(project, "fledge.kdl"), node.document("Written by the iOS kit's workflow for fledge ios project.", [
        node.build("name", app_name),
        node.build("version", version),
        node.build("program", program_path, properties: program_node),
        node.build("ship-ignored", *shipped),
        node.build("ios", children: [node.build("host", "#{KIT_FOLDER}/host")]),
      ]))

      settings = {
        "display_name" => display,
        "app_name" => app_name,
        "identifier" => identifier,
        "version" => version,
        "game_repository" => env("KIT_GAME_REPOSITORY"),
        "game_ref" => env("KIT_GAME_REF"),
        "game_sha" => env("KIT_GAME_SHA"),
        "game_path" => game_path,
        "program" => program_note,
        "icon" => icon_note,
        "icon_generated" => icon.nil?,
        "orientations" => chosen,
        "audio_category" => audio,
        "hide_status_bar" => hide_status_bar,
        "questions" => env("KIT_QUESTIONS"),
        "lota_repository" => env("KIT_LOTA_REPOSITORY"),
        "lota_sha" => env("KIT_LOTA_SHA"),
        "lota_ref" => env("KIT_LOTA_REF"),
        "fledge_ref" => fledge_ref,
        "run_id" => env("KIT_RUN_ID"),
        "run_url" => env("KIT_RUN_URL"),
        "run_repository" => env("KIT_RUN_REPOSITORY", env("KIT_LOTA_REPOSITORY")),
        "results_file" => "#{app_name}-results.txt",
      }
      if settings["questions"] != ""
        questions = File.join(clone, settings["questions"])
        fail!(repository.refusal_to_follow(questions)) if repository.leads_out?(questions)
        fail!("kit_questions #{settings['questions']} is not a file in the game repository") unless File.file?(questions) && repository.holds?(questions)
        settings["questions_text"], settings["question_types"] = questionnaire(File.read(questions, encoding: "UTF-8"))
      end
      File.write(env("KIT_JSON"), JSON.pretty_generate(settings))
      puts JSON.pretty_generate(settings.except("questions_text"))
    end

    # The questions of a kit_questions file as the results file asks them,
    # and the answer types it named. A file whose lines read
    # "question | answer type", with # comment lines, becomes numbered
    # questions, each with a blank for its answer and one for a note; any
    # other file is copied as it is. y/n, rating, and choice (as
    # "choice: a/b/c") say what to answer; text and any other type get a
    # plain blank.
    module_function def questionnaire(text)
      lines = text.lines.map(&:strip).reject { |line| line.empty? || line.start_with?("#") }
      return [text, []] unless !lines.empty? && lines.all? { |line| line.include?("|") }

      types = []
      body = lines.each_with_index.map do |line, index|
        question, type = line.split("|", 2).map(&:strip)
        types << type
        hint = case type.downcase
        when %r{\A(y/n|yes/no)(\s*\+\s*text)?\z} then " (y/n)"
        when "rating" then " (1 to 5)"
        when /\Achoice:\s*(.+)\z/ then " (#{Regexp.last_match(1).split('/').map(&:strip).join(' / ')})"
        else ""
        end
        "#{index + 1}. #{question}#{hint}\n   Answer:\n   Note:\n"
      end
      puts "kit_questions: #{lines.size} questions, answer types #{types.uniq.join(', ')}"
      [body.join("\n"), types.uniq]
    end

    module_function def orientation_prose(names)
      names.map { |name| name.delete_prefix("UIInterfaceOrientation").gsub(/(?<=[a-z])(?=[A-Z])/, " ").downcase }.join(", ")
    end

    module_function def finish(project)
      settings = JSON.parse(File.read(env("KIT_JSON")))
      questions = settings["questions_text"] || File.read(File.join(HERE, "questions.txt"), encoding: "UTF-8")
      values = {
        "DISPLAY_NAME" => settings["display_name"],
        "APP_NAME" => settings["app_name"],
        "IDENTIFIER" => settings["identifier"],
        "VERSION" => settings["version"],
        "RESULTS_FILE" => settings["results_file"],
        "GAME_REPOSITORY" => settings["game_repository"],
        "GAME_REF" => settings["game_ref"],
        "GAME_SHA" => settings["game_sha"],
        "GAME_PATH" => settings["game_path"],
        "PROGRAM" => settings["program"],
        "ICON" => settings["icon"],
        "LOTA_REPOSITORY" => settings["lota_repository"],
        "LOTA_SHA" => settings["lota_sha"],
        "LOTA_REF" => settings["lota_ref"],
        "FLEDGE_REF" => settings["fledge_ref"],
        "RUN_ID" => settings["run_id"],
        "RUN_REPOSITORY" => settings["run_repository"],
        "RUN_URL" => settings["run_url"],
        "XCODE" => env("KIT_XCODE", "the Xcode in BUILD-INFO.txt"),
        "IPHONE_ORIENTATIONS" => orientation_prose(settings["orientations"]["iphone"]),
        "IPAD_ORIENTATIONS" => orientation_prose(settings["orientations"]["ipad"]),
        "AUDIO" => AUDIO_PROSE.fetch(settings["audio_category"]),
        "STATUS_BAR" => STATUS_BAR_PROSE.fetch(settings["hide_status_bar"]),
        "QUESTIONS" => questions.chomp,
      }
      readme = File.join(HERE, "README.txt")
      File.write(File.join(project, "README.txt"), fill(File.read(readme, encoding: "UTF-8"), values, readme))
      results = File.join(HERE, "results.txt")
      File.write(File.join(project, settings["results_file"]), fill(File.read(results, encoding: "UTF-8"), values, results))
      File.write(File.join(project, "BUILD-INFO.txt"), <<~TEXT)
        #{settings['display_name']} (#{settings['app_name']}, #{settings['identifier']}), version #{settings['version']}
        Game #{settings['game_repository']} #{settings['game_ref']}, commit #{settings['game_sha']}, folder #{settings['game_path']}
        Program #{settings['program']}
        Icon #{settings['icon']}
        Lota #{settings['lota_repository']} #{settings['lota_ref']}, commit #{settings['lota_sha']}
        Fledge #{settings['fledge_ref']}
        #{env('KIT_BUILT_WITH')}
        Workflow run #{settings['run_id']}, #{settings['run_url']}
      TEXT
      puts File.read(File.join(project, "BUILD-INFO.txt"))
    end
  end

  if $PROGRAM_NAME == __FILE__
    case ARGV[0]
    when "layout" then KitPrepare.layout
    when "finish" then KitPrepare.finish(ARGV.fetch(1))
    else abort "usage: ruby prepare.rb layout | finish PROJECT"
    end
  end
end
