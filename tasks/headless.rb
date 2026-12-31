# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require "rbconfig"
require "socket"
require "timeout"
require "tmpdir"

# Displays of a run's own, for Lota's checks on a Linux computer with no
# desktop: a headless machine, a CI runner, or a container.
#
# The checks open windows, and the gate gives each of its lanes an X
# display of its own (LOTA_GATE_DISPLAYS, tasks/gate.rb). When rake runs a
# task that opens windows, on Linux, and nothing has given it displays,
# tasks/headless.rake asks Headless.wanted? whether to make some. If so, a
# Session starts four, each with Openbox to manage its windows, as CI's
# Linux gate does, runs rake again inside them, and ends them however that
# rake ends. Each display is the first free one from FIRST up, clear of a
# desktop's and of xvfb-run's, and an X server holds its number by its
# lock, so runs at the same time never share a display. The tests that run
# in several processes at once (test:at_once, and the checks before a
# push's test:smoke) always get displays, one for each process, so they
# neither open a window on a contributor's desktop nor take its pointer or
# focus.
#
# LOTA_HEADLESS=1 makes displays even where DISPLAY names one that works,
# so no window opens on that desktop, and LOTA_HEADLESS=0 never makes
# them. LOTA_GATE_GPU chooses where they draw:
#
# [off]    Xvfb, drawn by Mesa's llvmpipe, as on CI's runner (the default).
# [opengl] The GPU at RENDER_NODE: for each display a weston of its own,
#          whose headless backend renders on the GPU with no seat, no
#          login, and nothing on a screen, and in it a rootful Xwayland as
#          the X display. LÖVE takes the GPU's OpenGL.
# [vulkan] The same, with Vulkan visible, so LÖVE takes the GPU's Vulkan.
#          A GPU with no Vulkan driver falls back to opengl.
#
# Either GPU mode asks for displays, and one that cannot start says why and
# falls back to Xvfb. Unless the mode is vulkan, rake runs under bwrap with
# Vulkan's driver folders (ICDS) hidden behind an empty one: Vulkan cannot
# present on Xvfb, which has no DRI3, and CI's runner has no Vulkan driver.
class Headless
  # Raised when the displays cannot start, or a setting is not one Headless knows.
  class Failure < StandardError; end

  # The first and last display numbers a Session tries.
  FIRST = 300
  LAST = 599

  # How many displays a Session starts unless told: one for each of the
  # gate's lanes that opens windows (tasks/gate.rake), the last the parity
  # harness's.
  COUNT = 4

  # Each display's screen, which holds the 800x600 window a game opens by
  # default with room to move it.
  WIDTH = 1280
  HEIGHT = 1024

  # LOTA_GATE_GPU's values.
  GPU_MODES = %w[off opengl vulkan].freeze

  # The tasks that open windows, besides test and its namespace.
  TASKS = %w[
    default
    gate
    quick_gate
    coverage
    mutation
    red_before_green
    package:install
    package:deliver
    bench
    reference:lovetest
].freeze

  # The tests of test's namespace that open none: the unit tests
  # (UNIT_TESTS in tasks/test_suites.rb).
  UNIT = /\Atest:(?:shard:)?unit(?::|\z)/

  # The tasks whose processes each open windows on a display of their own,
  # even where DISPLAY names one that works.
  AT_ONCE = /\A(?:test:(?:at_once|smoke)(?::|\z)|coverage\z|mutation(?:\[|\z))/

  # The render node a GPU mode draws on.
  RENDER_NODE = "/dev/dri/renderD128"

  # Where Vulkan's loader finds its drivers.
  ICDS = %w[/usr/share/vulkan/icd.d /etc/vulkan/icd.d].freeze

  # Where X servers put their sockets.
  SOCKETS = "/tmp/.X11-unix"

  # Whether rake, running the top-level +tasks+ in +env+ on +platform+,
  # should start displays of its own: on Linux, for a task that opens
  # windows, when LOTA_GATE_DISPLAYS names none, and when LOTA_HEADLESS or
  # LOTA_GATE_GPU asks for them, a task is one of AT_ONCE, or +usable+ (called
  # with DISPLAY's value) says DISPLAY names no display that works.
  def self.wanted?(env:, tasks:, platform: RUBY_PLATFORM, usable: method(:usable?))
    return false unless platform.include?("linux")
    return false unless env.fetch("LOTA_GATE_DISPLAYS", "").strip.empty?
    return false unless tasks.any? { |task| opens_windows?(task) }

    case env.fetch("LOTA_HEADLESS", "")
    when "1" then true
    when "0" then false
    when "" then gpu(env) != "off" || tasks.grep(AT_ONCE).any? || !usable.call(env.fetch("DISPLAY", ""))
    else raise Failure, "LOTA_HEADLESS is #{env['LOTA_HEADLESS'].inspect}; use 1, 0, or leave it unset"
    end
  end

  # Whether the rake task +task+, as given on rake's command line, opens windows.
  def self.opens_windows?(task)
    name = task.sub(/\[.*\z/m, "")
    return false if name.match?(UNIT)

    TASKS.include?(name) || name == "test" || name.start_with?("test:")
  end

  # LOTA_GATE_GPU's mode in +env+, off unless set.
  def self.gpu(env)
    mode = env.fetch("LOTA_GATE_GPU", "")
    mode = "off" if mode.empty?
    return mode if GPU_MODES.include?(mode)

    raise Failure, "LOTA_GATE_GPU is #{mode.inspect}; use #{GPU_MODES.join(', ')}, or leave it unset"
  end

  # Whether +display+, a DISPLAY value, names an X server that takes
  # connections. A display on another host is taken at its word; a local
  # one must answer on its socket in +sockets+.
  def self.usable?(display, sockets: SOCKETS)
    match = /\A(?<host>[^:]*):(?<number>\d+)(?:\.\d+)?\z/.match(display)
    return false unless match
    return true unless match[:host].empty? || match[:host] == "unix"

    UNIXSocket.new(File.join(sockets, "X#{match[:number]}")).close
    true
  rescue SystemCallError
    false
  end

  # Where +tool+ is on +env+'s PATH, or nil.
  def self.which(env, tool)
    env.fetch("PATH", "").split(File::PATH_SEPARATOR).map { |dir| File.join(dir, tool) }
      .find { |path| File.executable?(path) && !File.directory?(path) }
  end

  # The renderer glxinfo -B's +output+ names, or nil.
  def self.renderer(output)
    output[/^OpenGL renderer string: (.+)$/, 1]&.strip
  end

  # Whether +renderer+ is a GPU's, not Mesa's software rasterizers.
  def self.gpu_renderer?(renderer)
    !renderer.nil? && !renderer.match?(/llvmpipe|softpipe/)
  end

  # How long vulkaninfo may take to answer, in seconds, and the status
  # timeout(1) gives a command it stopped. With the GPU busy with other
  # runs' work, vulkaninfo once took more than the 20 seconds the other
  # probes get, and its missing answer read as no Vulkan GPU: the run
  # drew with OpenGL instead, and failed where Vulkan passes.
  VULKAN_PROBE = 120
  TIMED_OUT = 124

  # The mode a display asked to draw with Vulkan draws with, given what
  # vulkaninfo --summary printed, +summary+, and whether it was stopped
  # for taking too long, +timed_out+: vulkan when it names a GPU, opengl
  # when it answered without one. A probe that never answered says
  # nothing of the GPU, so it raises rather than choose for it.
  def self.vulkan_mode(summary, timed_out:)
    return "vulkan" if vulkan_device(summary)
    raise Failure, "vulkaninfo did not answer within #{VULKAN_PROBE} s" if timed_out

    "opengl"
  end

  # The first GPU vulkaninfo --summary's +output+ names, or nil when it
  # names only llvmpipe or nothing.
  def self.vulkan_device(output)
    output.scan(/^\s*deviceName\s*=\s*(.+)$/).flatten.map(&:strip).find { |name| !name.include?("llvmpipe") }
  end

  # The command that hides +icds+, the Vulkan driver folders that exist,
  # behind +empty+ with +bwrap+, put before rake's: nothing in +mode+
  # vulkan, without bwrap, or with no folder to hide.
  def self.sandbox(mode:, bwrap:, icds:, empty:)
    return [] if mode == "vulkan" || bwrap.nil? || icds.empty?

    [bwrap, "--die-with-parent", "--dev-bind", "/", "/", *icds.flat_map { |icd| ["--bind", empty, icd] }]
  end

  # What a Session changes in rake's environment, given the +env+ it
  # started in: the +displays+, in the gate's lane order, the last the
  # parity harness's; where they draw, +mode+; a desktop input lock of the
  # run's own in +dir+, since its displays are; and, unless +env+ sets
  # them, the settings Lota's checks need without a desktop:
  #
  # - LP_PERF=no_rast_linear, since Mesa's llvmpipe after 24.0.5 reads the
  #   wrong uniform array and matrix elements in its linear rasterizer
  #   (stock LÖVE fails the same way);
  # - LOTA_PARITY_CACHE=0, as on CI: a run on displays of its own keeps
  #   nothing for a later one (test/parity/reference_cache.rb);
  # - DESKTOP_INPUT_QUIET=1, since the desktop input lock otherwise speaks
  #   and shows banners outside CI, and nothing plays here.
  #
  # WAYLAND_DISPLAY and PULSE_SERVER go, so nothing reaches a desktop.
  def self.environment(env:, displays:, mode:, dir:)
    given = {
      "LP_PERF" => "no_rast_linear",
      "LOTA_PARITY_CACHE" => "0",
      "DESKTOP_INPUT_QUIET" => "1",
    }
    given.reject { |name, _| env.key?(name) }.merge(
      "DISPLAY" => displays.first,
      "LOTA_GATE_DISPLAYS" => displays.join(" "),
      "LOTA_PARITY_DISPLAY" => displays.last,
      "LOTA_GATE_GPU" => mode,
      "DESKTOP_INPUT_LOCK" => File.join(dir, "desktop-input.lock"),
      "WAYLAND_DISPLAY" => nil,
      "PULSE_SERVER" => nil
    )
  end

  # A GPU mode's X server. An X server resets when its last client leaves,
  # and refuses a connection while it does: the probes here run before the
  # window manager stays connected, so vulkaninfo, after glxinfo left,
  # sometimes could not connect, and the run drew with OpenGL instead.
  # -noreset keeps the server as it is.
  def self.xwayland
    ["Xwayland", "-fullscreen", "-geometry", "#{WIDTH}x#{HEIGHT}", "-nolisten", "tcp", "-noreset"]
  end

  # The display numbers from +first+ to +last+, each handed out once.
  class Numbers
    # [taken] Whether a server holds a number.
    def initialize(taken:, first: FIRST, last: LAST)
      @next = first
      @last = last
      @taken = taken
    end

    # The first number from here up that no server holds and for which the
    # block, which starts a server on it, answers true; numbers tried are
    # never tried again. Raises Failure when none is left.
    def claim
      while @next <= @last
        number = @next
        @next += 1
        next if @taken.call(number)
        return number if yield(number)
      end
      raise Failure, "no display from :#{FIRST} to :#{@last} is free"
    end
  end

  # What a Session asks of the computer it runs on, apart from its files in
  # its own folder, so that a test can answer in its place.
  class Computer
    def spawn(environment, *command, **) = Process.spawn(environment, *command, **)

    # The Process::Status +pid+ ends with.
    def status(pid) = Process.wait2(pid).last

    def reap(pid) = Process.wait(pid)
    def kill(signal, pid) = Process.kill(signal, pid)

    # Has +handler+, or the block, answer +signal+, and answers what did.
    def trap(signal, handler = nil, &block) = Signal.trap(signal, handler || block)

    # What +command+ printed to standard output, and its Process::Status.
    def capture(environment, *command)
      output = IO.popen(environment, command, err: File::NULL, &:read)
      [output, Process.last_status]
    end

    # Whether +command+ runs and succeeds, printing nothing.
    def runs?(*command) = Kernel.system(*command, %i[out err] => File::NULL)

    # Whether an X server's lock file says it holds display +number+.
    def held?(number) = File.exist?("/tmp/.X#{number}-lock")

    def socket?(path) = File.socket?(path)
    def directory?(path) = File.directory?(path)

    # Whether the device at +path+ takes reads and writes.
    def device?(path) = File.readable?(path) && File.writable?(path)

    def which(env, tool) = Headless.which(env, tool)

    # The block's value, or Timeout::Error after +seconds+.
    def within(seconds, &) = Timeout.timeout(seconds, &)

    def pause(seconds) = sleep(seconds)
  end

  # Starts the displays, runs a command in them, and ends them.
  class Session
    # How long, in seconds, a server may take to take connections.
    READY = 10

    # [env] The environment rake started in.
    # [root] The checkout.
    # [count] How many displays it starts.
    # [out] Where the session says what it does.
    # [computer] What runs its programs, a Computer.
    def initialize(env:, root:, count: COUNT, out: $stdout, computer: Computer.new)
      @computer = computer
      @env = env
      @root = root
      @count = count
      @out = out
      @pids = []
      @numbers = Numbers.new(taken: computer.method(:held?))
    end

    # Runs +command+ in displays of its own and returns its exit status.
    def run(command)
      @dir = Dir.mktmpdir("lota-headless-")
      mode = start
      child = spawn_child(command, mode)
      status = wait_for(child)
      status.exitstatus || (128 + status.termsig.to_i)
    ensure
      stop
      FileUtils.rm_rf(@dir) if @dir
    end

    private def start
      missing = %w[Xvfb openbox].reject { |tool| which(tool) }
      unless missing.empty?
        raise Failure, "#{missing.join(' and ')} must be installed to open windows with no desktop " \
          "(run bin/setup, which finds or unpacks them)"
      end

      mode = Headless.gpu(@env)
      mode = start_gpu(mode) if mode != "off"
      start_xvfb if mode == "off"
      @displays.each { |display| background({ "DISPLAY" => display }, "openbox") }
      start_bus
      @computer.pause(1)
      say "displays #{@displays.join(' ')} (GPU: #{mode})"
      mode
    end

    private def start_xvfb
      @displays = Array.new(@count) do
        server("Xvfb", "-screen", "0", "#{WIDTH}x#{HEIGHT}x24", "-nolisten", "tcp")
      end
    end

    # The mode the GPU displays started in, or off when they could not.
    # weston's 1 kHz refresh keeps vsync from pacing every test to 60 Hz
    # through Xwayland.
    private def start_gpu(mode)
      why = gpu_missing
      return fallback(why) if why

      runtime = File.join(@dir, "gpu")
      Dir.mkdir(runtime, 0o700)
      config = File.join(runtime, "weston.ini")
      File.write(config, "[core]\nidle-time=0\nshell=kiosk\n")
      @displays = Array.new(@count) do |index|
        socket = File.join(runtime, "w#{index}")
        log = File.join(runtime, "weston#{index}.log")
        background({ "XDG_RUNTIME_DIR" => runtime }, "weston", "--config=#{config}", "--backend=headless",
          "--renderer=gl", "--width=#{WIDTH}", "--height=#{HEIGHT}", "--refresh-rate=1000000",
          "--socket=w#{index}", "--log=#{log}")
        wait_until { @computer.socket?(socket) }
        unless File.read(log).include?("Using rendering device: /dev/dri/renderD")
          return fallback("weston did not render on the GPU: #{File.readlines(log).last(2).join.strip}")
        end

        server({ "WAYLAND_DISPLAY" => socket }, *Headless.xwayland)
      end
      renderer = Headless.renderer(capture("glxinfo", "-B"))
      return fallback("OpenGL is not the GPU's (#{renderer || 'none'})") unless Headless.gpu_renderer?(renderer)

      say "GPU displays; OpenGL: #{renderer}"
      (mode == "vulkan") ? vulkan : mode
    rescue Failure, SystemCallError => e
      fallback(e.message)
    end

    private def gpu_missing
      return "no access to #{RENDER_NODE}" unless @computer.device?(RENDER_NODE)

      missing = %w[weston Xwayland glxinfo].find { |tool| !which(tool) }
      "#{missing} is not installed" if missing
    end

    private def vulkan
      summary, timed_out = probe("vulkaninfo", "--summary", seconds: VULKAN_PROBE)
      mode = Headless.vulkan_mode(summary, timed_out:)
      say((mode == "vulkan") ? "Vulkan: #{Headless.vulkan_device(summary)}" : "no Vulkan GPU; hiding Vulkan, as for opengl")
      mode
    end

    private def fallback(why)
      say "GPU displays unavailable (#{why}); falling back to Xvfb and llvmpipe"
      stop
      @displays = nil
      "off"
    end

    # Starts the X server +command+ on the next free display and answers
    # it, as :N, once the server says, on the descriptor -displayfd names,
    # that it takes connections.
    private def server(*command)
      environment = command.first.is_a?(Hash) ? command.shift : {}
      number = @numbers.claim do |candidate|
        reader, writer = IO.pipe
        pid = background(environment, *command, ":#{candidate}", "-displayfd", "3", 3 => writer)
        writer.close
        ready?(reader, pid)
      ensure
        reader&.close
      end
      ":#{number}"
    end

    # Whether the server +pid+ wrote its display number to +reader+ before
    # it ended, as it does when another server holds the number, or before
    # READY seconds passed.
    private def ready?(reader, pid)
      @computer.within(READY) { !reader.gets.to_s.strip.empty? }
    rescue Timeout::Error
      @computer.kill("TERM", pid)
      false
    end

    # A session bus of the run's own where none is given, with
    # XDG_RUNTIME_DIR, which SDL wants and says so in output the tests
    # compare. Without one, libdbus starts a bus tied to the X display, and
    # the first program on each display writes ~/.dbus while later ones
    # find that bus and write nothing.
    private def start_bus
      @bus = {}
      return if (runtime = @env["XDG_RUNTIME_DIR"]) && File.directory?(runtime)

      runtime = File.join(@dir, "xdg-runtime")
      Dir.mkdir(runtime, 0o700)
      @bus["XDG_RUNTIME_DIR"] = runtime
      return say("dbus-daemon is not installed; no session bus") unless which("dbus-daemon")

      socket = File.join(runtime, "bus")
      background("dbus-daemon", "--session", "--nofork", "--nopidfile", "--address=unix:path=#{socket}")
      wait_until { @computer.socket?(socket) }
      raise Failure, "the session bus did not start" unless @computer.socket?(socket)

      @bus["DBUS_SESSION_BUS_ADDRESS"] = "unix:path=#{socket}"
    end

    private def spawn_child(command, mode)
      environment = Headless.environment(env: @env, displays: @displays, mode:, dir: @dir).merge(@bus)
      empty = File.join(@dir, "empty")
      Dir.mkdir(empty)
      sandbox = Headless.sandbox(mode:, bwrap: usable_bwrap, icds: ICDS.select { |icd| @computer.directory?(icd) }, empty:)
      say "running: #{command.join(' ')}"
      @computer.spawn(environment, *sandbox, *command, chdir: @root, pgroup: true)
    end

    # bwrap, when it is installed and can run here; in a container it
    # often cannot.
    private def usable_bwrap
      path = which("bwrap")
      return say("bwrap is not installed; Vulkan's drivers stay visible") && nil unless path
      return path if @computer.runs?(path, "--dev-bind", "/", "/", "true")

      say "bwrap cannot run here; Vulkan's drivers stay visible"
      nil
    end

    # Waits for +child+, passing on any signal the session gets.
    private def wait_for(child)
      previous = %w[INT TERM HUP].to_h do |signal|
        [signal, @computer.trap(signal) { pass_on(signal, child) }]
      end
      @computer.status(child)
    ensure
      previous&.each { |signal, handler| @computer.trap(signal, handler) }
    end

    private def pass_on(signal, child)
      @computer.kill(signal, child)
    rescue Errno::ESRCH
      nil
    end

    # Starts +command+, tied to this process where setpriv can do it, so it
    # gets TERM even if this process is killed.
    private def background(*command, **redirects)
      environment = command.first.is_a?(Hash) ? command.shift : {}
      tie = which("setpriv") ? %w[setpriv --pdeathsig TERM] : []
      pid = @computer.spawn(environment, *tie, *command, in: File::NULL, out: File::NULL, err: File::NULL, **redirects)
      @pids << pid
      pid
    end

    private def stop
      @pids.each { |pid| pass_on("TERM", pid) }
      @pids.each do |pid|
        @computer.within(5) { @computer.reap(pid) }
      rescue Timeout::Error
        @computer.kill("KILL", pid)
        @computer.reap(pid)
      rescue Errno::ECHILD
        nil
      end
      @pids.clear
    end

    private def wait_until
      50.times do
        return if yield

        @computer.pause(0.1)
      end
    end

    private def capture(*command, seconds: 20)
      probe(*command, seconds:).first
    end

    # What +command+ printed on the first display, and whether it ran past
    # +seconds+ and was stopped.
    private def probe(*command, seconds:)
      output, status = @computer.capture({ "DISPLAY" => @displays.first }, "timeout", seconds.to_s, *command)
      [output, status.exitstatus == TIMED_OUT]
    rescue SystemCallError
      ["", false]
    end

    private def which(tool) = @computer.which(@env, tool)

    private def say(text)
      @out.puts "headless: #{text}"
      @out.flush
      true
    end
  end
end
