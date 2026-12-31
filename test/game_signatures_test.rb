# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "minitest/autorun"
require "fileutils"
require "open3"
require "rbconfig"
require "tmpdir"
require_relative "readme_games"

# What Steep says of a game whose developer has Lota's signatures as a library,
# with Steep's settings as they come: nothing about right code, and something
# about a wrong use. Where Steep can't tell the two apart, a test says so, and
# fails once a release of Steep can.
#
# Steep reads each game's callbacks by the signatures in
# sig/lota/callables.rbs.
class GameSignaturesTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  # Games in which Steep finds nothing.
  RIGHT = {
    "each callback takes only what it wants" => <<~RUBY,
      def Lota.load = @x = 0.0
      def Lota.update = @x += 1
      def Lota.draw = nil
      def Lota.keypressed(key) = puts(key)
      def Lota.keyreleased(key, scancode) = puts(key, scancode)
      def Lota.mousepressed(x, _y, *) = puts(x)
      def Lota.mousemoved(*arguments) = puts(arguments.size)
      def Lota.textinput(text, times = 1) = puts(text * times)
      def Lota.wheelmoved(_x, y, extra, mode: :zoom) = puts(y, extra, mode)
      def Lota.touchpressed(id, x, y, dx, dy, pressure, type, mouse) = puts(id, x, y, dx, dy, pressure, type, mouse)
      def Lota.focus = puts("focus")
    RUBY
    "load with what the command line gave" => <<~RUBY,
      def Lota.load(arguments, raw_arguments)
        @level = arguments.first || "1"
        puts raw_arguments.size
      end
      load "level.rb"
    RUBY
    "lota, and an opened module" => <<~RUBY,
      def lota.load(_) = puts("lota")
      def lota.update(dt) = puts(dt)

      module Lota
        def self.keypressed(key) = puts(key)

        class << self
          def draw = lota.graphics.print("Hello", 40, 40)
          def quit = lota.timer.time < 5
        end
      end
    RUBY
    "a module that may be off" => <<~RUBY,
      def Lota.draw
        puts lota.timer.fps if lota.timer
        lota.audio&.stop
      end
    RUBY
    "a loop and handlers of its own" => <<~RUBY,
      def Lota.run
        Lota.load
        lambda do
          Lota::Event.pump
          Lota::Event.poll { |name, status| return status || 0 if name == :quit }
          nil
        end
      end

      def Lota.errorhandler(error)
        warn error.message
        frame = super(error)
        -> { frame ? frame.call : 1 }
      end

      def Lota.errhand(error) = warn(error)
      def Lota.threaderror(_thread, error) = warn(error)
    RUBY
    "the settings" => <<~RUBY,
      def Lota.conf(t)
        t.identity = "asteroids"
        t.window.title = "Asteroids"
        t.window.fullscreentype = :exclusive
        t.window.x = nil
        t.graphics.renderers = [:opengl]
        t.audio.mic = true
        t.modules.physics = false
        t.window = false if ENV["TESTING"]
      end
    RUBY
    "several results at once" => <<~RUBY,
      world = Lota::Physics::World.new(0, 9.81 * 64)
      body = Lota::Physics::Body.new(world, 400, 100, :dynamic)
      x, y = body.position
      velocity, = body.linear_velocity
      body.linear_velocity = -velocity, y / 2 if x > Lota::Graphics.width
      world.bodies.each { |each| each.shapes.each { |shape| puts shape.friction } }
      width, height = Lota::Graphics.dimensions
      red, green, blue, alpha = Lota::Graphics.color
      Lota::Graphics.color = red, green, blue, alpha * 0.5
      Lota::Graphics.circle(:fill, width / 2, height / 2, 8)
      Lota::Graphics.clear(*Lota::Graphics.background_color)
      Lota::Mouse.position = Lota::Mouse.position
    RUBY
    "what a named container holds" => <<~RUBY,
      packed = Lota::Data.compress(:string, :zlib, "level")
      puts packed.bytesize, Lota::Data.decompress(:string, :zlib, packed).upcase
      puts Lota::Data.compress(:data, :zlib, "level").format
      file, message = Lota::Filesystem.open_file("save.dat", :r)
      contents, = file ? file.read : nil
      puts contents ? contents.upcase : message
    RUBY
    "functions that Lota keeps" => <<~RUBY,
      world = Lota::Physics::World.new(0, 0)
      world.callbacks = ->(a, b) { puts a.body, b.body }, method(:puts), nil, nil
      world.contact_filter = ->(a, b) { a.body != b.body }
      world.ray_cast(0, 0, 9, 9) { |_shape, x, _y, _nx, _ny, fraction| x > 5 ? 1 : fraction }
      Lota::Graphics.capture_screenshot(->(image) { puts image.width })
      Lota::Event.modal_draw_callback = -> { Lota::Graphics.present }
    RUBY
  }.freeze

  # Games with a mistake, each with the lines of it that Steep reports, and
  # what the report says.
  WRONG = {
    "a callback's name misspelled" => [<<~RUBY, { 1 => "`::Lota.keypresed` is not declared" }],
      def Lota.keypresed(key) = puts(key)
    RUBY
    "a setting's name misspelled" => [<<~RUBY, { 2 => "does not have method `tilte=`" }],
      def Lota.conf(t)
        t.window.tilte = "Asteroids"
      end
    RUBY
    "a setting of the wrong type" => [<<~RUBY, { 2 => "::String" }],
      def Lota.conf(t)
        t.window.width = "wide"
      end
    RUBY
    "one of Lota's functions misspelled" => [<<~RUBY, { 2 => "does not have method `rectangel`" }],
      def Lota.draw
        lota.graphics.rectangel(:fill, 0, 0, 8, 8)
      end
    RUBY
    "a number where a function goes" => [<<~RUBY, { 1 => "::Integer" }],
      Lota::Physics::World.new(0, 0).callbacks = 5
    RUBY
  }.freeze

  # Games whose developer declares callbacks in the project's own signatures.
  # Steep then knows the types of their parameters.
  DECLARED = {
    "the callbacks they declare" => <<~RUBY,
      def Lota.update(dt) = @x = dt * 200
      def Lota.keypressed(key) = puts(key.name)
      def Lota.load = puts("load")
      def Lota.threaderror(_thread, error) = warn(error.upcase)
    RUBY
    "a callback that isn't as they declare it" => [<<~RUBY, { 1 => "does not have method `tan`", 2 => "incompatible with the declaration" }],
      def Lota.update(dt) = puts(dt.tan)
      def Lota.keypressed(key, scancode) = puts(key, scancode)
    RUBY
  }.freeze
  DECLARATIONS = <<~RBS
    module Lota
      def self.load: () -> void
      def self.update: (Float dt) -> void
      def self.keypressed: (Symbol key) -> void
      def self.threaderror: (Thread::Thread thread, String error) -> void
    end
  RBS

  # Where Steep can't say what's right. The first three are wrong and go
  # unreported, and the rest are right and get a report.
  LIMITS = {
    # Steep takes any number of parameters only for (?), and gives them no type.
    "the use of a callback's argument" => [<<~RUBY, {}],
      def Lota.update(dt) = puts(dt.no_such_method)
    RUBY
    "a call of a callback" => [<<~RUBY, {}],
      Lota.keypressed(1, 2, 3, 4, 5)
    RUBY
    "a loop that returns no frame" => [<<~RUBY, {}],
      def Lota.run = 5
    RUBY
    # Without arguments, Steep takes super for a call of any overload.
    "a call of what a bare super returns" => [<<~RUBY, { 3 => "Type `top` does not have method `call`" }],
      def Lota.run
        frame = super
        -> { frame.call }
      end
    RUBY
    "a tuple's splat" => [<<~RUBY, { 1 => "::Array[[" }],
      Lota::Graphics.rectangle(:fill, 0, 0, *Lota::Graphics.dimensions)
    RUBY
    "a setting that LÖVE doesn't know, which Lota ignores" => [<<~RUBY, { 2 => "does not have method `accelerometerjoystick=`" }],
      def Lota.conf(t)
        t.accelerometerjoystick = false
      end
    RUBY
  }.freeze

  # What Steep reports of each file, as { path => { line => messages } }. One
  # run checks them all, since Steep takes seconds to read Ruby's signatures.
  def self.reports
    @reports ||= Dir.mktmpdir("game-signatures-") do |folder|
      write(folder)
      command = [RbConfig.ruby, "-S", "bundle", "exec", "steep", "check", "--steepfile=#{File.join(folder, 'Steepfile')}"]
      output, = Open3.capture2e({ "BUNDLE_GEMFILE" => File.join(ROOT, "Gemfile") }, *command, chdir: folder)
      reports = read(output)
      # Steep checks no Ruby against signatures that aren't valid.
      raise "Steep didn't check the games:\n#{output}" if reports.empty? || reports.keys.any? { |path| path.end_with?(".rbs") }

      reports
    end
  end

  def self.read(output)
    output.scan(/^(\S+\.rbs?):(\d+):\d+: \[\w+\] (.*)$/).each_with_object({}) do |(path, line, message), reports|
      ((reports[path] ||= {})[line.to_i] ||= []) << message
    end
  end

  # Writes a folder for each project, the README's games among them.
  def self.write(folder)
    projects = { "undeclared" => games, "declared" => sources(DECLARED), "sample_game" => sample_game }
    projects.each do |project, files|
      files.each do |path, source|
        FileUtils.mkdir_p(File.dirname(File.join(folder, project, path)))
        File.write(File.join(folder, project, path), source)
      end
    end
    File.write(File.join(folder, "declared", "game.rbs"), DECLARATIONS)
    File.write(File.join(folder, "Steepfile"), projects.keys.map { |project| <<~RUBY }.join)
      target :#{project} do
        check "#{project}"
        signature "#{project}"
        library "lota"
        unreferenced! # by the other targets
      end
    RUBY
  end

  def self.games
    readme = ReadmeGames.all.flat_map { |game| game.files.map { |name, source| ["#{slug(game.heading)}/#{name}", source] } }
    [RIGHT, WRONG, LIMITS].map { |cases| sources(cases) }.inject(:merge).merge(readme.to_h)
  end

  # The file of each of +cases+.
  def self.sources(cases)
    cases.to_h { |name, (source, _reports)| ["#{slug(name)}.rb", source] }
  end

  def self.sample_game
    game = Dir[File.join(ROOT, "test/games/sample_game/*.rb")].to_h { |path| [File.basename(path), File.read(path)] }
    game.merge("sample_game.rbs" => File.read(File.join(ROOT, "test/signatures/sample_game.rbs")))
  end

  def self.slug(name) = name.downcase.gsub(/[^a-z]+/, "_")

  RIGHT.each_key do |name|
    define_method("test_steep_finds_nothing_in_#{slug(name)}") { assert_reported({}, "undeclared", name) }
  end

  WRONG.each do |name, (_source, expected)|
    define_method("test_steep_reports_#{slug(name)}") { assert_reported(expected, "undeclared", name) }
  end

  LIMITS.each do |name, (_source, expected)|
    define_method("test_steep_cant_judge_#{slug(name)}") { assert_reported(expected, "undeclared", name) }
  end

  DECLARED.each do |name, (_source, expected)|
    define_method("test_with_declarations_steep_knows_#{slug(name)}") { assert_reported(expected || {}, "declared", name) }
  end

  def test_steep_finds_nothing_in_the_readmes_games
    folders = ReadmeGames.all.map { |game| "undeclared/#{self.class.slug(game.heading)}/" }

    refute_empty folders
    assert_empty(self.class.reports.select { |path, _| path.start_with?(*folders) })
  end

  # A whole game, with what its developer would declare of their own classes.
  def test_steep_finds_nothing_in_the_sample_game
    assert_empty(self.class.reports.select { |path, _| path.start_with?("sample_game/") })
  end

  # Asserts that Steep reported the lines of +expected+ in the case +name+ of
  # +project+, and no other, each with the message there.
  private def assert_reported(expected, project, name)
    reported = self.class.reports.fetch("#{project}/#{self.class.slug(name)}.rb", {})

    assert_equal expected.keys, reported.keys.sort, reported
    expected.each { |line, message| assert(reported.fetch(line).any? { |each| each.include?(message) }, reported) }
  end
end
