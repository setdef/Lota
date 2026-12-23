# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/package_check"

# How the delivery check gives a game, such as Lövetest's, the gems it
# requires besides Lota: copies of the installed ones, which a computer
# with no compiler can take, where installing one with a C extension again
# would build it.
class PackageDependenciesTest < Minitest::Test
  include TreeHelper

  # A gem with a C extension, installed under +root+ as RubyGems lays one
  # out, the extension built.
  def installed(root)
    spec = Gem::Specification.new do |gem|
      gem.name = "parser"
      gem.version = "1.0.0"
      gem.summary = "A gem with a C extension."
      gem.authors = ["Lota's tests"]
      gem.extensions = ["ext/extconf.rb"]
    end
    file = write(root, "specifications/parser-1.0.0.gemspec", spec.to_ruby)
    write(root, "gems/parser-1.0.0/lib/parser.rb")
    Gem::Specification.load(file).tap do |loaded|
      FileUtils.mkdir_p(loaded.extension_dir)
      FileUtils.touch(loaded.gem_build_complete_path)
    end
  end

  def test_a_gem_is_copied_with_the_extension_built_for_it
    in_tree do |dir|
      home = File.join(dir, "home")

      PackageCheck.copy_gem(installed(File.join(dir, "ruby")), home)

      copy = Gem::Specification.load(File.join(home, "specifications/parser-1.0.0.gemspec"))
      assert_path_exists File.join(copy.full_gem_path, "lib/parser.rb")
      assert_path_exists copy.gem_build_complete_path
      assert copy.full_gem_path.start_with?(home), copy.full_gem_path
    end
  end
end
