# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Draws a background that changes color, a rectangle, a line of text, and
# a square where the last touch landed, so a screenshot shows that the
# engine drew and that a touch arrived; plays a quiet tone; decodes the
# sounds a check puts in its decoded folder; on iOS stops mixing with other
# apps' sound after 2 seconds, reads each joystick's axes every frame, and
# after 4 seconds counts its joysticks and goes fullscreen; prints what it
# saw, the system's theme and languages and each change to them among it,
# and each time its window is hidden or shown, each line starting "phone
# check:", which the phone's log shows; and quits with status 0 after
# PHONE_CHECK_SECONDS of play, 20 by default. Its first run plays the
# tone, draws a frame, and restarts with its process id, so the run that
# plays is the second, which says whether it runs in the same process, as
# LÖVE's restart runs a game again in its own (src/love.cpp, main).
module PhoneCheck
  # What a graphics call from another Ruby thread does: LÖVE confines
  # graphics to the main thread, and Lota raises ThreadError there.
  def self.off_main_thread
    Thread.new do
      Lota::Graphics.font
      "no error"
    rescue ThreadError => e
      e.class.name
    end.value
  end

  # A second of a 440 Hz sine, looped, at a fifth of full scale.
  def self.tone
    rate = 22_050
    data = Lota::Sound::SoundData.new(rate, rate, 16, 1)
    data.sample_count.times { |i| data.sample = i, 0.2 * Math.sin(2 * Math::PI * 440 * i / rate.to_f) }
    source = Lota::Audio::Source.new(data, :static)
    source.looping = true
    source.play
    puts "phone check: audio playing #{source.playing?}"
    source
  end

  # Asks once, on iOS, to stop other apps' sound, as a game may while it
  # runs, which the Simulator check reads in the audio session.
  def self.stop_mixing
    return if @stopped_mixing || Lota::System.os != "iOS"

    @stopped_mixing = true
    puts "phone check: set_mix_with_system(false) #{Lota::Audio.set_mix_with_system(false)}"
  end

  # Once, on iOS, counts the joysticks and takes the whole screen, as a
  # game may while it runs, which hides the status bar. The Simulator check
  # compares both with what it reads from outside the app.
  def self.go_fullscreen
    return if @went_fullscreen || Lota::System.os != "iOS"

    @went_fullscreen = true
    puts "phone check: joysticks #{Lota::Joystick.joystick_count}"
    puts "phone check: set_fullscreen(true) #{Lota::Window.set_fullscreen(true)}"
  end

  # Reads each joystick as a game may, every frame.
  def self.read_joysticks
    Lota::Joystick.joysticks.each(&:axes) if Lota::System.os == "iOS"
  end

  # Decodes each file in the game's +decoded+ folder, printing its sample
  # rate, channels, and length, or the first line of the engine's error.
  # The game carries no such folder; the iOS check fills it with sounds
  # Apple's tools made, in formats only Core Audio decodes there
  # (.github/workflows/phones.yml).
  def self.decode(folder = "decoded")
    Lota::Filesystem.directory_items(folder).sort.each do |name|
      data = Lota::Sound::SoundData.new("#{folder}/#{name}")
      puts "phone check: decoded #{name} at #{data.sample_rate} Hz, #{data.channel_count} channels, " \
        "#{data.duration.round(2)} s"
    rescue RuntimeError => e
      puts "phone check: could not decode #{name}: #{e.message.lines.first.chomp}"
    end
  end
end

def Lota.load
  @frames = 0
  @time = 0.0
  @touch = nil
  if Lota.restart.nil?
    @restarting = true
    @source = PhoneCheck.tone
    return puts "phone check: restarts in process #{Process.pid}"
  end

  puts "phone check: restarted in its process: #{Lota.restart == Process.pid}"
  puts "phone check: loaded on #{Lota::System.os}, renderer #{Lota::Graphics.renderer_info.join(' / ')}"
  puts "phone check: window #{Lota::Graphics.dimensions.join('x')}, pixels " \
    "#{Lota::Graphics.pixel_dimensions.join('x')}, dpi scale #{Lota::Graphics.dpi_scale}"
  puts "phone check: system theme #{Lota::Window.system_theme.inspect}, locales #{Lota::System.preferred_locales.inspect}"
  puts "phone check: save directory #{Lota::Filesystem.save_directory}"
  puts "phone check: saved #{Lota::Filesystem.write('check.txt', 'saved').first}"
  puts "phone check: another thread: #{PhoneCheck.off_main_thread}"
  @source = PhoneCheck.tone
  PhoneCheck.decode
  @seconds = Float(ENV.fetch("PHONE_CHECK_SECONDS", "20"))
end

# Counts at most a tenth of a second a frame, so the seconds are those the
# game played: the first frame after the app returns to the screen has the
# whole time it was away as its dt. The first run restarts once it has
# drawn a frame.
def Lota.update(dt)
  if @restarting
    Lota::Event.restart(Process.pid) if @frames == 1
    return
  end

  @time += [dt, 0.1].min
  PhoneCheck.read_joysticks
  PhoneCheck.stop_mixing if @time > 2
  PhoneCheck.go_fullscreen if @time > 4
  Lota::Event.quit(0) if @time > @seconds
end

def Lota.draw
  @frames += 1
  Lota::Graphics.background_color = 0.1, 0.3 + (0.2 * Math.sin(@time)), 0.6
  Lota::Graphics.color = 1, 0.8, 0.2
  Lota::Graphics.rectangle(:fill, 40, 120, 300, 200)
  Lota::Graphics.color = 1, 1, 1
  Lota::Graphics.print("Lota on #{Lota::System.os}, frame #{@frames}", 40, 60, 0, 2, 2)
  Lota::Graphics.rectangle(:fill, @touch[0] - 40, @touch[1] - 40, 80, 80) if @touch
  if @restarting
    puts "phone check: before the restart, drew frame 1" if @frames == 1
    return
  end

  puts "phone check: drew frame #{@frames}" if @frames == 1 || (@frames % 300).zero?
end

def Lota.touchpressed(id, x, y)
  @touch = [x, y]
  puts "phone check: touchpressed #{id.class} at #{x.round}, #{y.round}"
end

def Lota.keypressed(key, scancode)
  puts "phone check: keypressed #{key.inspect} #{scancode.inspect}"
end

def Lota.visible(visible)
  puts "phone check: visible #{visible} after #{@frames} frames"
end

def Lota.themechanged
  puts "phone check: themechanged #{Lota::Window.system_theme.inspect}"
end

def Lota.localechanged
  puts "phone check: localechanged #{Lota::System.preferred_locales.inspect}"
end

def Lota.quit
  return false if @restarting

  puts "phone check: quits after #{@frames} frames in #{@time.round(1)} s"
  false
end
