# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../tree_helper"
require "open3"
require "rbconfig"

# Coverage counts no code that a program evaluates from a String, so the
# generator's lists count only where they are loaded as files.
class BindingListCoverageTest < Minitest::Test
  include TreeHelper

  # Loads both lists in a Ruby that counts coverage of its own, and prints
  # how many times the lines of each ran.
  PROGRAM = <<~RUBY
    require "coverage"
    Coverage.start(lines: true)
    require "./tasks/bindings/binding_list"
    Bindings::BindingList.load("ext/lota/bindings.rb")
    Bindings::BindingExceptions.load("binding_exceptions.rb")
    counted = Coverage.peek_result
    %w[ext/lota/bindings.rb binding_exceptions.rb].each do |path|
      _file, found = counted.find { |file, _| file.end_with?("/" + path) }
      puts "\#{path} \#{found ? found.fetch(:lines).compact.sum.positive? : false}"
    end
  RUBY

  def test_the_lines_of_each_list_are_counted
    environment = { "RUBYOPT" => nil, CoverageRecorder::FOLDER => nil }

    output, status = Open3.capture2e(environment, RbConfig.ruby, "-e", PROGRAM, chdir: ROOT)

    assert status.success?, output
    assert_equal "ext/lota/bindings.rb true\nbinding_exceptions.rb true\n", output
  end
end
