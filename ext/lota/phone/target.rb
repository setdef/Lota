# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  # The phone an extconf.rb compiles for, when Fledge runs it under a phone
  # Ruby's rbconfig.rb, once for each Android ABI and iOS slice.
  module PhoneTarget
    # The target for each arch that an Android Ruby's rbconfig.rb gives.
    ANDROID = {
      "aarch64-linux-android" => "android-arm64-v8a",
      "x86_64-linux-android" => "android-x86_64",
    }.freeze

    # The one of PhoneEngine::TARGETS that the Ruby whose arch is +arch+ is
    # for, or +nil+ for a desktop's. An iOS Ruby's arch is a Mac's, and only
    # the compiler tells the two apart, so the block is given a macro of
    # Apple's <TargetConditionals.h> and returns whether it is set.
    #
    # === Example
    #
    #   Lota::PhoneTarget.of("x86_64-linux-android") # => "android-x86_64"
    def self.of(arch)
      return ANDROID[arch] unless arch.include?("darwin")
      return unless yield("TARGET_OS_IOS")

      yield("TARGET_OS_SIMULATOR") ? "ios-arm64-simulator" : "ios-arm64"
    end

    # Whether Apple's macro +macro+ is set, as the compiler has it. The block
    # is given C that comes out of the preprocessor with a line +yes+ when it
    # is, and returns whether it does. A Mac with no compiler builds for no
    # phone, and mkmf raises there.
    def self.apple?(macro)
      yield "#include <TargetConditionals.h>\n#if #{macro}\nyes\n#endif\n"
    rescue RuntimeError
      false
    end
  end
end
