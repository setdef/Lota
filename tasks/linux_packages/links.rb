# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"

class LinuxPackages
  # What points one checkout at the unpacked packages: a folder with bin/ and
  # lib/, links to the programs and shared libraries that the computer has
  # none of, and env, the variables that tell the compiler, pkg-config,
  # CMake, and Mesa where to look. mise reads all three into the environment
  # of every command it runs (mise.toml), so nothing that builds or tests
  # Lota knows about the packages.
  #
  # The loader looks in LD_LIBRARY_PATH before it looks where the computer's
  # libraries are, for every program. So lib/ has only the libraries that the
  # computer lacks. With the rest there too, its programs would load Ubuntu
  # 22.04's in place of the newer ones they were built for.
  class Links
    # Where the packages have shared libraries. libpulse loads one from the last.
    LIBRARIES = %w[usr/lib/x86_64-linux-gnu lib/x86_64-linux-gnu usr/lib/x86_64-linux-gnu/pulseaudio].freeze

    # The programs that need more than a link, since they read files the
    # computer may lack: each one's script, given the packages' folder.
    SCRIPTS = {
      "Xvfb" => <<~SH,
        cd '%<root>s' && exec usr/bin/Xvfb -xkbdir '%<root>s/usr/share/X11/xkb' "$@"
      SH
      "openbox" => <<~SH,
        export FONTCONFIG_FILE='%<root>s/etc/fonts/fonts.conf' XDG_CONFIG_DIRS='%<root>s/etc/xdg' XDG_DATA_DIRS='%<root>s/usr/share'
        exec '%<root>s/usr/bin/openbox' "$@"
      SH
    }.freeze

    # Where Mesa's drivers are, for a computer that has none.
    MESA = {
      "LIBGL_DRIVERS_PATH" => "%<root>s/usr/lib/x86_64-linux-gnu/dri",
      "__EGL_VENDOR_LIBRARY_DIRS" => "/etc/glvnd/egl_vendor.d:/usr/share/glvnd/egl_vendor.d:%<root>s/usr/share/glvnd/egl_vendor.d",
    }.freeze

    # [folder] Where they go, in the checkout.
    # [computer] The Computer.
    # [links] What makes symbolic links, as File does. Windows lets few users
    #   make one, so tests pass another.
    def initialize(folder:, computer:, links: File)
      @folder = folder
      @computer = computer
      @links = links
    end

    # Points the checkout at the packages in +root+, in place of any others.
    def make(root)
      fresh = "#{@folder}.part"
      FileUtils.rm_rf(fresh)
      FileUtils.mkdir_p([File.join(fresh, "bin"), File.join(fresh, "lib")])
      programs(root).each { |path| program(root, path, File.join(fresh, "bin", File.basename(path))) }
      libraries(root).each { |path| @links.symlink(path, File.join(fresh, "lib", File.basename(path))) }
      File.write(File.join(fresh, "env"), environment(root).map { |name, value| "#{name}=#{value}\n" }.join)
      remove
      File.rename(fresh, @folder)
    end

    # Leaves the checkout with the computer's own packages.
    def remove
      FileUtils.rm_rf(@folder)
    end

    # The variables, as mise reads them: each comes before what the variable
    # already holds.
    def environment(root)
      libraries = LIBRARIES.first(2).map { |folder| File.join(root, folder) }.join(":")
      headers = "#{root}/usr/include:#{root}/usr/include/x86_64-linux-gnu"
      {
        "C_INCLUDE_PATH" => headers,
        "CPLUS_INCLUDE_PATH" => headers,
        "CMAKE_INCLUDE_PATH" => headers,
        "LIBRARY_PATH" => libraries,
        "CMAKE_LIBRARY_PATH" => libraries,
        "PKG_CONFIG_PATH" => "#{root}/usr/lib/x86_64-linux-gnu/pkgconfig:#{root}/usr/share/pkgconfig",
        "LD_LIBRARY_PATH" => File.join(@folder, "lib"),
      }.to_h { |name, value| [name, "#{value}${#{name}:+:$#{name}}"] }.merge(locales(root), mesa(root))
    end

    private def programs(root)
      Dir[File.join(root, "usr/bin/*")].reject { |path| @computer.program?(File.basename(path)) }
    end

    private def program(root, path, link)
      script = SCRIPTS[File.basename(path)] or return @links.symlink(path, link)

      File.write(link, "#!/bin/sh\n#{format(script, root:)}", perm: 0o755)
    end

    private def libraries(root)
      LIBRARIES.flat_map { |folder| Dir[File.join(root, folder, "*.so*")] }
        .reject { |path| path.end_with?(".so") && !path.include?("/pulseaudio/") }
        .reject { |path| @computer.library?(File.basename(path)) }.uniq { |path| File.basename(path) }
    end

    private def locales(root)
      return {} if @computer.file?("usr/share/X11/locale")

      { "XLOCALEDIR" => "#{root}/usr/share/X11/locale" }
    end

    private def mesa(root)
      return {} if @computer.library?("libGLX_mesa.so.0")

      MESA.transform_values { |value| format(value, root:) }
    end
  end
end
