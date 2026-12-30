# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native/native_helper"

# Runs some of a class's tests, with their setup and teardown, each in a
# process that runs no other. It's for a test that changes what LÖVE has no
# way to change back, which fails anywhere else (LeftState). Prepend it to
# the class, with the names of the tests and the file that defines them:
#
#   WindowTest.prepend(OwnProcess.of(__FILE__, :test_get_icon, :test_set_icon))
module OwnProcess
  include NativeHelper

  PASSED = /^1 runs, \d+ assertions, 0 failures, 0 errors, 0 skips$/

  def self.of(file, *tests)
    Module.new do
      include OwnProcess

      define_method(:run) do
        next super() if ENV.key?(LeftState::ALONE) || !tests.include?(name.to_sym)

        run_in_its_own_process(file)
      end
    end
  end

  private def run_in_its_own_process(file)
    time_it { capture_exceptions { assert_passes_alone(file) } }
    Minitest::Result.from(self)
  end

  private def assert_passes_alone(file)
    output, status = ruby_of_its_own(*bundler, "-r", File.join(__dir__, "test_helper.rb"), file,
      "--name", "#{self.class}##{name}", environment: { LeftState::ALONE => "1" })

    assert_predicate status, :success?, output
    assert_match PASSED, output
  end
end
