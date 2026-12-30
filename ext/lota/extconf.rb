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
require_relative "no_build"
require_relative "phone/target"

# The phone fledge ios project or fledge android project runs this for, or
# nil on a desktop. phone/ios.rb or phone/android.rb builds the extension
# for one.
PHONE_TARGET = Lota::PhoneTarget.of(RbConfig::CONFIG.fetch("arch")) do |macro|
  require "mkmf"
  Lota::PhoneTarget.apple?(macro) { |source| egrep_cpp(/^yes$/, source) }
end

# The repository, or the installed gem: the directory that holds ext/.
#
# Only a clone can build for a desktop: the build needs LÖVE's sources from
# vendor/, and its dependencies, love-apple-dependencies' frameworks from
# vendor/ or on Linux the libraries `rake dependencies` builds, and the
# source gem ships none of them. So it stops here, before mkmf, which some
# Linux distributions package apart from Ruby, and before CMake and Rice.
ROOT = File.expand_path("../..", __dir__)
Lota::NoBuild.stop(ROOT) unless PHONE_TARGET || File.exist?(File.join(ROOT, "vendor/love/src/common/Object.h"))

require "mkmf"

if PHONE_TARGET
  require_relative "phone/#{PHONE_TARGET[/\A[a-z]+/]}"
  return
end

# The Rice lota.gemspec pins. Its headers are what the extension compiles
# against, so the version must match what binding.hpp specializes.
RICE_VERSION = "4.12.0"

cmake = find_executable("cmake") or abort "Lota's extension builds with CMake, which is not on PATH."
build = File.expand_path(with_config("cmake-build-dir", "build"))

gem "rice", RICE_VERSION
rice = Gem.loaded_specs.fetch("rice").full_gem_path

require_relative "cmake_command"
cache = File.join(build, "CMakeCache.txt")
command = Lota::CMakeCommand.new(cmake:, source: __dir__, build:, ninja: find_executable("ninja"),
  cache: File.exist?(cache) ? File.read(cache) : "", env: ENV)
configure = command.to_a(
  "Ruby_EXECUTABLE:FILEPATH" => RbConfig.ruby,
  "RICE_DIR:PATH" => rice,
  "LOTA_NATIVE_TEST:BOOL" => enable_config("native-test", false) ? "ON" : "OFF",
  "LOTA_SANITIZE:BOOL" => enable_config("sanitizers", false) ? "ON" : "OFF"
)
# From this directory, so a version manager's shim (mise.toml) resolves
# cmake as it does in the repository, whatever directory runs this script.
system(*configure, chdir: __dir__) or abort "CMake could not configure #{__dir__} into #{build} (its output is above)."

# rake-compiler and RubyGems run make install with sitearchdir set to where
# the bundle belongs, and target_prefix to its directory under it.
require_relative "cmake_makefile"
File.write("Makefile", Lota::CMakeMakefile.new(cmake: File.read(cache)[/^CMAKE_COMMAND:INTERNAL=(.+)$/, 1], build:,
  sitearchdir: RbConfig::CONFIG["sitearchdir"], dlext: RbConfig::CONFIG["DLEXT"],
  windows: RbConfig::CONFIG["host_os"].include?("mingw")))
