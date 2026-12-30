# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "rbconfig"
require_relative "cpp_gates"
require_relative "engine_sources"
require_relative "push_check"

# clang-tidy checks the sources the host's build compiles.
CPP_FILES = CppGates::Files.new(root: ".", platform: EngineSources.platform(RbConfig::CONFIG["host_os"]))

# The clang-format check of +files+' sources and headers, as cpp:format and
# cpp:format:fix run it, with Lota's style.
def cpp_format(files = CPP_FILES)
  CppGates::Format.new(files: files.all, style: "ext/.clang-format")
end

# The clang-tidy check of +sources+, by default all of +files+' sources, as
# cpp:tidy runs it, with Lota's settings and the engine build's
# compilation database.
def cpp_tidy(files = CPP_FILES, sources: files.sources)
  CppGates::Tidy.new(files: sources, config: "ext/.clang-tidy", compile_commands: ENGINE.compile_commands,
    headers: files.ext)
end

# The clang-tidy check of the sources only this platform compiles, as
# cpp:tidy:platform runs it.
def cpp_tidy_platform(files = CPP_FILES)
  cpp_tidy(files, sources: files.own_sources)
end

namespace :cpp do
  desc "Check Lota's own C++ layout with clang-format"
  task :format do
    cpp_format.check.conclude("cpp:format", hint: "bundle exec rake cpp:format:fix rewrites the layout")
  end

  namespace :format do
    desc "Rewrite Lota's own C++ with clang-format"
    task :fix do
      cpp_format.fix.conclude("cpp:format:fix")
    end
  end

  desc "Check Lota's own C++ with clang-tidy, every warning an error"
  task tidy: "engine:configure" do
    cpp_tidy.check.conclude("cpp:tidy")
  end

  namespace :tidy do
    # What CI's quick gate runs on Linux beside rake quick_gate, so that a
    # push that changes what clang-tidy reads learns of a refusal. All of
    # it, since clang-tidy sees a header's fault only through the sources
    # that include it, and a template's only where one uses it.
    desc "Check all of Lota's C++ with clang-tidy when the commits of RANGE change what it reads"
    task :pushed, [:range] do |_task, args|
      next puts("cpp:tidy:pushed: the commits change nothing clang-tidy reads") unless
        CppGates.tidy_reads?(PushCheck.changes(Dir.pwd, args.fetch(:range)))

      Rake::Task["cpp:tidy"].invoke
    end

    # What a push waits for (rake push_check, which has configured the build),
    # since each source takes seconds. A header's fault can show only in a
    # source that includes it, which CI checks after the push, as it does
    # every source on Windows, whose commands are GCC's and not clang's.
    task :changed, [:range] do |_task, args|
      next puts("cpp:tidy:changed: clang-tidy can't read this build's commands on Windows; CI checks it") if Gem.win_platform?

      cpp_tidy(sources: CppGates.among(CPP_FILES.sources, PushCheck.changes(Dir.pwd, args.fetch(:range)))).check.conclude("cpp:tidy:changed")
    end

    # The quick gate runs this rather than cpp:tidy, which takes
    # minutes: the sources only this platform compiles are the ones a
    # gate on another platform cannot read, such as Objective-C++, which
    # Linux's gate leaves to macOS's.
    desc "Check with clang-tidy the C++ only this platform compiles"
    task platform: "engine:configure" do
      cpp_tidy_platform.check.conclude("cpp:tidy:platform")
    end
  end
end

desc "Run every C++ gate"
task cpp: %w[cpp:format cpp:tidy]
