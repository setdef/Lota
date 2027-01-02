# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "rake_file"
require_relative "../test_helper"

# The tasks of tasks/steep.rake, with the commands they run recorded.
class SteepTasksTest < Minitest::Test
  include RakeFile

  rake_file "tasks/steep.rake"

  def test_steep_checks_the_code_and_the_public_signatures
    assert_equal %w[steep:check rbs:public], application["steep"].prerequisites
    run_task("steep:check")
    run_task("rbs:public")

    assert_equal [["bundle exec steep check"], ["bundle exec rbs -r lota validate"]], commands
  end

  def test_parity_compares_the_signatures_with_lota_as_it_loads
    run_task("rbs:parity:built")
    fiddle, script, *options = commands.fetch(0)

    assert_equal "-rfiddle", fiddle
    assert_equal File.expand_path("../../tasks/rbs_parity.rb", __dir__), script
    assert_equal %w[--sig sig --lib lib --native Lota::Native --supplied Lota::_Callbacks --sides Lota], options
  end

  def test_parity_builds_what_it_loads_first
    assert_equal %w[compile rbs:parity:built], application["rbs:parity"].prerequisites
  end
end
