# frozen_string_literal: true

# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later

# Whether two static archives hold the same members, in the same order,
# with the same names and bytes, whatever dates, owners, and modes their
# headers record: ar(5)'s format, with BSD's long names ("#1/LENGTH",
# the name first in the data) and GNU's ("/OFFSET" into the "//" table).
#
# One difference is forgiven, and said: the name of the temporary folder
# fledge build compiles a gem's extension in (Dir.mktmpdir's
# "fledge-buildDATE-PID-RANDOM" in Fledge v0.14.0, and
# ".fledge-build-DATE-PID-RANDOM" before it), which a compiler's debug information
# records and which no two builds share. A member that differs in
# anything else fails.
#
# Exits 0 when they match, and 1 when not, naming every member that
# differs.
#
# Usage: ruby same_members.rb ONE.a TWO.a

module SameMembers
  # Fledge's temporary build folder's name, which differs in every build.
  FLEDGE_WORK = /fledge-build-?\d{8}-\d+-[a-z0-9]+/n

  # Each member of the archive at +path+, as its name and its bytes.
  def self.members(path)
    data = File.binread(path)
    raise "#{path} is not an archive" unless data.start_with?("!<arch>\n")

    offset = 8
    names = nil
    list = []
    while offset + 60 <= data.bytesize
      header = data.byteslice(offset, 60)
      name = header[0, 16].rstrip
      size = Integer(header[48, 10].strip)
      body = data.byteslice(offset + 60, size)
      if (length = name[%r{\A#1/(\d+)\z}, 1])
        name = body.byteslice(0, Integer(length)).delete("\0")
        body = body.byteslice(Integer(length)..)
      elsif name == "//"
        names = body
      elsif (index = name[%r{\A/(\d+)\z}, 1])
        name = names.byteslice(Integer(index)..)[%r{\A[^/\n]*}]
      end
      list << [name, body] unless name == "//"
      offset += 60 + size + (size.odd? ? 1 : 0)
    end
    list
  end

  # Whether the archives at +one+ and +two+ hold the same members, and a
  # line that says so or what differs.
  def self.compare(one, two)
    first, second = [one, two].map { |path| members(path) }
    return [false, "#{one} holds #{first.size} members, #{two} #{second.size}"] unless first.size == second.size

    forgiven = []
    different = []
    first.zip(second).each_with_index do |((name, body), (other_name, other_body)), index|
      next if name == other_name && body == other_body

      if name == other_name && body.gsub(FLEDGE_WORK, "fledge-build") == other_body.gsub(FLEDGE_WORK, "fledge-build")
        forgiven << name
      else
        different << "member #{index}: #{name} (#{body.bytesize} bytes) and #{other_name} (#{other_body.bytesize} bytes)"
      end
    end
    return [false, "#{different.size} of #{first.size} members differ: #{different.join('; ')}"] unless different.empty?

    but = ", but for the name of fledge build's temporary folder in #{forgiven.join(', ')}" unless forgiven.empty?
    [true, "the same #{first.size} members#{but}"]
  end
end

if $PROGRAM_NAME == __FILE__
  same, report = SameMembers.compare(*ARGV)
  puts report
  exit(same)
end
