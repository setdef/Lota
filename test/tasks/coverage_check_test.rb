# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require "json"

# rake coverage:check, run over a project of one file, one of whose lines no
# test ran.
class CoverageCheckTest < Minitest::Test
  include TreeHelper

  def project(dir)
    write(dir, "Rakefile", "load #{File.join(ROOT, 'tasks/coverage.rake').dump}\n")
    write(dir, "game.rb", "puts 1\n")
    ran = { File.join(dir, "game.rb") => { "lines" => [0], "branches" => {} } }
    record = { "tests" => { "coverage" => ran, "timestamp" => Time.now.to_i } }
    write(dir, "tmp/coverage/records/1.json", JSON.generate(record))
    git_stage(dir)
  end

  # Else a system whose floors file was deleted would pass with any code
  # untested.
  def test_a_system_with_no_floors_file_fails
    in_tree do |dir|
      project(dir)

      output, status = Open3.capture2e(RbConfig.ruby, "-S", "rake", "coverage:check", chdir: dir)

      refute_predicate status, :success?, output
      assert_includes output, ".config/coverage/"
    end
  end
end
