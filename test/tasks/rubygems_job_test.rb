# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require "yaml"

# Every release's gems reach RubyGems.org by themselves, with no key that
# anybody stores (doc/contributors/releasing.md, "RubyGems.org").
class RubyGemsJobTest < Minitest::Test
  include TreeHelper

  JOBS = YAML.safe_load_file(File.join(ROOT, ".github/workflows/ci.yml")).fetch("jobs")

  # Cutter's workflow of the release that the release job calls, for the
  # workflow named +name+.
  def cutter(name) = JOBS.fetch("release").fetch("uses").sub("release.yml", name)

  def test_each_published_release_is_pushed_from_its_artifact
    job = JOBS.fetch("rubygems")

    assert_equal ["release", "needs.release.outputs.published == 'true'", cutter("rubygems.yml")], job.values_at("needs", "if", "uses")
    inputs = {
      "releases" => "${{ needs.release.outputs.releases }}",
      "artifact" => JOBS.dig("release", "with", "artifact"),
      "environment" => "rubygems",
    }

    assert_equal inputs, job.fetch("with")
  end

  def test_rubygems_org_trusts_the_job_itself
    job = JOBS.fetch("rubygems")

    assert_equal({ "contents" => "read", "id-token" => "write", "issues" => "write" }, job.fetch("permissions"))
    refute_includes job.keys, "secrets"
  end
end
