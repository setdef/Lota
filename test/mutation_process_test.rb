# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require_relative "mutation_process"

# MutationProcess keeps the processes of rake mutation apart.
class MutationProcessTest < Minitest::Test
  def in_home
    Dir.mktmpdir { |home| yield home, { "LOTA_TEST_HOME" => home, "LOTA_GATE_DISPLAYS" => ":300 :301" } }
  end

  def test_each_number_has_a_home_a_display_and_a_lock_that_no_other_has
    in_home do |home, env|
      %w[:300 :301].each_with_index do |display, number|
        own = File.join(home, "mutation-#{number}")

        assert_equal [own, { "DISPLAY" => display, "DESKTOP_INPUT_LOCK" => File.join(own, "desktop-input.lock") }],
          MutationProcess.environment(number.to_s, env:)
      end
    end
  end

  def test_a_process_finds_nothing_that_the_one_before_it_with_its_number_saved
    in_home do |_home, env|
      first, = MutationProcess.environment("0", env:)
      File.write(File.join(first, "save.txt"), "saved")
      second, = MutationProcess.environment("0", env:)

      assert_equal first, second
      assert_empty Dir.children(second)
    end
  end

  def test_with_no_displays_a_process_keeps_the_desktops
    in_home do |_home, env|
      assert_equal({}, MutationProcess.environment("0", env: env.except("LOTA_GATE_DISPLAYS")).last)
    end
  end

  # A name that no test has any more leaves nothing out, and neither does a
  # name without the modules that its class is in.
  def test_each_test_left_out_exists
    tests = Dir[File.expand_path("**/*_test.rb", __dir__)].map { |path| File.read(path) }
    missing = MutationProcess::LEAVES_OUT.keys.reject do |name|
      type, test = name.split("#")
      tests.any? { |text| defines?(text, type) && text.include?("def #{test}\n") }
    end

    assert_empty missing
  end

  # Whether +text+ defines the class named +type+ in full, which RuboCop
  # indents by two spaces for each module around it.
  private def defines?(text, type)
    *modules, last = type.split("::")
    modules.all? { |around| text.include?("module #{around}\n") } && text.match?(/^#{'  ' * modules.size}class #{last} </)
  end
end
