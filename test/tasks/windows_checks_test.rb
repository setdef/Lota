# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "pe_image"
require_relative "../coverage_recorder"

# .github/windows_checks.rb as the Windows jobs run it: a program, in a Ruby
# without the bundle. The checks that it can run on every system show here
# how it ends; test/tasks/windows_checks/ has what each check judges.
class WindowsChecksTest < Minitest::Test
  include TreeHelper
  include PEImage

  SCRIPT = File.join(ROOT, ".github/windows_checks.rb")

  # What Bundler gives a child, unset.
  UNBUNDLED = %w[BUNDLE_GEMFILE BUNDLE_BIN_PATH BUNDLER_SETUP BUNDLER_VERSION GEM_HOME GEM_PATH RUBYLIB]
    .to_h { |name| [name, nil] }.freeze

  # What the program prints, given +arguments+, and its exit status.
  def run_script(*)
    environment = UNBUNDLED.merge("RUBYOPT" => CoverageRecorder.rubyopt(nil))
    output, status = Open3.capture2e(environment, RbConfig.ruby, SCRIPT, *, chdir: ROOT)
    [output, status.exitstatus]
  end

  def test_a_check_that_passes_ends_with_0_and_one_that_fails_with_1_and_the_reason
    in_tree do |root|
      File.binwrite(write(root, "mesa/opengl32.dll"), image)
      FileUtils.mkdir_p(File.join(root, "app"))
      output, status = run_script("mesa", "#{root}/mesa", "#{root}/app")
      assert_equal 1, status, output
      assert output.end_with?("mesa/libgallium_wgl.dll is missing\n"), output

      File.binwrite(write(root, "mesa/libgallium_wgl.dll"), image)
      output, status = run_script("mesa", "#{root}/mesa", "#{root}/app")
      assert_equal 0, status, output
      assert_path_exists File.join(root, "app/libgallium_wgl.dll")
    end
  end

  # The task that delivers the gem asks for one, having loaded without the
  # bundle all that it needs.
  def test_the_rake_tasks_load_and_run_without_the_bundle
    output, status = run_script("deliver")

    assert_equal 1, status, output
    assert output.end_with?("no precompiled gem given for lota\n"), output
  end
end
