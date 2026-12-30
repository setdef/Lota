# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  # The command extconf.rb configures the extension's CMake tree with, from
  # the folder +source+ into the folder +build+.
  #
  # A tree keeps in its cache what a first configure found, so each command
  # names again what may have moved since: the ninja on PATH now, +ninja+,
  # and the compiler launchers that +env+ names. +cache+ is the text of the
  # tree's CMakeCache.txt, empty for a new tree.
  class CMakeCommand < ::Data.define(:cmake, :source, :build, :ninja, :cache, :env)
    # The languages whose launcher every command names, empty where +env+
    # names none.
    LANGUAGES = %w[C CXX].freeze

    # Apple's languages, whose launcher is named only where +env+ or the tree
    # knows one, since a tree that never enabled them would warn of an unused
    # variable.
    APPLE_LANGUAGES = %w[OBJC OBJCXX].freeze

    # The command's words. +definitions+ is what else to set in the cache,
    # each value by its NAME:TYPE.
    def to_a(definitions)
      [cmake, "-S", source, "-B", build] + generator + launchers +
        definitions.map { |name, value| "-D#{name}=#{value}" }
    end

    # CMake keeps the generator's program in its cache, CMAKE_MAKE_PROGRAM,
    # which find_program fills once and never searches for again while it is
    # set (CMakeNinjaFindMake.cmake), so a tree configured before a version
    # manager moved or upgraded ninja otherwise fails in project(), running a
    # ninja that is gone. Naming it changes no compile command, so nothing is
    # rebuilt for it.
    private def generator
      ninja ? ["-G", "Ninja", "-DCMAKE_MAKE_PROGRAM:FILEPATH=#{ninja}"] : []
    end

    # CMake takes CMAKE_<language>_COMPILER_LAUNCHER from the environment
    # only when it makes a tree, so a tree configured before a version
    # manager moved ccache went on compiling through the one that is gone,
    # every compile command failing with "not found".
    private def launchers
      variables(LANGUAGES).concat(variables(APPLE_LANGUAGES).select { |variable| known?(variable) })
        .map { |variable| "-D#{variable}:STRING=#{env.fetch(variable, '')}" }
    end

    private def variables(languages)
      languages.map { |language| "CMAKE_#{language}_COMPILER_LAUNCHER" }
    end

    private def known?(variable)
      env.key?(variable) || cache.include?("#{variable}:")
    end
  end
end
