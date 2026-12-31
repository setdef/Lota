# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require_relative "public_constants"
require "minitest/autorun"
require "rdoc"

# The API reference that RDoc makes of lib/ and sig/, for the documentation site and
# rake rdoc by .rdoc_options, and for ri by the gem's rdoc_options.
class ReferenceTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  def test_the_site_shows_what_a_game_can_reach_and_nothing_else
    assert_equal PublicConstants.names, documented { RDoc::Options.load_options.tap { |options| options.files = ["lib", "sig"] } }
  end

  # gem install passes RDoc the gem's options and its folders of source.
  def test_ri_shows_what_a_game_can_reach_and_nothing_else
    spec = Gem::Specification.load(File.join(ROOT, "lota.gemspec"))
    shown = documented { RDoc::Options.new.tap { |options| options.parse([*spec.rdoc_options, *spec.source_paths, *spec.extra_rdoc_files]) } }

    assert_equal PublicConstants.names, shown
  end

  # The full name of each class, module, and constant in Lota that RDoc
  # documents with the options that the block returns.
  private def documented
    Dir.chdir(ROOT) do
      options = yield
      options.verbosity = 0
      options.dry_run = true
      options.finish
      names(parse(options)).select { |name| name.start_with?("Lota::") }.uniq.sort
    end
  end

  private def names(store)
    store.all_classes_and_modules.flat_map do |mod|
      [mod.full_name, *mod.constants.select { |constant| constant.visibility == :public }.map { |constant| "#{mod.full_name}::#{constant.name}" }]
    end
  end

  private def parse(options)
    RDoc::RDoc.new.tap do |rdoc|
      rdoc.options = options
      rdoc.store = RDoc::Store.new(options)
      rdoc.parse_files(options.files)
    end.store
  end
end
