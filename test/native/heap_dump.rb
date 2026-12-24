# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "json"
require "objspace"

# What keeps each live object alive, read from a dump of the heap
# (ObjectSpace.dump_all).
#
# Ruby's collector reads every stack conservatively: a word that earlier work
# left there, holding the address of a slot a new object has since taken,
# keeps that object alive, and nothing holds such an object. So the paths here
# follow no reference that can be such a word. Ruby 4.1.0-preview2 marks the
# running Fiber's stack and registers as the "machine_context" root (gc.c,
# gc_mark_roots_ctx), and every other Fiber's, whether it is suspended or
# another thread's, through that Fiber's object (vm.c,
# rb_execution_context_mark_ctx), whose other references the dump lists with
# nothing to tell them from the stack's words. So the paths follow the
# running Fiber's references and no other Fiber's.
#
# They therefore miss what only another Fiber holds: its local variables, its
# fiber-local variables and storage, and what its block captured.
#
# Make one on the Fiber whose local variables count as holds.
class HeapDump
  STACK = "machine_context"

  def initialize
    @running = JSON.parse(ObjectSpace.dump(Fiber.current)).fetch("address")
    @dump = ObjectSpace.dump_all(output: :string).b
  end

  # How the object at +address+, as the dump writes it, is reached from a
  # root, or nil where only a stack or another Fiber keeps it.
  #
  # The search goes from the object to what refers to it, and on up to the
  # nearest root. A process has a million objects and the way up passes a
  # few, so it reads those lines of the dump alone.
  def path_to(address)
    below = { address => nil }
    level = [address]
    until level.empty?
      holders = holders_of(level)
      root = holders.find { |holder| holder["type"] == "ROOT" }
      return describe(root, reached(root, level), below) if root

      level = holders.filter_map do |holder|
        found = holder.fetch("address")
        next if below.key?(found)

        below[found] = reached(holder, level)
        found
      end
    end
  end

  # The entries of the dump that hold any of the objects at +addresses+.
  private def holders_of(addresses)
    lines_with(addresses).map { |line| JSON.parse(line) }.select { |entry| follows?(entry) && reached(entry, addresses) }
  end

  # The lines of the dump that have any of +addresses+ in them.
  private def lines_with(addresses)
    pattern = Regexp.union(addresses.map { |address| "\"#{address}\"" })
    lines = []
    from = 0
    while (found = @dump.index(pattern, from))
      first = (@dump.rindex("\n", found) || -1) + 1
      from = @dump.index("\n", found) || @dump.size
      lines << @dump[first...from]
    end
    lines
  end

  # The first of +addresses+ that +entry+ refers to.
  private def reached(entry, addresses) = (Array(entry["references"]) & addresses).first

  # Whether what +entry+ refers to is no word on a stack.
  private def follows?(entry)
    return entry["root"] != STACK if entry["type"] == "ROOT"

    entry["struct"] != "fiber" || entry["address"] == @running
  end

  # The way from +root+ down to the object the search began at, first to
  # +address+, then by what each step holds in +below+.
  private def describe(root, address, below)
    steps = []
    while address
      steps << name(address)
      address = below[address]
    end
    ["root #{root['root']}", *steps].join(" > ")
  end

  private def name(address)
    object = entry_at(address)
    [object["type"], entry_at(object["class"])["name"]].compact.join(" ")
  end

  private def entry_at(address)
    start = address && @dump.index("{\"address\":\"#{address}\"")
    start ? JSON.parse(@dump[start...(@dump.index("\n", start) || @dump.size)]) : {}
  end
end
