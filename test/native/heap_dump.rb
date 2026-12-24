# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "json"
require "objspace"

# What keeps each live object alive, read from a dump of the heap
# (ObjectSpace.dump_all). Ruby's collector reads the running thread's machine
# stack and registers conservatively (the "machine_context" root, gc.c,
# gc_mark_roots_ctx): a word that earlier work left there, holding the address
# of a slot a new object has since taken, keeps that object alive. Nothing
# holds such an object, so the paths here start at every other root. Another
# thread's stack is marked through its Thread object, so a stale word there
# still counts as a hold, and the path to it names the Thread.
#
# Make one on the thread's first Fiber. From any other, the first Fiber's
# stack is marked through the Fiber object, and the dump can't tell its stale
# words from references.
class HeapDump
  STACK = "machine_context"

  def initialize
    @objects = {}
    @parents = {}
    roots = ObjectSpace.dump_all(output: :string).each_line.filter_map { |line| read(JSON.parse(line)) }
    walk(roots.reject { |root| root["root"] == STACK })
  end

  # How the object at +address+, as the dump writes it, is reached from a
  # root, or nil where only the stack keeps it.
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
    nil
  end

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
