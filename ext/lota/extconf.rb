# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Configures Lota's CMake project (CMakeLists.txt beside this file) and
# writes a Makefile that builds it.
# RubyGems runs this at gem install, and rake-compiler at rake compile; both
# then run make and make install, which this Makefile turns into a CMake
# build and a copy of the bundle.
#
# Options, which rake passes through rake-compiler (tasks/native.rake):
#
# [--with-cmake-build-dir=DIR] The CMake build tree; default +build+ here.
# [--enable-native-test] Also build the test-only extension.
# [--enable-sanitizers] Build everything with ASan and UBSan.

require "rbconfig"
require_relative "phone/target"

# Whether the compiler is Apple's for a system whose macro +macro+ is set. A
# Mac with no compiler builds for no phone, and mkmf raises there.
def apple_target?(macro)
  require "mkmf"
  egrep_cpp(/^yes$/, "#include <TargetConditionals.h>\n#if #{macro}\nyes\n#endif\n")
rescue RuntimeError
  false
end

# The phone fledge ios project or fledge android project runs this for, or
# nil on a desktop. phone/ios.rb or phone/android.rb builds the extension
# for one.
PHONE_TARGET = Lota::PhoneTarget.of(RbConfig::CONFIG.fetch("arch")) { |macro| apple_target?(macro) }
if PHONE_TARGET
  require "mkmf"
  require_relative "phone/#{PHONE_TARGET[/\A[a-z]+/]}"
  return
end

# The Rice lota.gemspec pins. Its headers are what the extension compiles
# against, so the version must match what binding.hpp specializes.
RICE_VERSION = "4.12.0"

# The computers that Lota has a build for, by RubyGems' platform, and the
# oldest system each needs.
BUILDS = {
  "arm64-darwin" => "macOS 26 on Apple silicon",
  "x86_64-linux-gnu" => "Linux with glibc 2.35, such as Ubuntu 22.04 and Debian 12",
  "aarch64-linux-gnu" => "Linux with glibc 2.39, such as Ubuntu 24.04 and Debian 13",
  "x64-mingw-ucrt" => "Windows 11 on x64",
  "aarch64-mingw-ucrt" => "Windows 11 on ARM64",
}.freeze

# The repository, or the installed gem: the directory that holds ext/.
#
# Only a clone can build: the build needs LÖVE's sources from vendor/, and
# its dependencies, love-apple-dependencies' frameworks from vendor/ or on
# Linux the libraries `rake dependencies` builds, and the source gem ships
# none of them. RubyGems and Bundler take the source gem on a computer that
# Lota has no build for, and for a phone, so stopping here says which
# computers it has one for. This comes before mkmf, which some Linux
# distributions package apart from Ruby, and before CMake and Rice.
ROOT = File.expand_path("../..", __dir__)
unless File.exist?(File.join(ROOT, "vendor/love/src/common/Object.h"))
  abort "Lota builds LÖVE's engine from vendor/love. Run git submodule update --init in #{ROOT}." if File.exist?(File.join(ROOT, ".git"))

  require_relative "../../lib/lota/version"
  local = Gem::Platform.local
  platform = case local.os
  when "darwin" then "#{local.cpu}-darwin"
  when "linux" then local.version ? local.to_s : "#{local}-gnu"
  else local.to_s
  end
  abort <<~MESSAGE
    Lota #{Lota::VERSION} wasn't installed. This gem is for apps on phones, and for computers that Lota has no build for.

    This computer's platform is #{platform}. Lota has builds for these, on the system named or a later one:

    #{BUILDS.map { |name, system| "    #{name.ljust(20)}#{system}" }.join("\n")}

    If #{platform} is one of them, your project's Gemfile.lock lacks it. In the project, run:

        bundle lock --add-platform #{platform}
        bundle install
  MESSAGE
end

require "mkmf"
require "shellwords"

cmake = find_executable("cmake") or abort "Lota's extension builds with CMake, which is not on PATH."
build = File.expand_path(with_config("cmake-build-dir", "build"))

gem "rice", RICE_VERSION
rice = Gem.loaded_specs.fetch("rice").full_gem_path

configure = [cmake, "-S", __dir__, "-B", build]
# The ninja on PATH now, by its path. CMake keeps the generator's program
# in its cache, CMAKE_MAKE_PROGRAM, which find_program fills once and never
# searches for again while it is set (CMakeNinjaFindMake.cmake), so a tree
# configured before a version manager moved or upgraded ninja otherwise
# fails in project(), running a ninja that is gone. Naming it changes no
# compile command, so nothing is rebuilt for it.
ninja = find_executable("ninja")
configure += ["-G", "Ninja", "-DCMAKE_MAKE_PROGRAM:FILEPATH=#{ninja}"] if ninja
# The compiler launchers the environment names (ccache), for the same
# reason: CMake takes CMAKE_<language>_COMPILER_LAUNCHER from the
# environment only when it makes a tree, so a tree configured before a
# version manager moved ccache went on compiling through the one that is
# gone, every compile command failing with "not found". A language the
# environment names none for is cleared. Objective-C's are named only
# where the environment or the tree knows them, since a tree that never
# enabled those languages would warn of an unused variable.
cache = File.join(build, "CMakeCache.txt")
known = File.exist?(cache) ? File.read(cache) : ""
%w[C CXX OBJC OBJCXX].each do |language|
  variable = "CMAKE_#{language}_COMPILER_LAUNCHER"
  next unless %w[C CXX].include?(language) || ENV.key?(variable) || known.include?("#{variable}:")

  configure << "-D#{variable}:STRING=#{ENV.fetch(variable, '')}"
end
configure += [
  "-DRuby_EXECUTABLE:FILEPATH=#{RbConfig.ruby}",
  "-DRICE_DIR:PATH=#{rice}",
  "-DLOTA_NATIVE_TEST=#{enable_config('native-test', false) ? 'ON' : 'OFF'}",
  "-DLOTA_SANITIZE=#{enable_config('sanitizers', false) ? 'ON' : 'OFF'}",
]
# From this directory, so a version manager's shim (mise.toml) resolves
# cmake as it does in the repository, whatever directory runs this script.
system(*configure, chdir: __dir__) or abort "CMake could not configure #{__dir__} into #{build} (its output is above)."

# make runs in other directories, so the Makefile names the cmake binary
# itself, which CMake records, rather than whatever is first on PATH.
cmake = File.read(File.join(build, "CMakeCache.txt"))[/^CMAKE_COMMAND:INTERNAL=(.+)$/, 1]

# rake-compiler and RubyGems run make install with sitearchdir set to where
# the bundle belongs, and target_prefix to its directory under it. The
# bundle replaces the one there, rather than being written over it, since
# a process may have the old one loaded, as rake test's has when it builds
# the sanitized tree: Linux maps a library from its file, and a process
# that reads a page of one written over while it runs dies with SIGBUS.
bundle = "native.#{RbConfig::CONFIG['DLEXT']}"
# On Windows the preloader goes beside the bundle, and the DLLs it loads in
# libraries/ beside them (ext/lota/preload).
preload = "preload.#{RbConfig::CONFIG['DLEXT']}"
windows = RbConfig::CONFIG["host_os"].include?("mingw")
build_preload = windows ? <<~MAKE : ""
  \tcp $(BUILD)/lib/lota/#{preload} #{preload}
  \trm -rf libraries
  \tcp -R $(BUILD)/lib/lota/libraries libraries
MAKE
install_preload = windows ? <<~MAKE : ""
  \tcp #{preload} $(DESTDIR)$(sitearchdir)$(target_prefix)/#{preload}
  \tcp -R libraries $(DESTDIR)$(sitearchdir)$(target_prefix)/
MAKE
File.write("Makefile", <<~MAKEFILE)
  # Written by ext/lota/extconf.rb. Do not edit.
  CMAKE = #{cmake.shellescape}
  BUILD = #{build.shellescape}
  BUNDLE = #{bundle}
  sitearchdir = #{RbConfig::CONFIG['sitearchdir'].shellescape}
  target_prefix = /lota
  DESTDIR =

  all:
  \t$(CMAKE) --build $(BUILD)
  \tcp $(BUILD)/lib/lota/$(BUNDLE) $(BUNDLE)
  #{build_preload}
  install: all
  \tmkdir -p $(DESTDIR)$(sitearchdir)$(target_prefix)
  \tcp $(BUNDLE) $(DESTDIR)$(sitearchdir)$(target_prefix)/$(BUNDLE).new
  \tmv -f $(DESTDIR)$(sitearchdir)$(target_prefix)/$(BUNDLE).new $(DESTDIR)$(sitearchdir)$(target_prefix)/$(BUNDLE)
  #{install_preload}

  clean:
  \trm -f $(BUNDLE)

  .PHONY: all install clean
MAKEFILE
