# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "window/fullscreen_mode"
require_relative "window/mode"
require_relative "pointer"

module Lota
  module Window
    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib

    #--
    def self.set_mode(width, height, *no_settings, fullscreen: nil, fullscreentype: nil, vsync: nil, msaa: nil, stencil: nil,
      depth: nil, resizable: nil, minwidth: nil, minheight: nil, borderless: nil, centered: nil, displayindex: nil,
      display: nil, highdpi: nil, usedpiscale: nil, refreshrate: nil, x: nil, y: nil
    )
      ArgumentCount.none_after(2, no_settings.all?(&:nil?))
      _ = refreshrate
      settings = read_window_settings(Native::WindowSettings.new, fullscreen:, fullscreentype:, vsync:, msaa:,
        stencil:, depth:, resizable:, minwidth:, minheight:, borderless:, centered:, displayindex:, display:, highdpi:,
        usedpiscale:, x:, y:, where: where(caller_locations(1, 1)))
      Native::Window.set_mode(width, height, settings)
    end

    def self.update_mode(width = (nothing = true) && nil, height = nil, *no_settings, fullscreen: nil, fullscreentype: nil, vsync: nil, msaa: nil,
      stencil: nil, depth: nil, resizable: nil, minwidth: nil, minheight: nil, borderless: nil, centered: nil,
      displayindex: nil, display: nil, highdpi: nil, usedpiscale: nil, refreshrate: nil, x: nil, y: nil
    )
      ArgumentCount.none_after(2, no_settings.all?(&:nil?))
      settings = Native::WindowSettings.new
      w, h = Native::Window.get_window(settings)
      given = [
        fullscreen,
        fullscreentype,
        vsync,
        msaa,
        stencil,
        depth,
        resizable,
        minwidth,
        minheight,
        borderless,
        centered,
        displayindex,
        display,
        highdpi,
        usedpiscale,
        refreshrate,
        x,
        y,
]
      raise "Expected at least one argument" if nothing && given.all?(&:nil?)

      if Lua.number?(width)
        w = Lua.check_integer(width)
        h = Lua.check_integer(height)
      else
        ArgumentCount.none_after(1, height.nil?)
      end
      unless given.all?(&:nil?)
        read_window_settings(settings, fullscreen:, fullscreentype:, vsync:, msaa:, stencil:, depth:, resizable:,
          minwidth:, minheight:, borderless:, centered:, displayindex:, display:, highdpi:, usedpiscale:, x:, y:,
          where: where(caller_locations(1, 1)))
      end
      Native::Window.set_mode(w, h, settings)
    end

    def self.mode
      settings = Native::WindowSettings.new
      width, height = Native::Window.get_window(settings)
      [
        width,
        height,
        Mode.new(
          fullscreentype: settings.fullscreentype.to_sym, fullscreen: settings.fullscreen, vsync: settings.vsync,
          msaa: settings.msaa, stencil: settings.stencil, depth: settings.depth, resizable: settings.resizable,
          minwidth: settings.minwidth, minheight: settings.minheight, borderless: settings.borderless,
          centered: settings.centered, displayindex: settings.displayindex + 1, usedpiscale: settings.usedpiscale,
          refreshrate: settings.refreshrate, x: settings.x, y: settings.y
        ),
]
    end

    def self.desktop_dimensions(displayindex = nil)
      Native::Window.desktop_dimensions(displayindex)
    end

    def self.safe_area
      Native::Window.safe_area
    end

    # readWindowSettings (wrap_Window.cpp:56-128): each setting given
    # replaces the one +settings+ holds, which is the default for set_mode
    # and the window's own for update_mode.
    private_class_method def self.read_window_settings(settings, fullscreen:, fullscreentype:, vsync:, msaa:,
      stencil:, depth:, resizable:, minwidth:, minheight:, borderless:, centered:, displayindex:, display:, highdpi:,
      usedpiscale:, x:, y:, where:
    )
      unless fullscreentype.nil? || settings.set_fullscreentype(EnumName.of(fullscreentype))
        expected = Native::Window.fullscreen_types.map { |name| "'#{name}'" }.join(", ")
        raise ArgumentError, "Invalid fullscreen type '#{fullscreentype}', expected one of: #{expected}"
      end
      settings.fullscreen = flag(fullscreen, settings.fullscreen)
      settings.msaa = integer(msaa, settings.msaa)
      settings.stencil = flag(stencil, settings.stencil)
      settings.resizable = flag(resizable, settings.resizable)
      settings.minwidth = integer(minwidth, settings.minwidth)
      settings.minheight = integer(minheight, settings.minheight)
      settings.borderless = flag(borderless, settings.borderless)
      settings.centered = flag(centered, settings.centered)
      settings.usedpiscale = flag(usedpiscale, settings.usedpiscale)
      settings.depth = depth_of(depth, settings.depth, where)
      settings.displayindex = integer(displayindex, settings.displayindex + 1) - 1
      settings.displayindex = deprecated_display(display, where) - 1 unless display.nil?
      deprecated_highdpi(highdpi, where) unless highdpi.nil?
      settings.vsync = vsync_of(vsync, settings.vsync)
      settings.useposition = !(x.nil? && y.nil?)
      if settings.useposition
        settings.x = Lua.opt_integer(x, 0)
        settings.y = Lua.opt_integer(y, 0)
      end
      settings
    end

    # depth (wrap_Window.cpp:78-86): a number, LÖVE 11's form, marked
    # deprecated, is whether it is not zero; anything else but nil is its
    # truthiness.
    private_class_method def self.depth_of(value, default, where)
      return flag(value, default) unless value.is_a?(Integer) || value.is_a?(Float)

      Deprecation.mark("window.depth number", :field, :replaced, "window.depth boolean field", where:)
      value.to_i != 0
    end

    # display (wrap_Window.cpp:89-96), marked deprecated: the display,
    # counting from 1, which must be a number (luaL_checkinteger).
    private_class_method def self.deprecated_display(value, where)
      Deprecation.mark("window.display", :field, :replaced, "displayindex field", where:)
      Lua.check_integer(value)
    end

    # highdpi (wrap_Window.cpp:98-107), marked deprecated: whether high DPI
    # is allowed, which must be true or false (luax_checkboolean), and which
    # changes only while no window is open, as setHighDPIAllowed does.
    private_class_method def self.deprecated_highdpi(value, where)
      Deprecation.mark("window.highdpi", :field, :replaced, "t.highdpi in Lota.conf", where:)
      case value
      when true, false then Native::Window.set_high_dpi_allowed(value) unless Native::Window.window_open?
      else raise TypeError, "wrong argument type #{value.class} for highdpi (expected true or false)"
      end
    end

    # Where a caller called from (Deprecation.where).
    private_class_method def self.where(locations)
      Deprecation.where(locations)
    end

    # luax_boolflag (src/common/runtime.cpp): the default when nil, else
    # the value's truthiness.
    private_class_method def self.flag(value, default)
      value.nil? ? default : !!value
    end

    # luax_intflag (src/common/runtime.cpp): the default unless a number.
    private_class_method def self.integer(value, default)
      Lua.number(value)&.to_i || default
    end

    # readWindowSettings' vsync: a number, or true for 1 and false for 0;
    # anything else leaves the default.
    private_class_method def self.vsync_of(value, default)
      case value
      when true then 1
      when false then 0
      else Lua.number(value)&.to_i || default
      end
    end

    # SPDX-SnippetEnd

    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib

    #--
    def self.display_count
      Native::Window.display_count
    end

    def self.display_name(index)
      Native::Window.display_name(index).force_encoding(Encoding::UTF_8)
    end

    def self.display_orientation(displayindex = nil)
      Native::Window.display_orientation(displayindex).to_sym
    end

    def self.fullscreen_modes(displayindex = nil)
      Native::Window.fullscreen_modes(displayindex).map do |width, height, refreshrate|
        FullscreenMode.new(width:, height:, refreshrate:)
      end
    end

    def self.fullscreen
      fullscreen, type = Native::Window.fullscreen
      [fullscreen, type.to_sym]
    end

    def self.set_fullscreen(fullscreen, fullscreentype = nil)
      Native::Window.set_fullscreen(fullscreen, fullscreentype && EnumName.of(fullscreentype))
    end

    def self.close
      Deprecation.mark("Lota::Window.close", :function, :noreplacement, where: where(caller_locations(1, 1)))
      Native::Window.close
    end

    def self.position
      Native::Window.position
    end

    def self.position=(position)
      x, y, displayindex, wait_for_sync = ArgumentCount.several(position, 2..4)
      Native::Window.set_position(x, y, displayindex, wait_for_sync.nil? || wait_for_sync)
    end

    def self.icon
      native = Native::Window.icon
      native && Lota::Image::ImageData.__send__(:from_native, native)
    end

    def self.set_icon(imagedata)
      unless imagedata.is_a?(Lota::Image::ImageData)
        raise TypeError, "wrong argument type #{imagedata.class} (expected Lota::Image::ImageData)"
      end

      Native::Window.set_icon(imagedata.__send__(:native))
    end

    def self.vsync
      Native::Window.vsync
    end

    def self.vsync=(vsync)
      value = case vsync
      when true then 1
      when false then 0
      else Lua.check_integer(vsync)
      end
      Native::Window.set_vsync(value)
    end

    def self.display_sleep_enabled?
      Native::Window.display_sleep_enabled?
    end

    def self.display_sleep_enabled=(enable)
      Native::Window.set_display_sleep_enabled(enable)
    end

    def self.focus?
      Native::Window.focus?
    end

    def self.mouse_focus?
      Native::Window.mouse_focus?
    end

    def self.visible?
      Native::Window.visible?
    end

    def self.occluded?
      Native::Window.occluded?
    end

    def self.maximized?
      Native::Window.maximized?
    end

    def self.minimized?
      Native::Window.minimized?
    end

    def self.maximize
      Native::Window.maximize
    end

    def self.minimize
      Native::Window.minimize
    end

    def self.restore
      Native::Window.restore
    end

    def self.focus
      Native::Window.focus
    end

    def self.request_attention(continuous = false)
      Native::Window.request_attention(continuous)
    end

    def self.dpi_scale
      Native::Window.dpi_scale
    end

    def self.native_dpi_scale
      Native::Window.native_dpi_scale
    end

    def self.to_pixels(wx, wy = nil)
      converted = Native::Window.to_pixels(wx, wy)
      wy.nil? ? converted.first : converted
    end

    def self.from_pixels(px, py = nil)
      converted = Native::Window.from_pixels(px, py)
      py.nil? ? converted.first : converted
    end

    def self.system_theme
      Native::Window.system_theme.to_sym
    end

    def self.pointer
      Pointer.at(Native::Window.pointer)
    end

    def self.show_message_box(title, message, buttons_or_type = nil, *options, enterbutton: nil, escapebutton: nil)
      raise ArgumentError, "wrong number of arguments (given #{options.size + 3}, expected 2..5)" if options.size > 2

      if buttons_or_type.is_a?(Array)
        type, attachtowindow = options
        Native::Window.show_message_box_with_buttons(title, message, buttons_or_type, enterbutton, escapebutton,
          type.nil? ? nil : EnumName.of(type), attachtowindow.nil? || !!attachtowindow)
      else
        unless enterbutton.nil? && escapebutton.nil?
          raise ArgumentError, "enterbutton and escapebutton need an Array of buttons"
        end

        raise ArgumentError, "wrong number of arguments (given #{options.size + 3}, expected 2..4)" if options.size > 1

        attachtowindow = options.first
        Native::Window.show_message_box(title, message, buttons_or_type && EnumName.of(buttons_or_type), attachtowindow.nil? || !!attachtowindow)
      end
    end

    def self.show_file_dialog(type, callable = nil, *no_settings, title: nil, acceptlabel: nil, cancellabel: nil, defaultname: nil,
      filters: nil, multiselect: nil, attachtowindow: nil, &block
    )
      ArgumentCount.none_after(2, no_settings.all?(&:nil?))
      data = Native::FileDialogData.new
      unless data.set_type(EnumName.of(type))
        expected = Native::Window.file_dialog_types.map { |name| "'#{name}'" }.join(", ")
        raise ArgumentError, "Invalid file dialog type '#{type}', expected one of: #{expected}"
      end
      callable = file_dialog_callable(callable, block)
      data.title = dialog_string(title, :title)
      data.acceptlabel = dialog_string(acceptlabel, :acceptlabel)
      data.cancellabel = dialog_string(cancellabel, :cancellabel)
      data.defaultname = dialog_string(defaultname, :defaultname)
      dialog_filters(filters).each { |name, pattern| data.add_filter(name, pattern) }
      data.multiselect = dialog_flag(multiselect, :multiselect)
      data.attachtowindow = dialog_flag(attachtowindow, :attachtowindow)
      parameters = Callbacks.parameters(callable)
      Native::Window.show_file_dialog(data, lambda { |files, filter, error|
        callable.call(*Callbacks.declared(parameters, [files, filter, error]))
      })
    end

    # The function w_showFileDialog keeps (luaL_checktype, wrap_Window.cpp:
    # 696): the callable or the block, of which there must be one.
    private_class_method def self.file_dialog_callable(callable, block)
      raise ArgumentError, "wrong number of arguments (given a callable and a block, expected one)" if callable && block

      case (found = callable || block)
      when nil then raise TypeError, "wrong argument type NilClass (expected an object that answers call)"
      else
        raise TypeError, "wrong argument type #{found.class} (expected an object that answers call)" unless found.respond_to?(:call)

        found
      end
    end

    # An option w_showFileDialog reads with luax_checkstring, "" for none,
    # which LÖVE's Window::showFileDialog leaves unset.
    private_class_method def self.dialog_string(value, name)
      case value
      when nil then ""
      when String, Integer, Float then Lua.text(value)
      else raise TypeError, "wrong argument type #{value.class} for #{name} (expected String)"
      end
    end

    # An option w_showFileDialog reads with luax_checkboolean, +false+ for
    # none.
    private_class_method def self.dialog_flag(value, name)
      case value
      when nil then false
      when true, false then value
      else raise TypeError, "wrong argument type #{value.class} for #{name} (expected true or false)"
      end
    end

    # The filters w_showFileDialog reads from a table of names to
    # patterns, each with luax_checkstring, in the Hash's order.
    private_class_method def self.dialog_filters(filters)
      return [] if filters.nil?
      raise TypeError, "wrong argument type #{filters.class} for filters (expected Hash)" unless filters.is_a?(Hash)

      filters.map do |name, pattern|
        [name, pattern].each do |value|
          raise TypeError, "wrong argument type #{value.class} for a filter (expected String)" unless Lua.text?(value)
        end
        [name, pattern]
      end
    end

    # SPDX-SnippetEnd

    #--
    def self.title=(title)
      Native::Window.set_title(title)
    end

    def self.title
      Native::Window.title.force_encoding(Encoding::UTF_8)
    end

    def self.high_dpi_allowed?
      Native::Window.high_dpi_allowed?
    end

    def self.open?
      Native::Window.window_open?
    end
  end
end
