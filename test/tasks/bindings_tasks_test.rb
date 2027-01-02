# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "rake_file"
require_relative "../../tasks/bindings/generator"
require_relative "../../tasks/bindings/report"

# The tasks of tasks/bindings.rake, with a stand-in for the generator.
class BindingsTasksTest < Minitest::Test
  include TreeHelper
  include RakeFile

  rake_file "tasks/bindings.rake"

  # A generator that notes that it writes, and finds +problems+.
  Generator = Data.define(:problems, :written) do
    def write = written << :all
    def files = { "a.cpp" => "", "b.cpp" => "" }
  end

  # Runs the block while the generator is one that finds +problems+.
  def generating(problems: [], &)
    asked = @asked = []
    generator = Generator.new(problems:, written: @written = [])
    replacing(RakeFile::MAIN, :`, -> (command) { "#{command}\n" }) do
      replacing(Bindings::BindingList, :load, -> (path) { "the list at #{path}" }) do
        replacing(Bindings::BindingExceptions, :load, -> (path) { "the exceptions at #{path}" }) do
          replacing(Bindings::Generator, :new, -> (**options) { asked << options; generator }, &)
        end
      end
    end
  end

  def test_generate_writes_the_files_and_says_how_many
    generating do
      out, = run_task("bindings:generate")

      assert_equal "✅ Wrote 2 generated files\n", out
    end

    assert_equal [:all], @written
  end

  def test_generate_reads_love_lotas_lists_and_the_style_of_its_cpp
    generating { run_task("bindings:generate") }

    assert_equal [
{
      root: ".",
      love: "vendor/love",
      style: "ext/.clang-format",
      list: "the list at ext/lota/bindings.rb",
      exceptions: "the exceptions at binding_exceptions.rb",
      label: "vendor/love git -C vendor/love rev-parse HEAD",
    },
], @asked
  end

  def test_check_passes_files_that_match_and_writes_none
    generating do
      out, = run_task("bindings:check")

      assert_equal "✅ The generated bindings match the generator\n", out
    end

    assert_empty @written
  end

  def test_check_fails_with_each_difference
    generating(problems: ["a.cpp differs", "b.cpp is missing"]) do
      said = abort_of("bindings:check")

      assert_includes said, "do not match what the generator writes:\n  a.cpp differs\n  b.cpp is missing\n\n"
      assert_includes said, "run `bundle exec rake bindings:generate` to regenerate them."
    end
  end

  # Runs the block while the report on LÖVE's functions is "the report".
  def reporting(&)
    replacing(Bindings::Survey, :load, -> (love) { "the survey of #{love}" }) do
      replacing(Bindings::Report, :new, -> (survey) { "a report on #{survey}\n" }, &)
    end
  end

  def test_report_prints_the_report
    reporting do
      out, = run_task("bindings:report")

      assert_equal "a report on the survey of vendor/love\n", out
    end
  end

  def test_report_writes_it_into_the_file_it_is_given
    in_tree do |dir|
      path = File.join(dir, "report.txt")
      reporting do
        out, = run_task("bindings:report", path)

        assert_equal "✅ Wrote the binding report to #{path}\n", out
      end

      assert_equal "a report on the survey of vendor/love\n", File.read(path)
    end
  end
end
