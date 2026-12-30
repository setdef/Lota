# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/cpp_gates"

# Which sources the gates for Lota's C++ check, and what they make of what
# clang-format or clang-tidy found.
class CppResultTest < Minitest::Test
  def test_the_sources_a_push_changes_are_those_among_its_paths
    root = File.expand_path("/lota")
    sources = %w[ext/a.cpp ext/b.cpp].map { |path| File.join(root, path) }

    assert_equal [sources.first], CppGates.among(sources, %w[README.md ext/a.cpp ext/b.hpp ext/gone.cpp], root:)
  end

  def test_a_gate_with_no_problem_says_how_many_files_it_checked
    out, = capture_io { CppGates::Result.new(checked: 3, problems: []).conclude("cpp:tidy") }

    assert_equal "✅ cpp:tidy: 3 files, no problems\n", out
  end

  def test_a_gate_with_problems_aborts_with_them_and_what_puts_them_right
    result = CppGates::Result.new(checked: 3, problems: ["a.cpp:1: error", "b.cpp:2: error"])
    _, err = capture_io { assert_raises(SystemExit) { result.conclude("cpp:format", hint: "run the fix") } }

    assert_equal "❌ cpp:format failed:\na.cpp:1: error\nb.cpp:2: error\nrun the fix\n", err
  end
end
