# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "open3"
require_relative "check"

module WindowsChecks
  # Lists the files of a library's source that a build compiled, by the
  # notices of copyright and the licenses they state, for whoever records the
  # library in ext/lota/licenses.rb.
  class CompiledNotices
    # Words that name or quote a license.
    LICENSE_WORDS = [
      "GNU Library General Public",
      "GNU Lesser General Public",
      "GNU General Public",
      "MIT",
      "BSD",
      "Apache",
      "public domain",
      "Permission is hereby",
      "Redistribution and use",
    ].freeze

    # What starts or ends a line of a comment, around its text.
    COMMENT = %r{\A[\s/*#;-]+|[\s*/]+\z}

    # [build] The folder that ninja built in.
    # [source] The folder of the library's source.
    def initialize(build, source, commands: Open3, out: $stdout)
      @build = build
      @source = File.join(File.expand_path(source), "")
      @commands = commands
      @out = out
    end

    def run
      files = compiled
      raise Failure, "#{@build} compiled no file of #{@source}" if files.empty?

      @out.puts "#{files.size} files of #{@source} compiled"
      files.group_by { |file| stated(file) }.sort.each do |statement, alike|
        @out.puts "--- #{statement}", alike.map { |file| "    #{file[(@source.size)..]}" }
      end
    end

    # The library's files that ninja's log of dependencies lists. Windows
    # matches paths in any case.
    private def compiled
      listed, status = @commands.capture2("ninja", "-C", @build, "-t", "deps")
      raise Failure, "ninja -t deps failed in #{@build}" unless status.success?

      paths = listed.lines.map { |line| File.expand_path(line.strip, @build) }.uniq
      paths.select { |path| path.downcase.start_with?(@source.downcase) }.sort
    end

    # The licenses that +file+ names, and its notices of copyright, as a line.
    private def stated(file)
      text = File.binread(file).force_encoding(Encoding::UTF_8).scrub
      notices = text.scan(/^.*copyright.*$/i).map { |line| line.gsub(COMMENT, "") }
      licenses = LICENSE_WORDS.select { |words| text.include?(words) }
      return "states nothing" if (licenses + notices).empty?

      "#{licenses.join(', ')}: #{notices.sort.join(' | ')}"
    end
  end
end
