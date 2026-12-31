# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require "open3"
require "rbconfig"
require "tmpdir"

# tasks/rbs_parity.rb run as a program, as rake rbs:parity runs it.
# test/tasks/rbs_parity_test.rb checks what it does.
class RbsParityScriptTest < Minitest::Test
  SCRIPT = File.expand_path("../../tasks/rbs_parity.rb", __dir__)

  def test_the_script_exits_with_the_checks_status
    Dir.mktmpdir do |root|
      File.write(File.join(root, "example.rb"), "module RbsParityScript\n  def self.run = 1\nend\n")

      _out, err, status = Open3.capture3(RbConfig.ruby, SCRIPT, "--lib", root)

      assert_equal 1, status.exitstatus
      assert_includes err, "RbsParityScript.run: public in lib/ but has no signature"
    end
  end
end
