# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/test_start"

# TestStart finds a test file that runs no test when Ruby runs it alone.
class TestStartTest < Minitest::Test
  include TreeHelper

  def test_every_test_file_starts_minitest_by_itself
    idle = Dir.chdir(ROOT) { Dir["test/**/*_test.rb"].grep_v(%r{\Atest/fixtures/}).reject { |path| TestStart.starts?(path) } }

    assert_empty idle, "these run no test by themselves; require test_helper, or minitest/autorun, in each"
  end

  # Whether a test file of +text+, beside a helper that starts Minitest,
  # starts it.
  def starts?(text)
    in_tree do |root|
      write(root, "test/test_helper.rb", %(require "minitest/autorun"\n))
      write(root, "test/tasks/helper.rb", %(require_relative "../test_helper"\n))
      write(root, "test/tasks/a_test.rb", text)
      TestStart.starts?(File.join(root, "test/tasks/a_test.rb"), folder: File.join(root, "test"))
    end
  end

  def test_a_file_starts_it_itself_or_through_the_files_it_requires
    assert starts?(%(require "minitest/autorun"\n))
    assert starts?(%(require_relative "helper"\n))
    assert starts?(%(require "test_helper"\n))
  end

  def test_a_file_that_loads_minitest_alone_doesnt
    refute starts?(%(require "minitest"\n\nclass ATest < Minitest::Test\nend\n))
  end

  # Several tests write a program that starts Minitest.
  def test_a_require_in_a_comment_a_string_or_a_method_doesnt_count
    refute starts?(%(# require "minitest/autorun"\nTEXT = 'require "minitest/autorun"'\ndef start = require("minitest/autorun")\n))
  end

  def test_files_that_require_each_other_end_the_search
    refute starts?(%(require_relative "a_test"\n))
  end
end
