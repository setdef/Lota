# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "rake_file"
require_relative "../../tasks/ios_build"
require_relative "../../tasks/phone_notices"

# The tasks of tasks/ios.rake, with what they build stood in for.
class IosTasksTest < Minitest::Test
  include TreeHelper
  include RakeFile

  rake_file "tasks/ios.rake"

  # Runs the block while SDL3's build notes its calls, and raises +failure+
  # as it builds.
  def building(failure: nil, &)
    calls = @calls = []
    replacing(IOS_BUILD, :fetch, -> { calls << :fetch }) do
      replacing(IOS_BUILD, :build, -> { failure ? raise(failure) : calls << :build }, &)
    end
  end

  def test_sdl3_fetches_the_source_and_then_builds_it
    building { run_task("ios:sdl3") }

    assert_equal %i[fetch build], @calls
  end

  def test_sdl3_says_why_it_could_not_build
    [IosBuild::Failure, SourceArchive::Failure].each do |failure|
      building(failure: failure.new("why")) { assert_equal "❌ why\n", abort_of("ios:sdl3") }
    end
  end

  # Runs the block with notices that note their calls, and raise +failure+
  # as they fetch.
  def noticing(failure: nil, &)
    calls = @calls = []
    notices = Object.new
    notices.define_singleton_method(:fetch) { failure ? raise(failure) : calls << :fetch }
    notices.define_singleton_method(:write) { |project| calls << project; "the/notices" }
    replacing(Licensing, :load, -> (path) { "the record at #{path}" }) do
      replacing(PhoneNotices, :new, -> (**asked) { calls << asked; notices }, &)
    end
  end

  def test_notices_fetches_the_sources_and_writes_into_the_project
    in_tree do |project|
      noticing do
        out, = run_task("ios:notices", project)

        assert_equal "✅ Wrote the/notices\n", out
      end

      assert_equal [{ licensing: "the record at ext/lota/licenses.rb", phone: "iOS", root: "." }, :fetch, project], @calls
    end
  end

  def test_notices_needs_a_projects_folder
    assert_equal "❌ Name the phone project: rake ios:notices[PROJECT]\n", abort_of("ios:notices")
    assert_equal "❌ no/such is not a folder\n", abort_of("ios:notices", "no/such")
  end

  def test_notices_says_why_it_could_not_write_them
    in_tree do |project|
      [Licensing::Invalid, Licensing::Unrecorded, SourceArchive::Failure].each do |failure|
        noticing(failure: failure.new("why")) { assert_equal "❌ why\n", abort_of("ios:notices", project) }
      end
    end
  end
end
