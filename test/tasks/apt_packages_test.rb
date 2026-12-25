# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"

# The Ubuntu packages Lota's Linux build needs are listed once, in tasks/apt,
# and bin/setup and the CI workflow both install from those lists.
class AptPackagesTest < Minitest::Test
  include TreeHelper

  SCRIPT = File.join(ROOT, "bin/apt-packages")
  WORKFLOW = File.read(File.join(ROOT, ".github/workflows/ci.yml"))

  def test_every_list_holds_only_package_names
    Dir[File.join(ROOT, "tasks/apt/*.txt")].each do |file|
      name = File.basename(file, ".txt")
      packages, status = Open3.capture2(SCRIPT, "list", name)

      assert_predicate status, :success?
      refute_empty packages.lines, name
      packages.each_line { |line| assert_match(/\A[a-z0-9][a-z0-9+.-]+\n\z/, line, name) }
    end
  end

  def test_a_comment_is_not_a_package
    packages, = Open3.capture2(SCRIPT, "list", "runner")

    assert_equal %w[libfuse2 libstdc++-12-dev], packages.split
  end

  def test_lists_are_joined_without_repeats
    packages, = Open3.capture2(SCRIPT, "list", "build", "display")

    assert_equal packages.split.uniq, packages.split
    assert_includes packages.split, "libgl1"
    assert_includes packages.split, "libasound2-dev"
  end

  # The Gemfile's fiddle compiles an extension as bundle install installs it.
  def test_the_build_list_has_the_headers_fiddle_compiles_against
    packages, = Open3.capture2(SCRIPT, "list", "build")

    assert_includes packages.split, "libffi-dev"
  end

  def test_an_unknown_list_fails
    _, error, status = Open3.capture3(SCRIPT, "list", "nope")

    refute_predicate status, :success?
    assert_match(/no list/, error)
  end

  def test_missing_reports_what_dpkg_query_does_not_find_installed
    in_tree do |dir|
      write(dir, "bin/dpkg-query", <<~SH)
        #!/bin/sh
        for last; do :; done
        [ "$last" = libgl1 ] && { printf installed; exit 0; }
        [ "$last" = xvfb ] && { printf config-files; exit 0; }
        exit 1
      SH
      File.chmod(0o755, File.join(dir, "bin/dpkg-query"))
      missing, status = Open3.capture2({ "PATH" => "#{dir}/bin:#{ENV.fetch('PATH')}" }, SCRIPT, "missing", "display")

      assert_predicate status, :success?
      assert_equal %w[libegl1 libgl1-mesa-dri openbox xvfb], missing.split
    end
  end

  def test_missing_reports_nothing_when_all_are_installed
    in_tree do |dir|
      write(dir, "bin/dpkg-query", "#!/bin/sh\nprintf installed\n")
      File.chmod(0o755, File.join(dir, "bin/dpkg-query"))
      missing, = Open3.capture2({ "PATH" => "#{dir}/bin:#{ENV.fetch('PATH')}" }, SCRIPT, "missing", "build", "runner")

      assert_empty missing
    end
  end

  # Runs bin/apt-packages lock in a tree with a list, and an apt that would
  # install zlib1g and xvfb and knows +records+ of them, and answers the lock
  # it wrote, or nil, with what it printed.
  def lock(records)
    in_tree do |dir|
      write(dir, "tasks/apt/display.txt", "# SPDX-Sample: its header\n#\n# What it is.\nxvfb\n")
      write(dir, "bin/apt-get", <<~SH)
        #!/bin/sh
        [ "$1" = update ] || printf 'Inst zlib1g (1:1.2 Ubuntu:22.04/jammy [amd64])\\nInst xvfb (2:21 Ubuntu:22.04/jammy [amd64])\\nConf xvfb\\n'
      SH
      write(dir, "bin/apt-cache", "#!/bin/sh\n[ \"$*\" = 'show --no-all-versions zlib1g=1:1.2 xvfb=2:21' ] && cat <<'END'\n#{records}END\n")
      write(dir, "bin/apt-packages", File.read(SCRIPT))
      FileUtils.chmod(0o755, Dir[File.join(dir, "bin/*")])
      output, = Open3.capture2e({ "PATH" => "#{dir}/bin:#{ENV.fetch('PATH')}" }, "#{dir}/bin/apt-packages", "lock",
        "20261220T000000Z", "display")
      written = File.join(dir, "tasks/apt/jammy.lock")
      [(File.read(written) if File.exist?(written)), output]
    end
  end

  def test_the_lock_has_the_sha256_sizes_and_path_of_every_package_apt_would_install
    written, = lock(<<~RECORDS)
      Package: zlib1g
      Installed-Size: 164
      Filename: pool/main/z/zlib1g_1.2_amd64.deb
      Size: 58000
      SHA256: #{'b' * 64}

      Package: xvfb
      Installed-Size: 2
      Filename: pool/universe/x/xvfb_21_amd64.deb
      Size: 900
      SHA256: #{'a' * 64}

    RECORDS

    assert_equal <<~LOCK, written
      # SPDX-Sample: its header
      #
      # Written by bin/apt-packages lock 20261220T000000Z display. Don't edit it.
      # Each package's SHA-256, its size and its size unpacked in bytes, and its path in:
      https://snapshot.ubuntu.com/ubuntu/20261220T000000Z/
      #{'b' * 64} 58000 167936 pool/main/z/zlib1g_1.2_amd64.deb
      #{'a' * 64} 900 2048 pool/universe/x/xvfb_21_amd64.deb
    LOCK
  end

  def test_no_lock_is_written_when_a_packages_sha256_is_unknown
    written, output = lock("Package: xvfb\nFilename: pool/universe/x/xvfb_21_amd64.deb\n\n")

    assert_nil written
    assert_includes output, "no SHA-256 for some of the packages"
  end

  def test_ci_installs_only_from_the_lists
    installs = WORKFLOW.lines.grep(/apt-get install/)

    refute_empty installs
    installs.each { |line| assert_match(%r{bin/apt-packages list [a-z ]+ \| xargs sudo apt-get install}, line) }
    lists = WORKFLOW.scan(%r{bin/apt-packages list ([a-z ]+) \|}).flatten.flat_map(&:split).uniq

    assert_equal %w[build runner display].sort, lists.sort
  end

  def test_setup_leaves_missing_packages_to_linux_packages_and_never_runs_sudo
    setup = File.read(File.join(ROOT, "bin/setup"))

    assert_includes setup, "LinuxPackages::Setup.start"
    refute_match(/^\s*sudo /, setup)
  end
end
