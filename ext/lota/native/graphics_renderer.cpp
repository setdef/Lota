// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// love.graphics' frames and the renderer: presenting, screenshots, and what
// the renderer counts and supports.

#include "native/binding.hpp"
#include "native/errors.hpp"
#include "native/graphics_module.hpp"

#include "common/Exception.h"
#include "common/Object.h"
#include "common/int.h"
#include "common/pixelformat.h"
#include "filesystem/FileData.h"
#include "graphics/Graphics.h"
#include "graphics/Texture.h"
#include "image/FormatHandler.h"
#include "image/ImageData.h"

#include <algorithm>
#include <cctype>
#include <cstddef>
#include <exception>
#include <iostream>
#include <memory>
#include <optional>
#include <span>
#include <string>
#include <utility>

namespace lota::native {

using graphics_module::graphics;
using love::graphics::Graphics;
using love::graphics::Texture;

namespace {

// SPDX-SnippetBegin
// SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
// SPDX-License-Identifier: Zlib
//
// Ported from LÖVE's C++, as cited below, and changed to take its
// arguments from Rice instead of a lua_State.

// The first error a screenshot callback raised during the present under
// way, which present raises once LÖVE's present has returned.
std::exception_ptr &screenshot_error() {
  static std::exception_ptr error;
  return error;
}

// What waits for the next presented frame: a Ruby callable, which the Pin
// keeps from Ruby's garbage collector until then, or, with no callable,
// the name of a file and the format its extension names, as
// ScreenshotFileInfo holds them (wrap_Graphics.cpp:484-488).
struct PendingScreenshot {
  std::optional<Rice::Pin> callable;
  std::string filename;
  love::image::FormatHandler::EncodedFormat format{};
};

// screenshotFileCallback (wrap_Graphics.cpp:490-511): it encodes the frame
// into the save directory, and prints, rather than raises, an error in
// encoding or saving it, as LÖVE does.
void save_screenshot(const PendingScreenshot &pending, const love::image::ImageData &image) {
  try {
    const love::StrongRef<love::filesystem::FileData> saved(
        image.encode(pending.format, pending.filename.c_str(), true), love::Acquire::NORETAIN);
  } catch (const love::Exception &error) {
    std::cout << "Screenshot encoding or saving failed: " << error.what() << std::flush;
  }
}

// A screenshot callback (graphics/Graphics.h:339-346), after
// screenshotFunctionCallback (wrap_Graphics.cpp:462-482): it calls the
// callable with the frame, or saves it to the file, or forgets it when
// there is no frame, which is how LÖVE cancels a capture. LÖVE releases
// the frame after the callback returns (metal/Graphics.mm:1808-1809), so
// the wrapper Ruby gets retains its own reference. An error the callable
// raises waits for present to raise it, rather than unwinding through
// LÖVE's present, which would leave the frame and the remaining captures
// unreleased.
void deliver_screenshot(const Graphics::ScreenshotInfo *info, love::image::ImageData *image,
                        void * /*data*/) {
  if (info == nullptr) {
    return;
  }
  const std::unique_ptr<PendingScreenshot> pending(static_cast<PendingScreenshot *>(info->data));
  if (image == nullptr) {
    return;
  }
  if (!pending->callable) {
    save_screenshot(*pending, *image);
    return;
  }
  try {
    Rice::Object(pending->callable->value()).call("call", image);
  } catch (...) {
    if (!screenshot_error()) {
      screenshot_error() = std::current_exception();
    }
  }
}

// Asks LÖVE for the next presented frame, for +pending+, and forgets it
// when LÖVE refuses, as w_captureScreenshot does (wrap_Graphics.cpp:573-576).
void request_screenshot(std::unique_ptr<PendingScreenshot> pending) {
  Graphics &instance = graphics();
  Graphics::ScreenshotInfo info;
  info.data = pending.release();
  info.callback = &deliver_screenshot;
  try {
    instance.captureScreenshot(info);
  } catch (...) {
    info.callback(&info, nullptr, nullptr);
    throw;
  }
}

// w_captureScreenshot with a function (wrap_Graphics.cpp:529-539): the
// next present calls +callable+ with the frame it shows, as an ImageData.
// The callable arrives by value, as Rice converts it, and is moved, as
// set_renderers moves its Array.
void capture_screenshot(Rice::Object callable) {
  const Rice::Object held = std::move(callable);
  auto pending = std::make_unique<PendingScreenshot>();
  pending->callable.emplace(held.value());
  request_screenshot(std::move(pending));
}

// w_captureScreenshot with a filename (wrap_Graphics.cpp:540-561): the
// next present saves the frame it shows in the format the extension
// names, which LÖVE checks first, ignoring its case.
void capture_screenshot_to_file(const TextOrNumber &filename) {
  std::string ext;
  const std::size_t dotpos = filename.rfind('.');
  if (dotpos != std::string::npos) {
    ext = filename.substr(dotpos + 1);
  }
  std::ranges::transform(ext, ext.begin(),
                         [](unsigned char letter) { return std::tolower(letter); });
  love::image::FormatHandler::EncodedFormat format{};
  if (!love::image::ImageData::getConstant(ext.c_str(), format)) {
    raise_enum_error("encoded image format", love::image::ImageData::getConstants(format), ext);
  }
  auto pending = std::make_unique<PendingScreenshot>();
  pending->filename = filename;
  pending->format = format;
  request_screenshot(std::move(pending));
}

// Sets the field +name+ of a record's Hash to +value+, as lua_setfield
// sets a table's.
template <typename T> void set_field(Rice::Hash &fields, const char *name, T value) {
  fields.call("[]=", Rice::String(name), value);
}

// Sets a field of +fields+ for each of +values+, by the name LÖVE gives
// its index, skipping an index with no name, as LÖVE's loops over an enum
// do.
template <typename Enum, typename T, std::size_t N>
void set_fields(Rice::Hash &fields, const std::span<const T, N> values,
                bool (*name_of)(Enum, const char *&)) {
  int index = 0;
  for (const T value : values) {
    const char *name = nullptr;
    if (name_of(static_cast<Enum>(index++), name)) {
      set_field(fields, name, value);
    }
  }
}

// w_getStats (wrap_Graphics.cpp:3227-3264): the renderer's counts since
// the last present, by LÖVE's field names, each an Integer as the C++
// holds it (rule 14 of doc/contributors/design/translation.md).
Rice::Hash stats() {
  const Graphics::Stats stats = graphics().getStats();
  Rice::Hash fields;
  set_field(fields, "drawcalls", stats.drawCalls);
  set_field(fields, "drawcallsbatched", stats.drawCallsBatched);
  set_field(fields, "canvasswitches", stats.renderTargetSwitches);
  set_field(fields, "shaderswitches", stats.shaderSwitches);
  set_field(fields, "textures", stats.textures);
  set_field(fields, "fonts", stats.fonts);
  set_field(fields, "buffers", stats.buffers);
  set_field(fields, "texturememory", static_cast<long long>(stats.textureMemory));
  set_field(fields, "buffermemory", static_cast<long long>(stats.bufferMemory));
  return fields;
}

// w_getSupported (wrap_Graphics.cpp:3019-3041): whether the renderer has
// each optional feature, by the feature's name.
Rice::Hash supported() {
  const Graphics::Capabilities &caps = graphics().getCapabilities();
  Rice::Hash fields;
  set_fields<Graphics::Feature>(fields, std::span(caps.features), &Graphics::getConstant);
  return fields;
}

// w_getSystemLimits (wrap_Graphics.cpp:3203-3225): each of the renderer's
// limits, by its name, as the double LÖVE holds it.
Rice::Hash system_limits() {
  const Graphics::Capabilities &caps = graphics().getCapabilities();
  Rice::Hash fields;
  set_fields<Graphics::SystemLimit>(fields, std::span(caps.limits), &Graphics::getConstant);
  return fields;
}

// w_getTextureFormats (wrap_Graphics.cpp:3043-3085): whether a texture
// with the given settings can have each pixel format, by the format's
// name. A format is sampled unless +readable+ says otherwise, and by
// default unless it is a depth or stencil format.
Rice::Hash texture_formats(bool rt, bool computewrite, bool shaderatomics,
                           std::optional<bool> readable) {
  Graphics &instance = graphics();
  Rice::Hash fields;
  for (int i = 0; i < static_cast<int>(love::PIXELFORMAT_MAX_ENUM); i++) {
    const auto format = static_cast<love::PixelFormat>(i);
    const char *name = nullptr;
    if (format == love::PIXELFORMAT_UNKNOWN || !love::getConstant(format, name)) {
      continue;
    }
    love::uint32 usage = love::graphics::PIXELFORMATUSAGEFLAGS_NONE;
    if (rt) {
      usage |= love::graphics::PIXELFORMATUSAGEFLAGS_RENDERTARGET;
    }
    if (readable.value_or(!love::isPixelFormatDepthStencil(format))) {
      usage |= love::graphics::PIXELFORMATUSAGEFLAGS_SAMPLE;
    }
    if (computewrite) {
      usage |= love::graphics::PIXELFORMATUSAGEFLAGS_COMPUTEWRITE;
    }
    if (shaderatomics) {
      usage |= love::graphics::PIXELFORMATUSAGEFLAGS_SHADERATOMICS;
    }
    set_field(fields, name, instance.isPixelFormatSupported(format, usage));
  }
  return fields;
}

// w_getTextureTypes (wrap_Graphics.cpp:3167-3189): whether the renderer
// has each type of texture, by the type's name.
Rice::Hash texture_types() {
  const Graphics::Capabilities &caps = graphics().getCapabilities();
  Rice::Hash fields;
  set_fields<love::graphics::TextureType>(fields, std::span(caps.textureTypes),
                                          &Texture::getConstant);
  return fields;
}

// w__getFormats (wrap_Graphics.cpp:3087-3107): whether each pixel format
// that +ignore+ does not leave out is +supported+, by the format's name.
template <typename Supported, typename Ignore>
Rice::Hash pixel_formats(const Supported &supported, const Ignore &ignore) {
  Rice::Hash fields;
  for (int i = 0; i < static_cast<int>(love::PIXELFORMAT_MAX_ENUM); i++) {
    const auto format = static_cast<love::PixelFormat>(i);
    const char *name = nullptr;
    if (format == love::PIXELFORMAT_UNKNOWN || !love::getConstant(format, name) || ignore(format)) {
      continue;
    }
    set_field(fields, name, supported(format));
  }
  return fields;
}

// w_getCanvasFormats (wrap_Graphics.cpp:3109-3148): whether a canvas can
// have each pixel format but the compressed ones. When +readable+ is
// given, as LÖVE's first argument when it is a boolean, the canvas is
// sampled only when it is true; otherwise it is sampled unless its format
// is a depth or stencil format. Lota::Graphics.canvas_formats marks the
// function deprecated, as LÖVE marks it.
Rice::Hash canvas_formats(std::optional<bool> readable) {
  Graphics &instance = graphics();
  return pixel_formats(
      [&instance, readable](love::PixelFormat format) {
        love::uint32 usage = love::graphics::PIXELFORMATUSAGEFLAGS_RENDERTARGET;
        if (readable.value_or(!love::isPixelFormatDepthStencil(format))) {
          usage |= love::graphics::PIXELFORMATUSAGEFLAGS_SAMPLE;
        }
        return instance.isPixelFormatSupported(format, usage);
      },
      [](love::PixelFormat format) { return love::isPixelFormatCompressed(format); });
}

// w_getImageFormats (wrap_Graphics.cpp:3150-3165): whether a texture can
// be sampled in each pixel format an ImageData or a compressed image can
// hold. Lota::Graphics.image_formats marks the function deprecated, as
// LÖVE marks it.
Rice::Hash image_formats() {
  Graphics &instance = graphics();
  return pixel_formats(
      [&instance](love::PixelFormat format) {
        return instance.isPixelFormatSupported(format,
                                               love::graphics::PIXELFORMATUSAGEFLAGS_SAMPLE);
      },
      [](love::PixelFormat format) {
        return !(love::image::ImageData::validPixelFormat(format) ||
                 love::isPixelFormatCompressed(format));
      });
}

// w_present (wrap_Graphics.cpp:177-181). LÖVE passes its lua_State, which
// its screenshot callbacks call back into; deliver_screenshot needs
// nothing from it.
void present() {
  graphics().present(nullptr);
  if (const std::exception_ptr error = std::exchange(screenshot_error(), nullptr)) {
    std::rethrow_exception(error);
  }
}

// SPDX-SnippetEnd

} // namespace

void define_graphics_renderer(const Rice::Module &native) {
  const Rice::Module graphics_module = Rice::define_module_under(native, "Graphics");
  Methods(graphics_module)
      .function("present", &present)
      .function("capture_screenshot", &capture_screenshot, Rice::Arg("callable"))
      .function("capture_screenshot_to_file", &capture_screenshot_to_file, Rice::Arg("filename"))
      .function("stats", &stats)
      .function("supported", &supported)
      .function("system_limits", &system_limits)
      .function("texture_formats", &texture_formats, Rice::Arg("rt"), Rice::Arg("computewrite"),
                Rice::Arg("shaderatomics"), Rice::Arg("readable"))
      .function("texture_types", &texture_types)
      .function("canvas_formats", &canvas_formats, Rice::Arg("readable") = std::optional<bool>())
      .function("image_formats", &image_formats);
}

} // namespace lota::native
