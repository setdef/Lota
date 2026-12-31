# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "stringio"

# Keeps what each test's code writes to $stderr, such as a download's
# announcement, out of the test run's output.
module QuietStderr
  def before_setup
    @real_stderr = $stderr
    $stderr = StringIO.new
    super
  end

  def after_teardown
    super
  ensure
    $stderr = @real_stderr
  end
end
