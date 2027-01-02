# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/reuse_lint"

# ReuseLint runs the REUSE tool, the real one bin/setup installs, over the
# files git knows in a small repository: tracked or staged, and nothing
# else.
class ReuseLintTest < Minitest::Test
  include TreeHelper

  HEADER = "# SPDX-FileCopyrightText: 2026 Sample Game\n# SPDX-License-Identifier: CC0-1.0\n"

  # A repository whose one file complies, committed.
  def project(dir)
    write(dir, "LICENSES/CC0-1.0.txt", "Creative Commons Legal Code\n")
    write(dir, "game.rb", HEADER)
    run!(dir, "git", "init", "--quiet", "--initial-branch=trunk")
    run!(dir, "git", "add", "--all")
    run!(dir, "git", "-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "--quiet", "-m", "first")
  end

  def test_a_file_git_does_not_know_is_left_out
    in_tree do |dir|
      project(dir)
      write(dir, "scratch/out.txt", "left by another run\n")

      report = ReuseLint.new(dir).check

      assert_predicate report, :compliant?
      assert_empty report.missing
    end
  end

  def test_a_staged_file_with_no_header_fails
    in_tree do |dir|
      project(dir)
      write(dir, "level.txt", "no header\n")
      run!(dir, "git", "add", "level.txt")

      report = ReuseLint.new(dir).check

      refute_predicate report, :compliant?
      assert_equal ["level.txt"], report.missing
      assert_includes report.problems, "missing_licensing_info: level.txt"
    end
  end

  # A tracked file is checked as it is in the working tree, as reuse lint
  # checks it, not as the last commit has it.
  def test_a_tracked_file_whose_header_is_taken_out_fails
    in_tree do |dir|
      project(dir)
      write(dir, "game.rb", "puts 1\n")

      assert_equal ["game.rb"], ReuseLint.new(dir).check.missing
    end
  end

  # The REUSE tool reads any line of a file that holds a tag, such as one in
  # a string a program prints, whose closing quote then ends the license.
  def test_a_license_that_cannot_be_read_is_found_in_the_project_and_in_the_file
    in_tree do |dir|
      project(dir)
      write(dir, "game.rb", %(#{HEADER}puts "#{HEADER.lines.last.chomp}"\n))
      lint = ReuseLint.new(dir)
      report = lint.check

      refute_predicate report, :compliant?
      assert_equal [%(invalid_expression: CC0-1.0" in game.rb)], report.problems
      assert_equal [%(game.rb: invalid SPDX License Expression 'CC0-1.0"')], lint.check_files(%w[game.rb])
    end
  end

  def test_a_license_no_known_file_uses_is_unused_though_a_stray_file_uses_it
    in_tree do |dir|
      project(dir)
      write(dir, "LICENSES/MIT.txt", "MIT License\n")
      run!(dir, "git", "add", "LICENSES/MIT.txt")
      write(dir, "stray.rb", "# SPDX-FileCopyrightText: 2026 Sample Game\n# SPDX-License-Identifier: MIT\n")

      assert_includes ReuseLint.new(dir).check.problems, "unused_licenses: MIT"
    end
  end

  # The tool names a file that it checks alone as Windows does, whatever the
  # path it was given.
  def test_a_file_the_tool_names_with_windows_separators_is_named_with_slashes
    in_tree do |dir|
      project(dir)
      says = [RbConfig.ruby, "-e", %q(puts 'sub\game.rb: a \ in the problem stays'), "--"]
      lint = ReuseLint.new(dir, reuse: says, separator: "\\")

      assert_equal ["sub/game.rb: a \\ in the problem stays"], lint.check_files(%w[game.rb])
    end
  end

  def test_the_files_given_are_checked_alone_and_those_git_does_not_know_are_left_out
    in_tree do |dir|
      project(dir)
      write(dir, "level.txt", "no header\n")
      run!(dir, "git", "add", "level.txt")
      write(dir, "stray.txt", "no header\n")
      lint = ReuseLint.new(dir)

      assert_equal ["level.txt: no license identifier", "level.txt: no copyright notice"].sort,
        lint.check_files(%w[game.rb level.txt stray.txt]).sort
      assert_empty lint.check_files(%w[game.rb stray.txt])
      assert_empty lint.check_files([])
    end
  end

  def test_a_license_whose_text_the_project_lacks_is_named
    in_tree do |dir|
      project(dir)
      write(dir, "other.rb", HEADER.sub("CC0-1.0", "MIT"))
      run!(dir, "git", "add", "other.rb")

      assert_equal ["missing_licenses: MIT"], ReuseLint.new(dir).check.problems
    end
  end

  # A git entry for a submodule and one for a symbolic link are written by
  # hand, since a clone on Windows may have no real links.
  def test_a_submodule_a_link_and_a_file_that_is_gone_are_not_known
    in_tree do |dir|
      project(dir)
      write(dir, "gone.rb", HEADER)
      run!(dir, "git", "add", "gone.rb")
      File.delete(File.join(dir, "gone.rb"))
      object = run!(dir, "git", "rev-parse", "HEAD:game.rb").strip
      commit = run!(dir, "git", "rev-parse", "HEAD").strip
      run!(dir, "git", "update-index", "--add", "--cacheinfo", "160000,#{commit},module", "--cacheinfo", "120000,#{object},link")
      write(dir, "link", HEADER)

      assert_equal %w[LICENSES/CC0-1.0.txt game.rb], ReuseLint.new(dir).known
    end
  end

  def test_a_folder_that_is_no_repository_is_refused
    in_tree do |dir|
      error = assert_raises(ReuseLint::Failure) { capture_subprocess_io { ReuseLint.new(dir).known } }

      assert_equal "git ls-files failed in #{dir}", error.message
    end
  end

  # What +check+, a block, refuses with in a project, where the REUSE tool is
  # the Ruby program +script+.
  def refusal(script, reuse: [RbConfig.ruby, "-e", script, "--"])
    in_tree do |dir|
      project(dir)
      return assert_raises(ReuseLint::Failure) { yield ReuseLint.new(dir, reuse:) }.message
    end
  end

  def test_a_tool_that_fails_and_says_nothing_is_refused
    assert_equal "reuse lint-file failed and said nothing", refusal("exit 1") { |lint| lint.check_files(%w[game.rb]) }
  end

  def test_a_tool_that_is_missing_is_refused
    missing = ["no-such-reuse"]

    assert_match(/\Areuse lint-file didn't run .*; bin.setup installs reuse\z/, refusal(nil, reuse: missing) { |lint| lint.check_files(%w[game.rb]) })
    assert_match(/\Areuse lint gave no report \([^;]*\); bin.setup/, refusal(nil, reuse: missing, &:check))
  end

  def test_a_tool_that_gives_no_report_is_refused_with_what_it_said
    assert_match(/\Areuse lint gave no report .*; it broke\); bin/, refusal("warn 'it broke'", &:check))
  end

  def test_a_report_on_no_file_is_refused
    report = "{\"summary\": {\"files_total\": 0}}"

    assert_equal "reuse lint checked no file of the 2 git knows", refusal("puts #{report.dump}", &:check)
  end
end
