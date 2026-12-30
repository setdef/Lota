# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "shellwords"

module Lota
  # The Makefile extconf.rb writes. make builds the engine and the extension
  # with CMake, and make install copies them to where RubyGems and
  # rake-compiler say.
  #
  # make runs in other directories, so +cmake+ is the binary CMake records,
  # by its path, rather than whatever is first on PATH. +build+ is the CMake
  # build tree, and +dlext+ the extension that Ruby gives a bundle.
  #
  # On +windows+ the preloader goes beside the bundle, and the DLLs it loads
  # in libraries/ beside them (ext/lota/preload).
  class CMakeMakefile < ::Data.define(:cmake, :build, :sitearchdir, :dlext, :windows)
    # The Makefile's text. The bundle replaces the one there, rather than
    # being written over it, since a process may have the old one loaded, as
    # rake test's has when it builds the sanitized tree: Linux maps a library
    # from its file, and a process that reads a page of one written over
    # while it runs dies with SIGBUS.
    def to_s
      <<~MAKEFILE
        # Written by ext/lota/extconf.rb. Do not edit.
        CMAKE = #{cmake.shellescape}
        BUILD = #{build.shellescape}
        BUNDLE = native.#{dlext}
        sitearchdir = #{sitearchdir.shellescape}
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
    end

    private def preload
      "preload.#{dlext}"
    end

    # The lines of make all for the preloader, on Windows alone.
    private def build_preload
      return "" unless windows

      <<~MAKE
        \tcp $(BUILD)/lib/lota/#{preload} #{preload}
        \trm -rf libraries
        \tcp -R $(BUILD)/lib/lota/libraries libraries
      MAKE
    end

    # The lines of make install for the preloader, on Windows alone.
    private def install_preload
      return "" unless windows

      <<~MAKE
        \tcp #{preload} $(DESTDIR)$(sitearchdir)$(target_prefix)/#{preload}
        \tcp -R libraries $(DESTDIR)$(sitearchdir)$(target_prefix)/
      MAKE
    end
  end
end
