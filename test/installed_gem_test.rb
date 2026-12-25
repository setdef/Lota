# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "open3"
require "rbconfig"

# A checkout's lib can run with its compiled files in an installed gem that
# nothing has activated, as ruby -I lib exe/lota does in CI's Fuse jobs.
# RubyGems' require activates the gem and finds them.
class InstalledGemTest < Minitest::Test
  def test_lota_finds_its_extension_and_preloader_in_a_gem_nothing_has_activated
    Dir.mktmpdir("lota-installed-gem-") do |folder|
      sources = copy_sources(File.join(folder, "lib"))
      gems = install_stand_ins(File.join(folder, "gems"))
      program = 'require "lota"; Lota.__send__(:preload, "x64-mingw-ucrt"); ' \
        'puts $LOADED_FEATURES.grep(%r{/lota/(native|preload)\.rb\z})'

      output, status = Open3.capture2e(environment(gems), RbConfig.ruby, "-I", sources, "-e", program)

      assert status.success?, output
      %w[native preload].each do |name|
        assert_match(%r{/gems/lota-999/lib/lota/#{name}\.rb$}, output)
      end
    end
  end

  # Lota's Ruby alone, copied from the checkout to +folder+.
  private def copy_sources(folder)
    lib = File.expand_path("../lib", __dir__)
    Dir.glob("**/*.rb", base: lib).each do |file|
      FileUtils.mkdir_p(File.dirname(File.join(folder, file)))
      FileUtils.cp(File.join(lib, file), File.join(folder, file))
    end
    folder
  end

  # Installs into +home+ a gem whose lota/native and lota/preload each load
  # the compiled file this process loads by that name, where the build left
  # it, since it finds its libraries from there. Only Windows builds a
  # preloader, so elsewhere lota/preload loads nothing, and every system
  # asks the gem for both.
  private def install_stand_ins(home)
    installed = File.join(home, "gems", "lota-999", "lib", "lota")
    FileUtils.mkdir_p(installed)
    built = $LOADED_FEATURES.grep(%r{/lota/(native|preload)\.(so|bundle)\z})
    %w[native preload].each do |name|
      compiled = built.find { |feature| File.basename(feature, ".*") == name }
      File.write(File.join(installed, "#{name}.rb"), compiled ? "require #{compiled.dump}\n" : "")
    end
    specify(home)
    home
  end

  private def specify(home)
    specification = Gem::Specification.new do |gem|
      gem.name = "lota"
      gem.version = "999"
      gem.summary = "Stand-ins for Lota's compiled files"
      gem.authors = ["setdef"]
    end
    FileUtils.mkdir_p(File.join(home, "specifications"))
    File.write(File.join(home, "specifications", "lota-999.gemspec"), specification.to_ruby)
  end

  # RubyGems looks in +home+ ahead of the gem folders this process has, and
  # neither Bundler nor the checkout's lib reaches the program.
  private def environment(home)
    {
      "GEM_HOME" => home,
      "GEM_PATH" => [home, *Gem.path].join(File::PATH_SEPARATOR),
      "RUBYLIB" => nil,
      "RUBYOPT" => CoverageRecorder.rubyopt(nil),
      "BUNDLE_GEMFILE" => nil,
      "BUNDLER_SETUP" => nil,
    }
  end
end
