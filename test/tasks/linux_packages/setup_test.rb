# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../tree_helper"
require_relative "../../../tasks/linux_packages/setup"
require "socket"
require "stringio"

# Setup chooses between the packages a computer has and the unpacked ones.
class LinuxPackagesSetupTest < Minitest::Test
  include TreeHelper

  Missing = Struct.new(:names) do
    def missing(_list) = names
    def advice(missing) = "install #{missing.join(' ')}"
  end

  # Unpacked packages, and links that record what they were told.
  class Recorder
    attr_reader :calls

    def initialize = @calls = []
    def root = "/cache/jammy"

    def unpack
      @calls << :unpack
      root
    end

    def make(root) = @calls << [:make, root]
    def remove = @calls << :remove
  end

  # What Setup asked for on a computer that lacks +missing+, and said.
  def set_up(missing, cpu: "x86_64")
    recorder = Recorder.new
    out = StringIO.new
    LinuxPackages::Setup.new(computer: Missing.new(missing), packages: recorder, links: recorder, cpu:, out:).run
    [recorder.calls, out.string]
  end

  def test_a_computer_with_every_package_uses_them
    assert_equal [[:remove], ""], set_up([])
  end

  def test_a_computer_without_some_uses_the_unpacked_ones_and_says_how_not_to
    calls, said = set_up(%w[xvfb openbox])

    assert_equal [:unpack, [:make, "/cache/jammy"]], calls
    assert_includes said, "/cache/jammy"
    assert_includes said, "install xvfb openbox"
  end

  def test_another_processor_has_none_pinned_so_setup_stops_with_the_command
    error = assert_raises(LinuxPackages::Failure) { set_up(%w[xvfb], cpu: "aarch64") }

    assert_includes error.message, "install xvfb"
  end

  def test_the_cache_follows_xdg_cache_home_or_falls_back_to_the_homes_cache
    assert_equal "/x/lota/packages", LinuxPackages::Setup.cache({ "XDG_CACHE_HOME" => "/x" }, home: "/h")
    assert_equal "/h/.cache/lota/packages", LinuxPackages::Setup.cache({ "XDG_CACHE_HOME" => "relative" }, home: "/h")
  end

  # A server on this machine that answers one request with 404, and its port.
  def serve_nothing
    server = TCPServer.new("127.0.0.1", 0)
    Thread.new do
      client = server.accept
      while (line = client.gets) && line != "\r\n"; end
      client.write("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
      client.close
    rescue IOError
      nil
    end
    yield server.addr[1]
  ensure
    server.close
  end

  # As bin/setup runs it, in a checkout whose lock pins a package nobody has.
  def test_run_as_a_program_it_ends_with_what_went_wrong
    serve_nothing do |port|
      output, status = run_program("http://127.0.0.1:#{port}/")

      refute_predicate status, :success?
      assert_match(/^❌ /, output)
    end
  end

  private def run_program(archive)
    in_tree do |dir|
      write(dir, LinuxPackages::LOCK, "#{archive}\n#{'0' * 64}  pool/x.deb\n")
      %w[dpkg-query apt-packages].each { |name| File.chmod(0o755, write(dir, "bin/#{name}", "#!/bin/sh\necho xvfb\n")) }
      environment = { "PATH" => "#{dir}/bin:#{ENV.fetch('PATH')}", "XDG_CACHE_HOME" => "#{dir}/cache" }
      Open3.capture2e(environment, RbConfig.ruby, File.join(ROOT, "tasks/linux_packages/setup.rb"), chdir: dir)
    end
  end
end
