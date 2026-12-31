# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "lota_program"

module WindowsChecks
  # Whether SDL makes an OpenGL context for the window of test/games/opengl.
  # The engine may refuse it for its version (vendor/love/src/modules/
  # window/sdl/Window.cpp:430-433), as it refuses the OpenGL 1.1 that
  # Windows gives a computer without a GPU.
  class OpenGLWindow
    def initialize(commands: Open3, out: $stdout)
      @commands = commands
      @out = out
    end

    def run
      output, status = LotaProgram.run("opengl", commands: @commands)
      @out.puts output
      drew = status.success? && output.include?("renderer: OpenGL")
      refused = status.exitstatus == 1 && output.include?("Detected OpenGL version")
      raise Failure, "lota ended with no OpenGL context (#{status})" unless drew || refused
    end
  end
end
