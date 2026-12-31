# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "rake_file"
require_relative "../../tasks/reuse_lint"

# The tasks of tasks/lint.rake, with the programs they run recorded or
# stood in for.
class LintTasksTest < Minitest::Test
  include TreeHelper
  include RakeFile

  rake_file "tasks/lint.rake"

  # A REUSE tool that answers +check+ with a report of these, and
  # +check_files+ with +problems+.
  Reuse = Data.define(:problems, :missing) do
    def known = []
    def check = self
    def check_files(_paths) = problems
    def compliant? = problems.empty?
    def files = 7
  end

  def reusing(problems: [], missing: [], &)
    fake = Reuse.new(problems:, missing:)
    replacing(ReuseLint, :new, -> (_) { fake }, &)
  end

  # Runs the block in an empty tree.
  def in_checkout(&)
    in_tree { |root| Dir.chdir(root, &) }
  end

  def test_reuse_fix_annotates_code_and_documentation_under_their_licenses
    in_checkout do
      reusing(missing: ["lib/a b.rb", "doc/it's.md", "logo.png"]) do
        out, = run_task("reuse:fix")

        assert_includes out, "Annotating lib/a b.rb with AGPL-3.0-or-later\n"
        assert_includes out, "Skipping logo.png (unknown extension: .png)\n"
      end
    end

    annotate = -> (license, file) do
      ["reuse", "annotate", "--license", license, "--copyright", "setdef <kerrick@setdef.com>", "--skip-existing", file]
    end
    assert_equal [annotate.("AGPL-3.0-or-later", "lib/a b.rb"), annotate.("CC-BY-SA-4.0", "doc/it's.md")], commands
  end
end
