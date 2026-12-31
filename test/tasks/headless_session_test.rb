# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/headless"
require "stringio"

# What a Headless::Session starts, says, and ends, given what the computer
# answers. A stand-in answers for the computer, so these run on every
# system; headless_test.rb starts real X servers on Linux.
class HeadlessSessionTest < Minitest::Test
  Status = Struct.new(:exitstatus, :termsig)

  RENDERER = "OpenGL renderer string: AMD Radeon 890M (radeonsi)\n"
  VULKAN = "GPU0:\n\tdeviceName         = AMD Radeon 890M (RADV GFX1150)\n"

  # What stands in for a Headless::Computer: an X server says its number
  # once it is spawned, weston makes its socket and logs where it renders,
  # and each program spawned has a pid of its own.
  class Computer
    attr_accessor :tools, :held, :refused, :silent, :sockets, :device, :log, :answers, :bwrap_runs, :directories,
      :child_status, :signals, :spawn_error, :stuck, :gone
    attr_reader :spawned, :killed, :reaped, :handlers, :paused, :ended_before_xvfb

    def initialize
      @tools = %w[Xvfb openbox dbus-daemon]
      @held, @refused, @silent, @sockets, @directories, @signals, @stuck, @gone = [], [], [], [], [], [], [], []
      @device = true
      @log = "Using rendering device: /dev/dri/renderD128\n"
      @answers = { "glxinfo" => [RENDERER, 0], "vulkaninfo" => [VULKAN, 0] }
      @bwrap_runs = true
      @child_status = Status.new(0, nil)
      @spawned, @killed, @reaped, @handlers, @paused = [], [], [], {}, []
    end

    def spawn(environment, *command, **options)
      command = command.drop(3) if command.first == "setpriv"
      raise spawn_error, command.first if spawn_error && command.first == "weston"

      pid = @spawned.size + 100
      @spawned << { pid:, environment:, command:, options: }
      @ended_before_xvfb ||= @killed.map(&:last) if command.first == "Xvfb"
      case command.first
      when "Xvfb", "Xwayland" then announce(command, options)
      when "weston" then start_weston(environment, command)
      when "dbus-daemon" then @sockets << command.last.delete_prefix("--address=unix:path=")
      end
      pid
    end

    def status(_pid)
      signals.each { |signal| handlers.fetch(signal).call }
      child_status
    end

    def reap(pid)
      raise Errno::ECHILD if gone.include?(pid)

      @reaped << pid
    end

    def kill(signal, pid)
      raise Errno::ESRCH if signals.include?(signal) && gone.include?(pid)

      @killed << [signal, pid]
    end

    def trap(signal, handler = nil, &block)
      previous = handlers[signal]
      handlers[signal] = handler || block
      previous
    end

    def capture(_environment, *command)
      output, exitstatus = answers.fetch(command[2])
      raise output if output.is_a?(Class)

      [output, Status.new(exitstatus, nil)]
    end

    def runs?(*) = bwrap_runs
    def held?(number) = held.include?(number)
    def socket?(path) = sockets.include?(path) || sockets.include?(File.basename(path))
    def directory?(path) = directories.include?(path)
    def device?(_path) = device
    def which(_env, tool) = ("/bin/#{tool}" if tools.include?(tool))
    def pause(seconds) = @paused << seconds

    # A block that would still run after its time, as +stuck+ says of the
    # next of each.
    def within(seconds)
      raise Timeout::Error if stuck.delete_at(stuck.index(seconds) || stuck.size)

      yield
    end

    def commands(program) = @spawned.select { |process| process[:command].first == program }

    private def announce(command, options)
      number = command[command.index("-displayfd") - 1].delete_prefix(":").to_i
      options.fetch(3).puts(number) unless refused.include?(number)
    end

    private def start_weston(environment, command)
      File.write(command.grep(/\A--log=/).first.delete_prefix("--log="), log)
      name = command.grep(/\A--socket=/).first.delete_prefix("--socket=")
      @sockets << File.join(environment.fetch("XDG_RUNTIME_DIR"), name) unless silent.include?(name)
    end
  end

  def setup
    @computer = Computer.new
    @out = StringIO.new
  end

  def run_session(env = {}, **) = Headless::Session.new(env:, root: "/checkout", out: @out, computer: @computer, **).run(%w[rake default])

  def said = @out.string.lines(chomp: true)

  # The command the session ran in its displays, as it was spawned.
  def child = @computer.spawned.find { |process| process[:options][:pgroup] }

  def test_it_starts_an_x_server_and_a_window_manager_for_each_display_and_runs_the_command_in_them
    assert_equal 0, run_session

    servers = @computer.commands("Xvfb").map { |process| process[:command] }
    assert_equal %w[:300 :301 :302 :303], servers.map { |command| command[command.index("-displayfd") - 1] }
    assert_equal ["-screen", "0", "1280x1024x24", "-nolisten", "tcp"], servers.first[1, 5]
    assert_equal %w[:300 :301 :302 :303], @computer.commands("openbox").map { |process| process[:environment]["DISPLAY"] }
    assert_equal %w[rake default], child[:command]
    assert_equal ":300 :301 :302 :303", child[:environment].fetch("LOTA_GATE_DISPLAYS")
    assert_equal "off", child[:environment].fetch("LOTA_GATE_GPU")
    assert_equal "/checkout", child[:options].fetch(:chdir)
    assert_equal "headless: displays :300 :301 :302 :303 (GPU: off)\n" \
      "headless: bwrap is not installed; Vulkan's drivers stay visible\n" \
      "headless: running: rake default\n", @out.string
    assert_equal [1], @computer.paused
  end

  def test_it_ends_every_program_it_started_and_removes_its_folder
    run_session

    started = @computer.spawned.reject { |process| process.equal?(child) }.map { |process| process[:pid] }
    assert_equal started.map { |pid| ["TERM", pid] }, @computer.killed
    assert_equal started, @computer.reaped
    refute_path_exists File.dirname(child[:environment].fetch("DESKTOP_INPUT_LOCK"))
  end

  def test_each_program_is_ended_with_the_session_where_setpriv_can_tie_it
    commands = []
    @computer.tools += ["setpriv"]
    @computer.define_singleton_method(:spawn) do |environment, *command, **options|
      commands << command
      super(environment, *command, **options)
    end

    run_session({}, count: 1)

    assert_equal %w[setpriv --pdeathsig TERM Xvfb], commands.first.first(4)
  end

  def test_a_program_that_does_not_end_is_killed_and_one_already_gone_is_left
    @computer.stuck = [5]
    @computer.gone = [101]

    run_session({}, count: 1)

    assert_includes @computer.killed, ["KILL", 100]
    assert_equal [100, 102], @computer.reaped
  end

  def test_it_exits_as_the_command_did_and_as_a_shell_does_when_a_signal_ended_it
    @computer.child_status = Status.new(7, nil)
    assert_equal 7, run_session({}, count: 1)

    @computer.child_status = Status.new(nil, 15)
    assert_equal 143, run_session({}, count: 1)
  end

  # A signal the session gets goes to the command, whose end the session
  # waits for, and the session's own handlers come back after.
  def test_it_passes_each_signal_on_to_the_command
    before = -> { :before }
    @computer.handlers["INT"] = before
    @computer.signals = %w[INT TERM]

    run_session({}, count: 1)

    assert_includes @computer.killed, ["INT", child[:pid]]
    assert_includes @computer.killed, ["TERM", child[:pid]]
    assert_same before, @computer.handlers["INT"]
  end

  def test_a_signal_to_a_command_that_has_ended_goes_nowhere
    @computer.signals = %w[HUP]
    @computer.gone = [103]

    assert_equal 0, run_session({}, count: 1)
    refute(@computer.killed.any? { |signal, _| signal == "HUP" })
  end

  def test_it_refuses_a_computer_without_an_x_server_and_a_window_manager
    @computer.tools = []

    error = assert_raises(Headless::Failure) { run_session }

    assert_equal "Xvfb and openbox must be installed to open windows with no desktop " \
      "(run bin/setup, which finds or unpacks them)", error.message
    assert_empty @computer.spawned
  end

  # A number a server holds is skipped, as is one whose server says nothing,
  # as it does when another takes the number first, or takes too long.
  def test_it_takes_the_next_display_when_one_is_held_or_its_server_does_not_start
    @computer.held = [300]
    @computer.refused = [302]
    @computer.stuck = [Headless::Session::READY]

    run_session({}, count: 1)

    assert_equal ":303", child[:environment].fetch("DISPLAY")
    slow = @computer.commands("Xvfb").first
    assert_includes @computer.killed, ["TERM", slow[:pid]]
  end

  def test_it_starts_a_session_bus_where_none_is_given
    run_session({}, count: 1)

    runtime = child[:environment].fetch("XDG_RUNTIME_DIR")
    assert_equal "unix:path=#{File.join(runtime, 'bus')}", child[:environment].fetch("DBUS_SESSION_BUS_ADDRESS")
    assert_equal 1, @computer.commands("dbus-daemon").size
  end

  def test_it_keeps_the_runtime_folder_and_bus_it_is_given
    run_session({ "XDG_RUNTIME_DIR" => Dir.pwd }, count: 1)

    assert_empty @computer.commands("dbus-daemon")
    refute child[:environment].key?("DBUS_SESSION_BUS_ADDRESS")
  end

  def test_without_a_dbus_daemon_it_gives_a_runtime_folder_and_says_there_is_no_bus
    @computer.tools -= ["dbus-daemon"]

    run_session({}, count: 1)

    assert child[:environment].key?("XDG_RUNTIME_DIR")
    refute child[:environment].key?("DBUS_SESSION_BUS_ADDRESS")
    assert_includes said, "headless: dbus-daemon is not installed; no session bus"
  end

  def test_a_session_bus_that_makes_no_socket_fails
    @computer.define_singleton_method(:socket?) { |_| false }

    error = assert_raises(Headless::Failure) { run_session({}, count: 1) }

    assert_equal "the session bus did not start", error.message
    assert_equal [0.1] * 50, @computer.paused
  end

  def test_it_hides_vulkans_drivers_from_the_command_with_a_bwrap_that_runs
    @computer.tools += ["bwrap"]
    @computer.directories = [Headless::ICDS.first]

    run_session({}, count: 1)

    assert_equal "/bin/bwrap", child[:command].first
    assert_equal %w[rake default], child[:command].last(2)
    assert_includes child[:command], Headless::ICDS.first
    refute_includes child[:command], Headless::ICDS.last
  end

  def test_a_bwrap_that_cannot_run_is_left_out
    @computer.tools += ["bwrap"]
    @computer.directories = Headless::ICDS
    @computer.bwrap_runs = false

    run_session({}, count: 1)

    assert_equal %w[rake default], child[:command]
    assert_includes said, "headless: bwrap cannot run here; Vulkan's drivers stay visible"
  end

  def gpu_tools = @computer.tools += %w[weston Xwayland glxinfo]

  def test_opengl_gives_each_display_a_weston_on_the_gpu_and_an_xwayland_in_it
    gpu_tools

    run_session({ "LOTA_GATE_GPU" => "opengl" }, count: 2)

    westons = @computer.commands("weston")
    assert_equal %w[--socket=w0 --socket=w1], westons.map { |process| process[:command].grep(/--socket/).first }
    assert_includes westons.first[:command], "--renderer=gl"
    servers = @computer.commands("Xwayland")
    assert_equal Headless.xwayland, servers.first[:command].first(Headless.xwayland.size)
    assert_equal westons.map { |process| File.join(process[:environment].fetch("XDG_RUNTIME_DIR"), "w") },
      servers.map { |process| process[:environment].fetch("WAYLAND_DISPLAY").chop }
    assert_empty @computer.commands("Xvfb")
    assert_equal "opengl", child[:environment].fetch("LOTA_GATE_GPU")
    assert_includes said, "headless: GPU displays; OpenGL: AMD Radeon 890M (radeonsi)"
  end

  def test_vulkan_keeps_vulkan_when_the_gpu_has_it
    gpu_tools
    @computer.tools += ["bwrap"]
    @computer.directories = Headless::ICDS

    run_session({ "LOTA_GATE_GPU" => "vulkan" }, count: 1)

    assert_equal "vulkan", child[:environment].fetch("LOTA_GATE_GPU")
    assert_equal %w[rake default], child[:command]
    assert_includes said, "headless: Vulkan: AMD Radeon 890M (RADV GFX1150)"
  end

  def test_vulkan_falls_back_to_opengl_on_a_gpu_without_it
    gpu_tools
    @computer.answers["vulkaninfo"] = ["", 1]

    run_session({ "LOTA_GATE_GPU" => "vulkan" }, count: 1)

    assert_equal "opengl", child[:environment].fetch("LOTA_GATE_GPU")
    assert_includes said, "headless: no Vulkan GPU; hiding Vulkan, as for opengl"
  end

  # Each reason a computer can give for no GPU displays, after which the
  # session ends what it had started for them, and then draws with Xvfb.
  def assert_falls_back(why, mode: "opengl")
    run_session({ "LOTA_GATE_GPU" => mode }, count: 1)

    assert_includes @out.string, "headless: GPU displays unavailable (#{why}); falling back to Xvfb and llvmpipe\n"
    assert_equal "off", child[:environment].fetch("LOTA_GATE_GPU")
    assert_equal 1, @computer.commands("Xvfb").size
    @computer.commands("weston").each { |process| assert_includes @computer.ended_before_xvfb, process[:pid] }
  end

  def test_a_computer_without_access_to_the_render_node_falls_back
    gpu_tools
    @computer.device = false

    assert_falls_back "no access to /dev/dri/renderD128"
    assert_empty @computer.commands("weston")
  end

  def test_a_computer_without_weston_falls_back
    assert_falls_back "weston is not installed"
  end

  def test_a_weston_that_renders_in_software_falls_back
    gpu_tools
    @computer.log = "Loading module\nUsing Pixman renderer\n"

    assert_falls_back "weston did not render on the GPU: Loading module\nUsing Pixman renderer"
  end

  def test_software_opengl_falls_back
    gpu_tools
    @computer.answers["glxinfo"] = ["OpenGL renderer string: llvmpipe (LLVM 20.1.2)\n", 0]

    assert_falls_back "OpenGL is not the GPU's (llvmpipe (LLVM 20.1.2))"
  end

  def test_a_glxinfo_that_cannot_run_falls_back
    gpu_tools
    @computer.answers["glxinfo"] = [Errno::ENOENT, 0]

    assert_falls_back "OpenGL is not the GPU's (none)"
  end

  def test_a_weston_that_cannot_start_falls_back
    gpu_tools
    @computer.spawn_error = Errno::EACCES

    assert_falls_back "Permission denied - weston"
  end

  def test_a_vulkaninfo_stopped_for_taking_too_long_falls_back
    gpu_tools
    @computer.answers["vulkaninfo"] = ["", Headless::TIMED_OUT]

    assert_falls_back "vulkaninfo did not answer within 120 s", mode: "vulkan"
  end

  # weston makes its socket a moment after it starts, and the session looks
  # for it for five seconds before it starts Xwayland in it anyway.
  def test_it_waits_five_seconds_for_westons_socket
    gpu_tools
    @computer.silent = ["w0"]

    run_session({ "LOTA_GATE_GPU" => "opengl" }, count: 1)

    assert_equal [0.1] * 50, @computer.paused.take(50)
  end
end
