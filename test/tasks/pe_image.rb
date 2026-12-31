# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Writes small PE images, for the tests of what reads Windows' DLLs, so that
# they run on every system.
module PEImage
  X64 = 0x8664
  ARM64 = 0xAA64

  # A PE32+ image for +machine+ that imports +imports+ through its import
  # table and +delayed+ through its delay-load import table, with the
  # sections +sections+ besides its .idata, whose long names go in a
  # string table, and +strings+ in its data. It imports from each DLL among
  # +imports+ the +functions+ it has there, each a name or a number. It is a
  # PE32 image unless +plus+, and has +count+ data directories.
  def image(machine: X64, imports: [], delayed: [], functions: {}, sections: [], strings: "", plus: true, count: 16)
    rva = 0x1000
    names = (imports + delayed).map { |name| "#{name}\0" }
    table = (imports.size + 1) * 20
    delay_table = (delayed.size + 1) * 32
    offsets = names.each_with_index.map { |_, index| rva + table + delay_table + names.first(index).sum(&:bytesize) }
    thunks = rva + table + delay_table + names.sum(&:bytesize) + strings.bytesize
    lookups = imports.map { |name| lookup(functions.fetch(name, []), thunks).tap { |bytes| thunks += bytes.bytesize } }
    starts = lookups.each_index.map { |index| thunks - lookups.drop(index).sum(&:bytesize) }
    body = imports.each_index.map { |index| [starts[index], 0, 0, offsets[index], starts[index]].pack("V5") }.join + ("\0" * 20)
    body += delayed.each_index.map { |index| [1, offsets[imports.size + index], 0, 0, 0, 0, 0, 0].pack("V8") }.join
    body += ("\0" * 32) + names.join + strings + lookups.join
    directories = Array.new(16) { [0, 0] }
    directories[1] = [rva, table] if imports.any?
    directories[13] = [rva + table, delay_table] if delayed.any?
    magic, before = plus ? [0x20B, 106] : [0x10B, 90]
    fields = [magic].pack("v") + ("\0" * before)
    optional = fields + [count].pack("V") + directories.flatten.pack("V*")
    string_table = sections.map { |name| "#{name}\0" }.join
    headers = ["MZ", "\0" * 58, [0x40].pack("V"), "PE\0\0"].join
    symbols = 0x200 + body.bytesize
    coff = [machine, sections.size + 1, 0, symbols, 0, optional.bytesize, 0x2022].pack("vvVVVvv")
    section_table = section(".idata", rva, body.bytesize, 0x200) +
      sections.each_with_index.map { |_, index| section("/#{4 + sections.first(index).sum { |name| name.size + 1 }}", 0, 0, 0) }.join
    header = headers + coff + optional + section_table
    (header + ("\0" * (0x200 - header.bytesize)) + body + [string_table.bytesize + 4].pack("V") + string_table).b
  end

  # The import lookup table of +functions+, to be at the RVA +rva+, with the
  # names it points at after it, each behind the two bytes of its hint.
  def lookup(functions, rva)
    at = rva + ((functions.size + 1) * 8)
    hints = functions.grep(String).map { |name| "\0\0#{name}\0" }
    named = hints.map { |hint| at.tap { at += hint.bytesize } }
    entries = functions.map { |function| function.is_a?(String) ? named.shift : (1 << 63) | function }
    [*entries, 0].pack("Q<*") + hints.join
  end

  def section(name, rva, size, raw)
    [name].pack("a8") + [size, rva, size, raw, 0, 0].pack("V6") + [0, 0].pack("vv") + [0].pack("V")
  end
end
