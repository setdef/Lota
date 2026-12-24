# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/ruby_header"
require "tmpdir"

# RubyHeader says how a Ruby file with an SPDX header begins.
class RubyHeaderTest < Minitest::Test
  # REUSE-IgnoreStart
  SPDX = "# SPDX-FileCopyrightText: 2026 A\n# SPDX-License-Identifier: MIT\n"
  # REUSE-IgnoreEnd
  NORMAL = "# frozen_string_literal: true\n\n#--\n#{SPDX}#++\n\nA = 1\n".freeze

  def test_a_header_outside_the_markers_is_put_between_them
    assert_equal NORMAL, RubyHeader.normalize("# frozen_string_literal: true\n\n#{SPDX}\nA = 1\n")
    assert_equal NORMAL, RubyHeader.normalize("#{SPDX}# frozen_string_literal: true\n\nA = 1\n")
  end

  def test_a_file_already_written_that_way_stays_as_it_is
    assert_equal NORMAL, RubyHeader.normalize(NORMAL)
  end

  def test_a_file_with_no_header_stays_as_it_is
    assert_equal "A = 1\n", RubyHeader.normalize("A = 1\n")
  end

  def test_it_reports_each_file_the_task_would_rewrite_and_the_command_that_does
    Dir.mktmpdir("lota-header") do |root|
      File.binwrite(File.join(root, "stray.rb"), "# frozen_string_literal: true\n\n#{SPDX}\nA = 1\n")
      File.binwrite(File.join(root, "kept.rb"), NORMAL)
      File.binwrite(File.join(root, "notes.md"), SPDX)

      expected = "stray.rb: its header is not between #-- and #++ as rake reuse:normalize_ruby writes it; run " \
        "bundle exec rake reuse:normalize_ruby"

      assert_equal [expected], RubyHeader.problems(root, %w[stray.rb kept.rb notes.md gone.rb])
    end
  end

  def test_it_covers_lotas_ruby_files_but_no_one_elses_nor_scratch
    %w[a.rb tasks/lint.rake lota.gemspec test/tasks/a_test.rb].each { |path| assert RubyHeader.covers?(path), path }
    %w[vendor/goodcop/a.rb test/fixtures/a.rb tmp/a.rb .github/a.rb README.md sig/a.rbs].each do |path|
      refute RubyHeader.covers?(path), path
    end
  end

  def test_a_header_with_no_magic_comment_gets_none
    assert_equal "#--\n#{SPDX}#++\n\nA = 1\n", RubyHeader.normalize("#{SPDX}\nA = 1\n")
  end
end
