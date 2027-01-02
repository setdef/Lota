# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require "tmpdir"

# Whether two Mach-O libraries have the same code and data. A link of the
# same objects in another folder writes three things anew, which this takes
# out of a copy of each before it compares them byte for byte:
#
# - the debug map, the symbol table's debugging entries, which name each
#   object file by its path and date; only debuggers and dsymutil read them
#   (strip -S);
# - the UUID the linker gives the build, by which a debugger or a crash
#   report finds its symbols (strip -no_uuid);
# - the code signature, which holds digests of the rest.
#
# Any other difference counts: code, data, other symbols, load commands.
#
# It needs a Mac, for codesign and Xcode's strip.
#
# Usage: ruby same_binary.rb ONE TWO, which exits 0 when they are the same
# and 1 when not.
module SameBinary
  # +run+ runs each command, as Kernel#system does.
  def self.same?(one, two, run: method(:system))
    Dir.mktmpdir("lota-same-binary") do |dir|
      contents = [one, two].each_with_index.map do |path, index|
        copy = File.join(dir, index.to_s)
        FileUtils.cp(path, copy)
        run.call("codesign", "--remove-signature", copy, exception: true)
        run.call("xcrun", "strip", "-S", "-no_uuid", copy, exception: true)
        File.binread(copy)
      end
      contents.first == contents.last
    end
  end

  # Says on +out+ whether the libraries are the same, and answers the
  # program's exit status.
  def self.main(one, two, out: $stdout, run: method(:system))
    same = same?(one, two, run:)
    out.puts same ? "the same code and data" : "code or data differ"
    same ? 0 : 1
  end
end

exit SameBinary.main(*ARGV) if $PROGRAM_NAME == __FILE__
