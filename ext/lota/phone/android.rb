# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Lota's extension for an Android app, which ext/lota/extconf.rb loads
# when Fledge's `fledge android project` runs it for one of the app's ABIs:
# under the phone Ruby's rbconfig.rb, and CMAKE_TOOLCHAIN_FILE in the
# environment naming the NDK's toolchain for the ABI. mkmf makes the
# shared object a desktop's does, linked with the archives and libraries
# it names against the phone's libruby.so, which Fledge puts in the
# app as libfledgeext.lota.native.so for the ABI, and Ruby loads it at
# require "lota/native", on the thread that requires it (Fledge's
# doc/contributors/design/phone-projects.md, "Linking extensions on
# Android").
#
# LÖVE's engine, with the libraries it links, comes prebuilt for the ABI
# from Lota's release (phone/engine.rb), checked against the SHA-256 this
# gem pins; or, given a clone of Lota, CMake builds it from LÖVE's sources
# as a static archive, as phone/ios.rb does. Lota::Native comes prebuilt
# as well, from the same release, when the gem pins it for the ABI and the
# phone's Ruby is the one it was built against (phone/extension.rb), and
# then neither CMake nor Rice is needed. Otherwise CMake builds
# Lota::Native (CMakeLists.txt beside extconf.rb) over the engine. Either
# way mkmf compiles
# phone/native_android.c, whose Init_native calls the extension's, and
# names the archives, the shared libraries, and the system's libraries it
# links (phone_link.txt, which engine/dependencies_android.cmake or the
# prebuilt engine's engine.cmake writes). Fledge copies the shared
# libraries, libSDL3.so and libopenal.so, into the app beside it.
#
# Options, which Bundler passes from `bundle config build.lota`:
#
# [--with-lota-source=DIR] Build the engine from source, from a clone of
#                          Lota's repository with its submodules: the gem
#                          does not carry LÖVE's sources (vendor/love).
# [--with-lota-android-deps=DIR] With --with-lota-source, LÖVE's
#                                dependencies, SDL3 among them, built for
#                                each ABI, in DIR/arm64-v8a and
#                                DIR/x86_64 (`rake android:deps` in that
#                                clone).
# [--with-lota-sdl3=DIR] With --with-lota-source, another SDL3 built
#                        shared for each ABI, in the same layout; by
#                        default the one in --with-lota-android-deps.
# [--with-lota-engine-url=URL] Where to fetch the prebuilt engine from, a
#                              mirror of the release's assets; by default
#                              the release of this version of Lota.
# [--with-lota-engine-cache=DIR] Where fetched engines are kept; by
#                                default lota/phone-engine in
#                                XDG_CACHE_HOME or ~/.cache.
# [--with-rice-dir=DIR] The rice gem's directory, since Fledge runs this
#                       with --disable-gems; needed only to compile the
#                       extension, which it then does in place of one
#                       the gem pins for another Ruby.
# [--with-lota-extension-out=DIR] Compile the extension against the
#                                 prebuilt engine even if the gem pins a
#                                 prebuilt one, and pack it into DIR as
#                                 the bundle a release publishes, as
#                                 Lota's CI builds it.
# [--with-lota-extension-fledge=TAG] With --with-lota-extension-out, the
#                                    tag of the Fledge running the
#                                    build, which the bundle records.

require "mkmf"
require "shellwords"
require_relative "build"

begin
  link = Lota::PhoneBuild::Android.new(PHONE_TARGET, ext: File.expand_path("..", __dir__), config: method(:with_config),
    find: method(:find_executable)).link
rescue Lota::PhoneBuild::Failure, Lota::PhoneEngine::Failure => e
  abort e.message
end
$LOCAL_LIBS << " #{link.archives.shelljoin}"
$libs << " #{link.flags.shelljoin}"
$srcs = [link.source]
create_makefile("lota/native", __dir__)
