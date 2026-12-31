# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "rake_file"
require_relative "../../tasks/executable"
require_relative "../../tasks/push_check"
require_relative "../../tasks/reuse_lint"
require_relative "../../tasks/tool_build"

# The tasks of tasks/lint.rake, with the programs they run recorded or
# stood in for.
class LintTasksTest < Minitest::Test
  include TreeHelper
  include RakeFile

  rake_file "tasks/lint.rake"

  HEADER = "# SPDX-FileCopyrightText: 2026 A\n# SPDX-License-Identifier: MIT\n"
  WRITTEN = "#--\n#{HEADER}#++\n\n"
  UNWRITTEN = "#{HEADER}\nputs 1\n"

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

  # Runs the block where the REUSE tool can't be run.
  def without_reuse(&)
    replacing(ReuseLint, :new, -> (_) { raise ReuseLint::Failure, "no REUSE tool" }, &)
  end

  # Runs the block in a tree with +files+, a Hash of each path to its
  # content, where the commits of any range change +changed+.
  def in_checkout(files, changed: files.keys, &)
    in_tree do |root|
      files.each { |path, content| write(root, path, content) }
      ranges = @ranges = []
      replacing(PushCheck, :changes, -> (_, range) { ranges << range; changed }) do
        Dir.chdir(root, &)
      end
    end
  end

  def test_rubycritic_reads_lota_and_its_signatures
    run_task("rubycritic")

    assert_equal [["bundle exec rubycritic --no-browser lib sig"]], commands
  end

  def test_reuse_lint_says_how_many_files_comply
    in_checkout({}) do
      reusing do
        out, = run_task("reuse:lint")

        assert_equal "reuse: the 7 files git knows comply with REUSE\n", out
      end
    end
  end

  def test_reuse_lint_lists_what_does_not_comply
    in_checkout({}) do
      reusing(problems: ["missing: a.rb", "bad: b.rb"]) do
        said = abort_of("reuse:lint")

        assert_includes said, "the files git knows do not comply with REUSE:\n  missing: a.rb\n  bad: b.rb\n"
      end
    end
  end

  def test_reuse_lint_refuses_a_ruby_header_that_normalizing_would_rewrite
    in_checkout({ "a.rb" => UNWRITTEN }) do
      replacing(ReuseLint, :new, -> (_) { Data.define(:known).new(["a.rb"]) }) do
        assert_includes abort_of("reuse:lint"), "Ruby headers need rewriting:\n  a.rb: its header"
      end
    end
  end

  def test_reuse_lint_says_why_the_tool_could_not_check
    in_checkout({}) do
      without_reuse { assert_equal "❌ reuse: no REUSE tool\n", abort_of("reuse:lint") }
    end
  end

  def test_reuse_changed_checks_the_files_that_the_commits_of_a_range_change
    in_checkout({ "a.rb" => "#{WRITTEN}puts 1\n" }) do
      reusing do
        out, = run_task("reuse:changed", "old..new")

        assert_equal "reuse: the files the commits change comply with REUSE\n", out
      end
    end

    assert_equal ["old..new"], @ranges
  end

  def test_reuse_changed_checks_the_unpushed_commits_without_a_range
    in_checkout({}) do
      replacing(RakeFile::MAIN, :red_before_green_range, -> { "trunk..HEAD" }) do
        reusing { run_task("reuse:changed") }
      end
    end

    assert_equal ["trunk..HEAD"], @ranges
  end

  def test_reuse_changed_lists_what_does_not_comply
    in_checkout({}) do
      reusing(problems: ["a.md has no header"]) do
        said = abort_of("reuse:changed", "old..new")

        assert_includes said, "files the commits change do not comply with REUSE"
        assert_includes said, "\n  a.md has no header\n"
      end
    end
  end

  def test_reuse_changed_refuses_a_ruby_header_that_normalizing_would_rewrite
    in_checkout({ "a.rb" => UNWRITTEN }) do
      reusing { assert_includes abort_of("reuse:changed", "old..new"), "Ruby headers need rewriting:" }
    end
  end

  def test_reuse_changed_says_why_the_tool_could_not_check
    in_checkout({}) do
      without_reuse { assert_equal "❌ reuse: no REUSE tool\n", abort_of("reuse:changed", "old..new") }
    end
  end

  def test_reuse_fix_annotates_code_and_documentation_under_their_licenses
    in_checkout({}) do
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

  def test_reuse_fix_says_when_no_file_lacks_a_header
    in_checkout({}) do
      reusing do
        out, = run_task("reuse:fix")

        assert_includes out, "All files have REUSE headers!\n"
      end
    end

    assert_empty commands
  end

  def test_normalize_ruby_rewrites_the_headers_that_are_not_written_that_way
    files = { "a.rb" => UNWRITTEN, "lib/b.rake" => "#{WRITTEN}puts 1\n", "vendor/c.rb" => UNWRITTEN }
    in_checkout(files) do
      out, = run_task("reuse:normalize_ruby")

      assert_equal "  Normalized a.rb\nFixed 1 files.\n", out
      assert_equal "#{WRITTEN}puts 1\n", File.read("a.rb")
      assert_equal UNWRITTEN, File.read("vendor/c.rb")
    end
  end

  def test_normalize_ruby_says_when_every_file_is_written_that_way
    in_checkout({ "a.rb" => "#{WRITTEN}puts 1\n" }) do
      out, = run_task("reuse:normalize_ruby")

      assert_equal "All Ruby files properly normalized!\n", out
    end
  end

  def test_the_documentation_lint_runs_rdocs_coverage_in_a_rake_of_its_own
    run_task("lint:safe_rdoc_coverage")

    assert_equal [["bundle exec rake rdoc:coverage"]], commands
  end

  def test_the_rubocop_fix_corrects_every_offense_it_can
    run_task("lint:fix:rubocop")

    assert_equal [["bundle exec rubocop --autocorrect-all"]], commands
  end

  def test_checking_the_workflows_hands_actionlint_the_shellcheck_on_path
    replacing(Executable, :find, -> (name) { "/tools/#{name}" }) do
      running(ToolBuild::SHELLCHECK) { run_task("lint:workflows") }
    end

    assert_equal [["actionlint", "-shellcheck=/tools/shellcheck"]], commands
    assert_equal ["lint:workflows"], @checked
  end

  def test_checking_the_workflows_needs_shellcheck
    replacing(Executable, :find, -> (_) {}) do
      running(ToolBuild::SHELLCHECK) do
        assert_includes abort_of("lint:workflows"), "lint:workflows needs shellcheck on PATH"
      end
    end

    assert_empty commands
  end

  # Runs the block where +tool+ runs, noting the task it checks for.
  def running(tool, &)
    checked = @checked = []
    replacing(tool, :check, -> (task, &check) { checked << task; check.call }, &)
  end

  {
"cutter" => [ToolBuild::CUTTER, %w[cutter lint]],
"alibi" => [ToolBuild::ALIBI, %w[alibi]],
"conveyance" => [ToolBuild::CONVEYANCE, %w[conveyance check]],
"crosslint" => [ToolBuild::CROSSLINT, %w[crosslint check]],
}.each do |name, (tool, command)|
    define_method("test_lint_#{name}_runs_#{name}_where_its_build_runs") do
      running(tool) { run_task("lint:#{name}") }

      assert_equal [command], commands
      assert_equal ["lint:#{name}"], @checked
    end
  end

  # The task that each short name runs is another of this file's.
  def invoked_by(name)
    invoked = []
    stand_in = Data.define(:name, :invoked) { def invoke = invoked << name }
    replacing(Rake::Task, :[], -> (task) { stand_in.new(task, invoked) }) { run_task(name) }
    invoked
  end

  def test_each_short_name_runs_its_task
    assert_equal ["reuse:lint"], invoked_by("reuse")
    assert_equal ["lint:fix:all"], invoked_by("lint:fix")
    assert_equal ["lint:all"], invoked_by("lint")
    assert_equal ["lint:fix:rubocop"], application["rubocop:autocorrect_all"].prerequisites
  end
end
