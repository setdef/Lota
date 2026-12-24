# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "minitest/autorun"
require "rdoc"

# The API reference RDoc makes of lib/, which the gem's ri and the
# documentation site show.
class ReferenceTest < Minitest::Test
  # RDoc 8.1 reads a comment line that starts with :nodoc: as the enclosing
  # module's when the line's code is a constant, a class, or a
  # private_class_method call, and then leaves the module's later methods
  # out of the reference. Put the directive after the code there instead.
  INTERNAL = %w[
    Lota::Arg
    Lota::Callbacks
    Lota::Data::Packing::Format
    Lota::EngineClasses
    Lota::Lua
    Lota::NoGame
    Lota::Restart::Snapshot
  ].freeze

  def test_only_internal_modules_are_left_out
    assert_equal INTERNAL, nodoc_modules
  end

  private def nodoc_modules
    Dir.chdir(File.expand_path("..", __dir__)) do
      parse(Dir["lib/**/*.rb"]).all_classes_and_modules.select(&:received_nodoc).map(&:full_name).sort
    end
  end

  private def parse(files)
    options = RDoc::Options.new
    options.files = files
    options.verbosity = 0
    options.dry_run = true
    options.root = Pathname(Dir.pwd)
    options.finish
    RDoc::RDoc.new.tap do |rdoc|
      rdoc.options = options
      rdoc.store = RDoc::Store.new(options)
      rdoc.parse_files(files)
    end.store
  end
end
