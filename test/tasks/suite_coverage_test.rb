# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/suite_coverage"

# SuiteCoverage finds what no process of a run of the tests ran.
class SuiteCoverageTest < Minitest::Test
  SOURCE = <<~RUBY
    def pick(left)
      if left
        :left
      else
        :right
      end
    end
  RUBY

  # What one process counts of SOURCE, where it calls pick(true) +left+
  # times and pick(false) +right+ times.
  def counted(left, right)
    arms = { "[:then, 1, 3, 4, 3, 9]" => left, "[:else, 2, 5, 4, 5, 10]" => right }
    { "lines" => [1, left + right, left, nil, right, nil, nil], "branches" => { "[:if, 0, 2, 2, 6, 5]" => arms } }
  end

  # The places missed of a checkout's lib/pick.rb and lib/never.rb, which
  # no process loads, once a process has left each of +records+.
  def missed(*records)
    Dir.mktmpdir do |root|
      root = File.realpath(root)
      FileUtils.mkdir_p(%w[lib records].map { |folder| File.join(root, folder) })
      %w[pick never].each { |name| File.write(File.join(root, "lib/#{name}.rb"), SOURCE) }
      records.each_with_index do |record, index|
        entry = { "coverage" => { File.join(root, "lib/pick.rb") => record }, "timestamp" => Time.now.to_i }
        File.write(File.join(root, "records/#{index}.json"), JSON.generate("tests" => entry))
      end
      capture_io do
        return SuiteCoverage.missed(File.join(root, "records"), files: %w[lib/pick.rb lib/never.rb], root:,
          report: File.join(root, "report"))
      end
    end
  end

  def test_a_place_that_one_process_runs_is_no_miss
    assert_equal({ "lines" => [], "branches" => [] }, missed(counted(1, 0), counted(0, 2)).fetch("lib/pick.rb"))
  end

  def test_a_place_that_no_process_runs_is_a_miss
    assert_equal({ "lines" => [5], "branches" => ["5 (else)"] }, missed(counted(1, 0), counted(3, 0)).fetch("lib/pick.rb"))
  end

  def test_a_file_that_no_process_loads_misses_all_it_has
    assert_equal({ "lines" => [1, 2, 3, 5], "branches" => ["3 (then)", "5 (else)"] }, missed(counted(1, 1)).fetch("lib/never.rb"))
  end

  def test_the_files_are_lotas_ruby_and_neither_the_tests_nor_code_from_elsewhere
    paths = %w[lib/lota.rb tasks/lint.rake Rakefile exe/lota bin/setup test/lua_test.rb vendor/goodcop/x.rb README.rdoc]
    first_lines = { "exe/lota" => "#!/usr/bin/env ruby\n", "bin/setup" => "#!/usr/bin/env bash\n" }

    assert_equal %w[lib/lota.rb tasks/lint.rake Rakefile exe/lota], SuiteCoverage.files(paths, first_line: first_lines.method(:[]))
  end

  def test_the_checkout_has_lotas_program_and_library_among_its_files
    known = SuiteCoverage.known(File.expand_path("../..", __dir__))

    assert_empty %w[exe/lota lib/lota.rb tasks/suite_coverage.rb] - known
  end

  def test_a_folder_git_has_no_checkout_in_is_refused
    Dir.mktmpdir do |folder|
      capture_subprocess_io do
        error = assert_raises(ArgumentError) { SuiteCoverage.known(folder) }
        assert_equal "git ls-files failed in #{folder}", error.message
      end
    end
  end
end
