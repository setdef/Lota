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
    @objects = {}
    @parents = {}
    @running = JSON.parse(ObjectSpace.dump(Fiber.current)).fetch("address")
    roots = ObjectSpace.dump_all(output: :string).each_line.filter_map { |line| read(JSON.parse(line)) }
    walk(roots.reject { |root| root["root"] == STACK })
  end

  # How the object at +address+, as the dump writes it, is reached from a
  # root, or nil where only a stack or another Fiber keeps it.
  def path_to(address)
    return unless @parents.key?(address)

    steps = []
    while @objects.key?(address)
      steps.unshift(describe(address))
      address = @parents[address]
    end
    ["root #{address}", *steps].join(" > ")
  end

  # Keeps +entry+, one line of the dump, and returns it if it is a root.
  private def read(entry)
    return entry if entry["type"] == "ROOT"

    @objects[entry["address"]] = entry if entry["address"]
    entry.delete("references") if another_fiber?(entry)
    nil
  end

  private def another_fiber?(entry) = entry["struct"] == "fiber" && entry["address"] != @running

  # Records, for each object reached from +roots+, the one it was first
  # reached from, nearest the roots first.
  private def walk(roots)
    reached = roots.flat_map { |root| reach(root["root"], root["references"]) }
    reached.each { |address| reached.concat(reach(address, @objects.dig(address, "references"))) }
  end

  private def reach(parent, references)
    Array(references).reject { |address| @parents.key?(address) }.each { |address| @parents[address] = parent }
  end

  private def describe(address)
    object = @objects.fetch(address)
    [object["type"], @objects.dig(object["class"], "name")].compact.join(" ")
  end
end
