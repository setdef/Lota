// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

#include "native/texture.hpp"

#include "native/binding.hpp"
#include "native/errors.hpp"
#include "native/ruby.hpp"

#include "common/Data.h"
#include "common/Exception.h"
#include "common/Module.h"
#include "common/Object.h"
#include "common/int.h"
#include "common/math.h"
#include "common/pixelformat.h"
#include "data/ByteData.h"
#include "filesystem/FileData.h"
#include "graphics/Buffer.h"
#include "graphics/Graphics.h"
#include "graphics/GraphicsReadback.h"
#include "graphics/Texture.h"
#include "image/CompressedImageData.h"
#include "image/Image.h"
#include "image/ImageData.h"
#include "thread/threads.h"

#include <algorithm>
#include <cstddef>
#include <cstdlib>
#include <optional>
#include <span>
#include <string>
#include <utility>
#include <vector>

namespace lota::native {

using love::graphics::Buffer;
using love::graphics::Graphics;
using love::graphics::Texture;
using love::image::CompressedImageData;
using love::image::ImageData;

namespace {

constexpr const char *MODULE = "Lota::Graphics";

Graphics &graphics() {
  require_main_thread(MODULE);
  auto *instance = love::Module::getInstance<Graphics>(love::Module::M_GRAPHICS);
  if (instance == nullptr) {
    throw love::Exception("%s is not open.", MODULE);
  }
  return *instance;
}

// SPDX-SnippetBegin
// SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
// SPDX-License-Identifier: Zlib

// luax_checkgraphicscreated (wrap_Graphics.cpp:56-61): the module, once
// it has a window to draw in.
Graphics &created_graphics() {
  Graphics &instance = graphics();
  if (!instance.isCreated()) {
    throw love::Exception("%s cannot function without a window.", MODULE);
  }
  return instance;
}

// The element of +elements+ at +index+, or nil past its end, as Lua
// reads a table's missing element (lua_rawgeti).
Rice::Object element(const std::vector<Rice::Object> &elements, std::size_t index) {
  return index < elements.size() ? elements.at(index) : ruby::nil();
}

// --- Texture::Settings, which Lota::Graphics::TextureSettings fills as
// luax_checktexturesettings (wrap_Graphics.cpp:780-892) reads its table.

// luax_checktablefields (common/runtime.h:521-540) of a texture setting:
// LÖVE refuses a name it does not know.
void check_setting_name(const std::string &name) {
  Texture::SettingType setting = Texture::SETTING_MAX_ENUM;
  if (!Texture::getConstant(name.c_str(), setting)) {
    raise_enum_error("texture setting name", name);
  }
}

// The setting "format" (wrap_Graphics.cpp:801-808).
void set_format(Texture::Settings &settings, const std::string &str) {
  if (!love::getConstant(str.c_str(), settings.format)) {
    raise_enum_error("pixel format", str);
  }
}

// The setting "type" (wrap_Graphics.cpp:810-820).
void set_type(Texture::Settings &settings, const std::string &str) {
  if (!Texture::getConstant(str.c_str(), settings.type)) {
    raise_enum_error("texture type", Texture::getConstants(settings.type), str);
  }
}

// The texture type, by its name, which decides whether the settings read
// a layer count (wrap_Graphics.cpp:822-835).
std::string type(const Texture::Settings &settings) {
  const char *str = nullptr;
  Texture::getConstant(settings.type, str);
  return str;
}

// The setting "mipmaps" by its name (wrap_Graphics.cpp:837-848); a
// boolean, which Lota::Graphics::TextureSettings reads as LÖVE does,
// names "manual" or "none".
void set_mipmaps(Texture::Settings &settings, const std::string &str) {
  if (!Texture::getConstant(str.c_str(), settings.mipmaps)) {
    raise_enum_error("Texture mipmap mode", Texture::getConstants(settings.mipmaps), str);
  }
}

// One format of the setting "viewformats" (wrap_Graphics.cpp:858-874).
void add_view_format(Texture::Settings &settings, const std::string &str) {
  love::PixelFormat viewformat = love::PIXELFORMAT_UNKNOWN;
  if (!love::getConstant(str.c_str(), viewformat)) {
    raise_enum_error("pixel format", str);
  }
  settings.viewFormats.push_back(viewformat);
}

// The setting "readable" (wrap_Graphics.cpp:876-879), which LÖVE leaves
// unset unless it is given.
void set_readable(Texture::Settings &settings, bool readable) { settings.readable.set(readable); }

float dpi_scale(const Texture::Settings &settings) { return settings.dpiScale; }

void set_dpi_scale(Texture::Settings &settings, double dpiscale) {
  settings.dpiScale = static_cast<float>(dpiscale);
}

// --- Making textures.

// parseDPIScale (wrap_Graphics.cpp:713-733): a file named like
// "image@2x.png" holds pixels at twice the density, so the texture made
// from it takes a DPI scale of 2. Data that is not a file has no name to
// parse.
void parse_dpi_scale(love::Data *data, float *dpiscale) {
  const auto *file = dynamic_cast<love::filesystem::FileData *>(data);
  if (file == nullptr || dpiscale == nullptr) {
    return;
  }
  const std::string &fname = file->getName();
  const std::size_t namelen = fname.length();
  const std::size_t atpos = fname.rfind('@');
  if (atpos != std::string::npos && atpos + 2 < namelen &&
      (fname.back() == 'x' || fname.back() == 'X')) {
    char *end = nullptr;
    constexpr int base = 10;
    const long density = std::strtol(&fname.at(atpos + 1), &end, base);
    if (end != nullptr && density > 0) {
      *dpiscale = static_cast<float>(density);
    }
  }
}

using ImagePair = std::pair<love::StrongRef<ImageData>, love::StrongRef<CompressedImageData>>;

// getImageData (wrap_Graphics.cpp:735-766) of what Lota::Graphics passes
// for one image: an ImageData or a CompressedImageData as it is, or a
// Data, which Lota::Graphics makes of a file name, a FileData, or other
// Data, as luax_getdata reads them, decoded to an ImageData, or kept
// compressed in a format the image module recognizes. Every caller allows
// compressed images.
ImagePair image_data_of(const Rice::Object &source, float *dpiscale) {
  ImagePair result;
  if (ruby::is_kind_of(source, Rice::Data_Type<ImageData>::klass())) {
    result.first.set(Rice::detail::From_Ruby<ImageData *>().convert(source.value()));
    return result;
  }
  if (ruby::is_kind_of(source, Rice::Data_Type<CompressedImageData>::klass())) {
    result.second.set(Rice::detail::From_Ruby<CompressedImageData *>().convert(source.value()));
    return result;
  }
  if (!ruby::is_kind_of(source, Rice::Data_Type<love::Data>::klass())) {
    ruby::raise_type_error("wrong argument type " + ruby::class_name(source) +
                           " (expected Lota::Image::ImageData)");
  }
  auto *imagemodule = love::Module::getInstance<love::image::Image>(love::Module::M_IMAGE);
  if (imagemodule == nullptr) {
    throw love::Exception("Cannot load images without the love.image module.");
  }
  love::Data *fdata = Rice::detail::From_Ruby<love::Data *>().convert(source.value());
  parse_dpi_scale(fdata, dpiscale);
  if (imagemodule->isCompressed(fdata)) {
    result.second.set(imagemodule->newCompressedData(fdata), love::Acquire::NORETAIN);
  } else {
    result.first.set(imagemodule->newImageData(fdata), love::Acquire::NORETAIN);
  }
  return result;
}

// The images Lota::Graphics passes as an Array, which luaL_checktype
// requires where LÖVE reads a table of tables.
std::vector<Rice::Object> array_elements(const Rice::Object &images) {
  if (!ruby::is_array(images)) {
    ruby::raise_type_error("wrong argument type " + ruby::class_name(images) + " (expected Array)");
  }
  return ruby::elements(Rice::Array(images));
}

// luax_isarrayoftables (common/runtime.cpp:243-252): whether +images+'
// first element is an Array.
bool array_of_arrays(const std::vector<Rice::Object> &images) {
  return !images.empty() && ruby::is_array(images.front());
}

// luax_objlen of an Array, at least 1, as LÖVE counts a table of images
// (wrap_Graphics.cpp:965, 1123, and 1200).
std::size_t image_count(const std::vector<Rice::Object> &images) {
  return std::max<std::size_t>(1, images.size());
}

int index_of(std::size_t index) { return static_cast<int>(index); }

// The image +pair+ holds, set at +slice+ and +mipmap+: an ImageData, or a
// compressed image's first slice, as w_newTexture and its kin set each
// image of a table of tables.
void set_slice(Texture::Slices &slices, int slice, int mipmap, const ImagePair &pair) {
  if (pair.first.get() != nullptr) {
    slices.set(slice, mipmap, pair.first);
  } else {
    slices.set(slice, mipmap, pair.second->getSlice(0, 0));
  }
}

// One image of a list that is not a table of tables: an ImageData at
// +slice+, or every mipmap of a compressed image there, as w_newTexture
// and its kin add one (wrap_Graphics.cpp:1166-1170).
void add_slice(Texture::Slices &slices, const Texture::Settings &settings, int slice,
               const ImagePair &pair) {
  if (pair.first.get() != nullptr) {
    slices.set(slice, 0, pair.first);
  } else {
    slices.add(pair.second, slice, 0, false, settings.mipmaps != Texture::MIPMAPS_NONE);
  }
}

// One image that holds every slice: an ImageData's +slices+, which the
// image module cuts from it, or every slice and mipmap of a compressed
// image (wrap_Graphics.cpp:1038-1050 and 1241-1254).
void add_whole(Texture::Slices &slices, const Texture::Settings &settings,
               const std::vector<love::StrongRef<ImageData>> &cut, const ImagePair &pair) {
  if (pair.first.get() != nullptr) {
    for (std::size_t i = 0; i < cut.size(); i++) {
      slices.set(index_of(i), 0, cut.at(i));
    }
  } else {
    slices.add(pair.second, 0, 0, true, settings.mipmaps != Texture::MIPMAPS_NONE);
  }
}

// One Array of a table of tables, each image at +outer+ and its own index,
// as +place+ sets it: a face's or a layer's mipmaps, or a mipmap's layers.
template <typename Place>
void set_each(const Rice::Object &images, float *autodpiscale, bool first, const Place &place) {
  const std::vector<Rice::Object> inner = array_elements(images);
  const std::size_t count = image_count(inner);
  for (std::size_t i = 0; i < count; i++) {
    place(index_of(i), image_data_of(element(inner, i), first && i == 0 ? autodpiscale : nullptr));
  }
}

// w__pushNewTexture (wrap_Graphics.cpp:768-778): the texture, whose one
// reference goes to the Ruby wrapper.
Texture *push_new_texture(const Texture::Slices *slices, const Texture::Settings &settings) {
  return graphics().newTexture(settings, slices);
}

// w_newCanvas (wrap_Graphics.cpp:894-934) of the settings
// Lota::Graphics::Canvas.new reads: at the screen's DPI scale unless they
// set one.
Texture *new_canvas(Texture::Settings &settings, bool dpiscaleset) {
  Graphics &instance = created_graphics();
  if (!dpiscaleset) {
    settings.dpiScale = static_cast<float>(instance.getScreenDPIScale());
  }
  return instance.newTexture(settings);
}

// The screen's size, which w_newCanvas makes a canvas unless told
// otherwise (wrap_Graphics.cpp:910-911).
Rice::Array canvas_size() {
  Graphics &instance = created_graphics();
  Rice::Array size;
  size.push(instance.getWidth(), false);
  size.push(instance.getHeight(), false);
  return size;
}

// w_newTexture and its kin given a width and a height
// (wrap_Graphics.cpp:942-958, 1027-1032, 1115-1121, and 1192-1198): a
// texture with no pixels yet.
Texture *new_empty_texture(const Texture::Settings &settings) {
  created_graphics();
  return push_new_texture(nullptr, settings);
}

// w_newTexture given images (wrap_Graphics.cpp:959-993): one image, or an
// Array of them, one mipmap each.
Texture *new_texture(Texture::Settings &settings, bool dpiscaleset, Rice::Object given_images) {
  const Rice::Object images = std::move(given_images);
  created_graphics();
  Texture::Slices slices(love::graphics::TEXTURE_2D);
  float *autodpiscale = dpiscaleset ? nullptr : &settings.dpiScale;

  if (ruby::is_array(images)) {
    set_each(images, autodpiscale, true,
             [&slices](int mip, const ImagePair &data) { set_slice(slices, 0, mip, data); });
  } else {
    const ImagePair data = image_data_of(images, autodpiscale);
    if (data.first.get() != nullptr) {
      slices.set(0, 0, data.first);
    } else {
      slices.add(data.second, 0, 0, false, settings.mipmaps != Texture::MIPMAPS_NONE);
    }
  }
  return push_new_texture(&slices, settings);
}

// w_newCubeTexture's Array of images that is not a table of tables
// (wrap_Graphics.cpp:1075-1102): each a face or, once one is not square,
// a mipmap of all six, whose faces the image module cuts from it. LÖVE
// sets each face of that mipmap from the face its index names (line
// 1091), and so does Lota, which raises where that face is past the six.
void add_cube_list(Texture::Slices &slices, const Texture::Settings &settings,
                   const std::vector<Rice::Object> &images, float *autodpiscale) {
  auto *imagemodule = love::Module::getInstance<love::image::Image>(love::Module::M_IMAGE);
  bool usemipmaps = false;
  for (std::size_t i = 0; i < images.size(); i++) {
    const ImagePair data = image_data_of(images.at(i), i == 0 ? autodpiscale : nullptr);
    if (data.first.get() == nullptr) {
      slices.add(data.second, index_of(i), 0, false, settings.mipmaps != Texture::MIPMAPS_NONE);
    } else if (usemipmaps || data.first->getWidth() != data.first->getHeight()) {
      usemipmaps = true;
      const std::vector<love::StrongRef<ImageData>> faces = imagemodule->newCubeFaces(data.first);
      for (std::size_t face = 0; face < faces.size(); face++) {
        slices.set(index_of(face), index_of(i), faces.at(i));
      }
    } else {
      slices.set(index_of(i), 0, data.first);
    }
  }
}

// w_newCubeTexture given images (wrap_Graphics.cpp:1033-1107): one image
// that holds all six faces, six faces each an Array of mipmaps, or an
// Array of images, as add_cube_list reads them.
Texture *new_cube_texture(Texture::Settings &settings, bool dpiscaleset,
                          Rice::Object given_images) {
  const Rice::Object images = std::move(given_images);
  created_graphics();
  Texture::Slices slices(love::graphics::TEXTURE_CUBE);
  float *autodpiscale = dpiscaleset ? nullptr : &settings.dpiScale;
  auto *imagemodule = love::Module::getInstance<love::image::Image>(love::Module::M_IMAGE);

  if (!ruby::is_array(images)) {
    const ImagePair data = image_data_of(images, autodpiscale);
    const std::vector<love::StrongRef<ImageData>> faces =
        data.first.get() != nullptr ? imagemodule->newCubeFaces(data.first)
                                    : std::vector<love::StrongRef<ImageData>>();
    add_whole(slices, settings, faces, data);
    return push_new_texture(&slices, settings);
  }

  const std::vector<Rice::Object> list = ruby::elements(Rice::Array(images));
  if (!array_of_arrays(list)) {
    add_cube_list(slices, settings, list, autodpiscale);
    return push_new_texture(&slices, settings);
  }

  constexpr std::size_t cube_faces = 6;
  if (list.size() != cube_faces) {
    throw love::Exception("Cubemap images must have 6 faces.");
  }
  for (std::size_t face = 0; face < list.size(); face++) {
    set_each(list.at(face), autodpiscale, face == 0,
             [&slices, face](int mip, const ImagePair &data) {
               set_slice(slices, index_of(face), mip, data);
             });
  }
  return push_new_texture(&slices, settings);
}

// w_newArrayTexture given images (wrap_Graphics.cpp:1122-1173): an Array
// of layers, each an image or an Array of its mipmaps, or one image.
Texture *new_array_texture(Texture::Settings &settings, bool dpiscaleset,
                           Rice::Object given_images) {
  const Rice::Object images = std::move(given_images);
  created_graphics();
  Texture::Slices slices(love::graphics::TEXTURE_2D_ARRAY);
  float *autodpiscale = dpiscaleset ? nullptr : &settings.dpiScale;

  if (!ruby::is_array(images)) {
    const ImagePair data = image_data_of(images, autodpiscale);
    add_whole(slices, settings,
              data.first.get() != nullptr ? std::vector{data.first}
                                          : std::vector<love::StrongRef<ImageData>>(),
              data);
    return push_new_texture(&slices, settings);
  }

  const std::vector<Rice::Object> list = ruby::elements(Rice::Array(images));
  const bool tables = array_of_arrays(list);
  const std::size_t tlen = image_count(list);
  for (std::size_t slice = 0; slice < tlen; slice++) {
    if (tables) {
      set_each(element(list, slice), autodpiscale, slice == 0,
               [&slices, slice](int mip, const ImagePair &data) {
                 set_slice(slices, index_of(slice), mip, data);
               });
    } else {
      add_slice(slices, settings, index_of(slice),
                image_data_of(element(list, slice), slice == 0 ? autodpiscale : nullptr));
    }
  }
  return push_new_texture(&slices, settings);
}

// w_newVolumeTexture given images (wrap_Graphics.cpp:1199-1257): an Array
// of layers, an Array of mipmaps each an Array of layers, or one image
// that holds every layer, which the image module cuts from it.
Texture *new_volume_texture(Texture::Settings &settings, bool dpiscaleset,
                            Rice::Object given_images) {
  const Rice::Object images = std::move(given_images);
  created_graphics();
  auto *imagemodule = love::Module::getInstance<love::image::Image>(love::Module::M_IMAGE);
  Texture::Slices slices(love::graphics::TEXTURE_VOLUME);
  float *autodpiscale = dpiscaleset ? nullptr : &settings.dpiScale;

  if (!ruby::is_array(images)) {
    const ImagePair data = image_data_of(images, autodpiscale);
    const std::vector<love::StrongRef<ImageData>> layers =
        data.first.get() != nullptr ? imagemodule->newVolumeLayers(data.first)
                                    : std::vector<love::StrongRef<ImageData>>();
    add_whole(slices, settings, layers, data);
    return push_new_texture(&slices, settings);
  }

  const std::vector<Rice::Object> list = ruby::elements(Rice::Array(images));
  const bool tables = array_of_arrays(list);
  const std::size_t tlen = image_count(list);
  for (std::size_t outer = 0; outer < tlen; outer++) {
    if (tables) {
      set_each(element(list, outer), autodpiscale, outer == 0,
               [&slices, outer](int slice, const ImagePair &data) {
                 set_slice(slices, slice, index_of(outer), data);
               });
    } else {
      add_slice(slices, settings, index_of(outer),
                image_data_of(element(list, outer), outer == 0 ? autodpiscale : nullptr));
    }
  }
  return push_new_texture(&slices, settings);
}

// --- Reading a texture.

// lua_isnoneornil of an argument Lota::Graphics passes in an Array.
bool none_or_nil(const std::vector<Rice::Object> &arguments, std::size_t index) {
  return ruby::is_nil(element(arguments, index));
}

// luaL_checkinteger and luaL_optinteger of an argument in an Array:
// Rice converts it as LÖVE truncates a number to an int.
int integer_at(const std::vector<Rice::Object> &arguments, std::size_t index) {
  return Rice::detail::From_Ruby<int>().convert(element(arguments, index).value());
}

int optional_integer_at(const std::vector<Rice::Object> &arguments, std::size_t index,
                        int fallback) {
  return none_or_nil(arguments, index) ? fallback : integer_at(arguments, index);
}

// w__optMipmap (wrap_Texture.cpp:38-51): the mipmap +mipmap+ names,
// counting from 1 as Lua does, or the first when nil.
int mipmap_of(const Texture &texture, std::optional<int> mipmap) {
  if (!mipmap.has_value()) {
    return 0;
  }
  const int index = *mipmap - 1;
  if (index < 0 || index >= texture.getMipmapCount()) {
    throw love::Exception("Invalid mipmap index: %d", index + 1);
  }
  return index;
}

// Texture:getWidth, getHeight, getDepth, getPixelWidth, and
// getPixelHeight (wrap_Texture.cpp:53-124), of the first mipmap or the one
// given.
int texture_width(const Texture &texture, std::optional<int> mipmap) {
  require_main_thread(MODULE);
  return texture.getWidth(mipmap_of(texture, mipmap));
}

int texture_height(const Texture &texture, std::optional<int> mipmap) {
  require_main_thread(MODULE);
  return texture.getHeight(mipmap_of(texture, mipmap));
}

int texture_depth(const Texture &texture, std::optional<int> mipmap) {
  require_main_thread(MODULE);
  return texture.getDepth(mipmap_of(texture, mipmap));
}

int texture_pixel_width(const Texture &texture, std::optional<int> mipmap) {
  require_main_thread(MODULE);
  return texture.getPixelWidth(mipmap_of(texture, mipmap));
}

int texture_pixel_height(const Texture &texture, std::optional<int> mipmap) {
  require_main_thread(MODULE);
  return texture.getPixelHeight(mipmap_of(texture, mipmap));
}

// Graphics::readbackTexture (Graphics.cpp:506-517) into +dest+, an
// ImageData wider than +rect+, which LÖVE's OpenGL backend reads nothing
// into where OpenGL has glGetTextureSubImage (opengl/OpenGL.cpp:1312-1316),
// as Mesa's OpenGL 4.5 does. Its immediate readback writes
// straight into the ImageData's rows (opengl/GraphicsReadback.cpp:63-75)
// with GL_PACK_ROW_LENGTH set to the ImageData's width, but tells
// glGetTextureSubImage that the memory holds only rect.w by rect.h
// pixels (opengl/Texture.cpp:488-503), so a wider ImageData's rows reach
// past that size, and OpenGL refuses the read with GL_INVALID_OPERATION,
// "bufSize is too small" (Mesa 23.2, src/mesa/main/texgetimage.c,
// pbo_error_check, and src/mesa/main/pbo.c, _mesa_validate_pbo_access),
// leaving the ImageData as it was. glReadPixels, which LÖVE uses without
// OpenGL 4.5, as on macOS, takes no size and reads the rows. This reads
// the rectangle into an ImageData of its own size, which the size LÖVE
// gives glGetTextureSubImage fits, after the checks LÖVE makes before it
// reads (GraphicsReadback.cpp:57-99), then makes the checks of +dest+
// that follow them (lines 101-111), and copies the rows to where LÖVE's
// readback puts them (lines 136-145) as its asynchronous readback copies
// them (lines 186-204). +dest+ comes back retained, as
// Graphics::readbackTexture returns it.
ImageData *readback_into_wider(Graphics &instance, Texture *t, int slice, int mipmap,
                               const love::Rect &rect, ImageData *dest, int destx, int desty) {
  love::StrongRef<ImageData> read;
  read.set(instance.readbackTexture(t, slice, mipmap, rect, nullptr, 0, 0),
           love::Acquire::NORETAIN);

  const love::PixelFormat format = love::getLinearPixelFormat(t->getPixelFormat());
  if (love::getLinearPixelFormat(dest->getFormat()) != format) {
    throw love::Exception(
        "Destination ImageData pixel format must match the source Texture's format.");
  }
  if (destx < 0 || desty < 0) {
    throw love::Exception("Invalid destination ImageData x/y coordinates.");
  }
  if (destx + rect.w > dest->getWidth() || desty + rect.h > dest->getHeight()) {
    throw love::Exception(
        "The specified rectangle does not fit within the destination ImageData's dimensions.");
  }

  const love::thread::Lock lock(dest->getMutex());
  const std::size_t stride = love::getPixelFormatUncompressedRowSize(format, dest->getWidth());
  const std::size_t rowsize = love::getPixelFormatUncompressedRowSize(format, rect.w);
  const std::size_t offset =
      love::getPixelFormatUncompressedRowSize(format, (desty * dest->getWidth()) + destx);
  const std::span<const char> source(static_cast<const char *>(read->getData()), read->getSize());
  const std::span<char> target(static_cast<char *>(dest->getData()), dest->getSize());
  const auto rows = static_cast<std::size_t>(rect.h);
  for (std::size_t row = 0; row < rows; ++row) {
    std::ranges::copy(source.subspan(row * rowsize, rowsize),
                      target.subspan(offset + (row * stride), rowsize).begin());
  }
  dest->retain();
  return dest;
}

// What w_readbackTexture and w_readbackTextureAsync (wrap_Graphics.cpp:
// 2432-2510) read after the texture, as Lota::Graphics passes it: the
// slice, counting from 1, which a texture that is not 2D needs; the mipmap,
// counting from 1; a rectangle of x, y, width, and height; and an
// ImageData to read into, at a position.
struct Readback {
  int slice = 0;
  int mipmap = 0;
  love::Rect rect{};
  ImageData *dest = nullptr;
  int destx = 0;
  int desty = 0;
};

Readback readback_of(const Texture *t, const std::vector<Rice::Object> &given) {
  Readback read;
  if (t->getTextureType() != love::graphics::TEXTURE_2D) {
    read.slice = integer_at(given, 0) - 1;
  } else if (!none_or_nil(given, 0) && !ruby::is_numeric(element(given, 0))) {
    ruby::raise_type_error("wrong argument type " + ruby::class_name(element(given, 0)) +
                           " for slice (expected Integer or nil)");
  }

  read.mipmap = optional_integer_at(given, 1, 1) - 1;

  read.rect.w = t->getPixelWidth(read.mipmap);
  read.rect.h = t->getPixelHeight(read.mipmap);
  constexpr std::size_t rect_index = 2;
  if (!none_or_nil(given, rect_index)) {
    read.rect.x = integer_at(given, rect_index);
    read.rect.y = integer_at(given, rect_index + 1);
    read.rect.w = integer_at(given, rect_index + 2);
    read.rect.h = integer_at(given, rect_index + 3);
  }

  constexpr std::size_t dest_index = 6;
  if (!none_or_nil(given, dest_index)) {
    read.dest = Rice::detail::From_Ruby<ImageData *>().convert(element(given, dest_index).value());
    read.destx = optional_integer_at(given, dest_index + 1, 0);
    read.desty = optional_integer_at(given, dest_index + 2, 0);
  }
  return read;
}

// w_readbackTexture (wrap_Graphics.cpp:2432-2470) of the arguments after
// the texture, as readback_of reads them. The new ImageData's one
// reference goes to the Ruby wrapper; read into one given, it is that
// one, which LÖVE retains as it returns it.
ImageData *readback_texture(Texture *t, Rice::Array arguments) {
  const Rice::Array moved = std::move(arguments);
  const std::vector<Rice::Object> given = ruby::elements(moved);
  Graphics &instance = graphics();
  const Readback read = readback_of(t, given);

  if (read.dest != nullptr && read.dest->getWidth() != read.rect.w) {
    return readback_into_wider(instance, t, read.slice, read.mipmap, read.rect, read.dest,
                               read.destx, read.desty);
  }
  return instance.readbackTexture(t, read.slice, read.mipmap, read.rect, read.dest, read.destx,
                                  read.desty);
}

// w_readbackTextureAsync (wrap_Graphics.cpp:2472-2510) of the arguments
// after the texture, as readback_of reads them: a readback that copies the
// pixels once the graphics card has drawn them, into an ImageData of its
// own or the one given, row by row (GraphicsReadback.cpp:186-204), so a
// wider ImageData needs none of readback_texture's help. Graphics keeps a
// reference to it until it completes; the one it is made with goes to the
// Ruby wrapper.
love::graphics::GraphicsReadback *readback_texture_async(Texture *t, Rice::Array arguments) {
  const Rice::Array moved = std::move(arguments);
  const std::vector<Rice::Object> given = ruby::elements(moved);
  Graphics &instance = graphics();
  const Readback read = readback_of(t, given);
  return instance.readbackTextureAsync(t, read.slice, read.mipmap, read.rect, read.dest, read.destx,
                                       read.desty);
}

// GraphicsReadback:getBufferData and getImageData
// (wrap_GraphicsReadback.cpp:64-76): what the readback read, or nil until
// it completes (GraphicsReadback.cpp:121-133); a texture's readback has no
// ByteData, and a buffer's no ImageData.
love::data::ByteData *readback_buffer_data(const love::graphics::GraphicsReadback &readback) {
  require_main_thread(MODULE);
  return readback.getBufferData();
}

ImageData *readback_image_data(const love::graphics::GraphicsReadback &readback) {
  require_main_thread(MODULE);
  return readback.getImageData();
}

// Texture:newImageData (wrap_Texture.cpp:426-457) of the arguments after
// the texture, as Lota::Graphics::Texture#new_image_data passes them: the
// slice, counting from 1, read only for a texture that is not 2D; the
// mipmap, counting from 1; and a rectangle of x, y, width, and height.
// Lota::Graphics::Texture#new_image_data marks it deprecated, as LÖVE
// marks it. The new ImageData's one reference goes to the Ruby wrapper.
ImageData *texture_new_image_data(Texture &t, Rice::Array arguments) {
  const Rice::Array moved = std::move(arguments);
  const std::vector<Rice::Object> given = ruby::elements(moved);
  Graphics &instance = graphics();

  int slice = 0;
  if (t.getTextureType() != love::graphics::TEXTURE_2D) {
    slice = integer_at(given, 0) - 1;
  }

  const int mipmap = optional_integer_at(given, 1, 1) - 1;

  love::Rect rect = {.x = 0, .y = 0, .w = t.getPixelWidth(mipmap), .h = t.getPixelHeight(mipmap)};
  constexpr std::size_t rect_index = 2;
  if (!none_or_nil(given, rect_index)) {
    rect.x = integer_at(given, rect_index);
    rect.y = integer_at(given, rect_index + 1);
    rect.w = integer_at(given, rect_index + 2);
    rect.h = integer_at(given, rect_index + 3);
  }

  return instance.readbackTexture(&t, slice, mipmap, rect, nullptr, 0, 0);
}

// w_newTextureView (wrap_Graphics.cpp:1296-1354) of +base+ and its
// settings, as Lota::Graphics::TextureView.new passes them in an Array,
// each nil when not given: the pixel format, the texture type, the first
// mipmap and the first layer, each counting from 1, the counts of
// mipmaps and layers, and the debug name. The view's one reference goes
// to the Ruby wrapper.
Texture *new_texture_view(Texture *base, Rice::Array settings) {
  const Rice::Array moved = std::move(settings);
  const std::vector<Rice::Object> given = ruby::elements(moved);
  Texture::ViewSettings view;

  if (!none_or_nil(given, 0)) {
    const std::string str = Rice::String(element(given, 0).value()).str();
    if (!love::getConstant(str.c_str(), view.format.value)) {
      raise_enum_error("pixel format", str);
    }
    view.format.hasValue = true;
  }

  if (!none_or_nil(given, 1)) {
    const std::string str = Rice::String(element(given, 1).value()).str();
    if (!Texture::getConstant(str.c_str(), view.type.value)) {
      raise_enum_error("texture type", Texture::getConstants(view.type.value), str);
    }
    view.type.hasValue = true;
  }

  constexpr std::size_t mipmapstart = 2;
  if (!none_or_nil(given, mipmapstart)) {
    view.mipmapStart.set(integer_at(given, mipmapstart) - 1);
  }
  constexpr std::size_t mipmapcount = 3;
  if (!none_or_nil(given, mipmapcount)) {
    view.mipmapCount.set(integer_at(given, mipmapcount));
  }
  constexpr std::size_t layerstart = 4;
  if (!none_or_nil(given, layerstart)) {
    view.layerStart.set(integer_at(given, layerstart) - 1);
  }
  constexpr std::size_t layers = 5;
  if (!none_or_nil(given, layers)) {
    view.layerCount.set(integer_at(given, layers));
  }
  constexpr std::size_t debugname = 6;
  if (!none_or_nil(given, debugname)) {
    view.debugName = Rice::String(element(given, debugname).value()).str();
  }

  return graphics().newTextureView(base, view);
}

// Texture:getViewFormats (wrap_Texture.cpp:303-319): the names of the
// pixel formats the texture's viewformats setting listed, in its order.
Rice::Array texture_view_formats(const Texture &texture) {
  require_main_thread(MODULE);
  const std::vector<love::PixelFormat> &formats = texture.getViewFormats();
  Rice::Array names = ruby::array_with_room(formats.size());
  for (const love::PixelFormat format : formats) {
    const char *str = nullptr;
    if (!love::getConstant(format, str)) {
      throw love::Exception("Unknown pixel format.");
    }
    names.push(Rice::String(str), false);
  }
  return names;
}

// Texture:replacePixels with an ImageData or a CompressedImageData
// (wrap_Texture.cpp:375-428), and the arguments after it, as
// Lota::Graphics::Texture#replace_pixels passes them: the slice, counting
// from 1, which a texture that is not 2D needs; the mipmap, counting from
// 1; a position; whether to make the mipmaps again, which a texture with
// mipmaps "auto" does unless told not to; and, for compressed data with
// more than one mipmap, which of them to copy, counting from 1.
void texture_replace_pixels(Texture &t, Rice::Object source_given, Rice::Object arguments) {
  const Rice::Object source = std::move(source_given);
  const Rice::Array moved(std::move(arguments));
  require_main_thread(MODULE);
  const std::vector<Rice::Object> given = ruby::elements(moved);
  int slice = 0;
  int x = 0;
  int y = 0;
  bool reloadmipmaps = t.getMipmapsMode() == Texture::MIPMAPS_AUTO;

  if (t.getTextureType() != love::graphics::TEXTURE_2D) {
    slice = integer_at(given, 0) - 1;
  }

  const int dstmip = optional_integer_at(given, 1, 1) - 1;

  constexpr std::size_t position_index = 2;
  if (!none_or_nil(given, position_index)) {
    x = integer_at(given, position_index);
    y = integer_at(given, position_index + 1);

    constexpr std::size_t reload_index = 4;
    if (reloadmipmaps && !none_or_nil(given, reload_index)) {
      reloadmipmaps = ruby::truthy(element(given, reload_index));
    }
  }

  if (ruby::is_kind_of(source, Rice::Data_Type<CompressedImageData>::klass())) {
    CompressedImageData *cid =
        Rice::detail::From_Ruby<CompressedImageData *>().convert(source.value());
    constexpr std::size_t srcmip_index = 5;
    int srcmip = 0;
    if (cid->getMipmapCount() > 1) {
      srcmip = integer_at(given, srcmip_index) - 1;
    }
    if (srcmip < 0 || srcmip >= cid->getMipmapCount()) {
      throw love::Exception("Invalid source mipmap level.");
    }
    t.replacePixels(cid->getSlice(0, srcmip), slice, dstmip, x, y, reloadmipmaps);
    return;
  }

  t.replacePixels(Rice::detail::From_Ruby<ImageData *>().convert(source.value()), slice, dstmip, x,
                  y, reloadmipmaps);
}

// --- Drawing into textures.

// luax_checktexture of an argument Lota::Graphics passes: a Texture, or a
// TypeError, as LÖVE raises one.
Texture *texture_at(const Rice::Object &argument) {
  if (!ruby::is_kind_of(argument, Rice::Data_Type<Texture>::klass())) {
    ruby::raise_type_error("wrong argument type " + ruby::class_name(argument) +
                           " (expected Lota::Graphics::Texture)");
  }
  return Rice::detail::From_Ruby<Texture *>().convert(argument.value());
}

// The render targets set, or the window when the first is none
// (wrap_Graphics.cpp:375-380).
void set_render_targets(Graphics &instance, const Graphics::RenderTargets &targets) {
  if (targets.getFirstTarget().texture != nullptr) {
    instance.setRenderTargets(targets);
  } else {
    instance.setRenderTarget();
  }
}

// w_setCanvas with no argument or nil (wrap_Graphics.cpp:289-294): draw to
// the window again.
void reset_canvas() { graphics().setRenderTarget(); }

// w_setCanvas with textures as its arguments (wrap_Graphics.cpp:351-373),
// as Lota::Graphics.set_canvas passes them: textures, each 2D one
// optionally followed by its mipmap, counting from 1, or one texture that
// is not 2D followed by its slice and optionally its mipmap.
void set_canvas(Rice::Array arguments) {
  const Rice::Array moved = std::move(arguments);
  const std::vector<Rice::Object> given = ruby::elements(moved);
  Graphics &instance = graphics();
  Graphics::RenderTargets targets;

  for (std::size_t i = 0; i < given.size(); i++) {
    Graphics::RenderTarget target(texture_at(given.at(i)), 0);
    const love::graphics::TextureType type = target.texture->getTextureType();

    if (i == 0 && type != love::graphics::TEXTURE_2D) {
      target.slice = integer_at(given, i + 1) - 1;
      target.mipmap = optional_integer_at(given, i + 2, 1) - 1;
      targets.colors.push_back(target);
      break;
    }
    if (type == love::graphics::TEXTURE_2D && ruby::is_numeric(element(given, i + 1))) {
      target.mipmap = optional_integer_at(given, i + 1, 1) - 1;
      i++;
    }

    if (i > 0 && type != love::graphics::TEXTURE_2D) {
      throw love::Exception("This variant of setCanvas only supports 2D texture types.");
    }

    targets.colors.push_back(target);
  }

  set_render_targets(instance, targets);
}

// Where a render target, as Lota::Graphics.set_canvas passes it, has its
// layer and its face, after its texture.
constexpr std::size_t TARGET_LAYER = 1;
constexpr std::size_t TARGET_FACE = 2;

// An integer field of a render target, which LÖVE requires
// (luax_checkintflag, common/runtime.cpp:362-377), as
// Lota::Graphics.set_canvas passes it at +index+, or nil.
int check_int_field(const std::vector<Rice::Object> &fields, std::size_t index,
                    const std::string &name) {
  if (!ruby::is_numeric(element(fields, index))) {
    ruby::raise_argument_error("expected integer field '" + name + "' in table");
  }
  return integer_at(fields, index);
}

// The slice checkRenderTarget gives a target when the vertex shader does
// not choose its layer: an array or volume texture's needs its +layer+,
// and a cube's its +face+.
int named_slice(love::graphics::TextureType type, const std::vector<Rice::Object> &fields) {
  if (type == love::graphics::TEXTURE_2D_ARRAY || type == love::graphics::TEXTURE_VOLUME) {
    return check_int_field(fields, TARGET_LAYER, "layer") - 1;
  }
  return type == love::graphics::TEXTURE_CUBE ? check_int_field(fields, TARGET_FACE, "face") - 1
                                              : 0;
}

// What checkRenderTarget refuses when the vertex shader chooses each
// target's layer: a +layer+ given for an array or cube texture
// (luax_checkunsetflag, common/runtime.cpp:379-387), and a volume texture.
void check_every_layer(love::graphics::TextureType type, const std::vector<Rice::Object> &fields) {
  if (type == love::graphics::TEXTURE_VOLUME) {
    throw love::Exception("can only bind single layer of volume texture");
  }
  if (type != love::graphics::TEXTURE_2D && !ruby::is_nil(element(fields, TARGET_LAYER))) {
    ruby::raise_argument_error("expected field 'layer' to be unset in table");
  }
}

// checkRenderTarget (wrap_Graphics.cpp:257-285) of a target as
// Lota::Graphics.set_canvas passes it: an Array of the texture, its layer,
// its face, and its mipmap, each counting from 1 and nil when not given.
// With +shaderlayer+ the target is every layer of the texture. The mipmap
// is the first unless given.
Graphics::RenderTarget render_target_of(const Rice::Object &target, bool shaderlayer) {
  const std::vector<Rice::Object> fields = array_elements(target);
  Graphics::RenderTarget rt(texture_at(element(fields, 0)), 0);
  const love::graphics::TextureType type = rt.texture->getTextureType();
  constexpr std::size_t mipmap = 3;
  if (shaderlayer) {
    check_every_layer(type, fields);
  } else {
    rt.slice = named_slice(type, fields);
  }
  rt.mipmap = (ruby::is_numeric(element(fields, mipmap)) ? integer_at(fields, mipmap) : 1) - 1;
  return rt;
}

// w_setCanvas with a table of targets and its options
// (wrap_Graphics.cpp:296-350), as Lota::Graphics.set_canvas passes them in
// one Array: the targets, an Array of 2D textures, or of targets as
// render_target_of reads them; depthstencil, a texture, a target, or a
// boolean that asks for a temporary depth and stencil buffer; depth and
// stencil, each of which asks for a temporary buffer of its own when
// depthstencil does not give one; and shaderlayer, which draws to every
// layer of each target, the vertex shader choosing which.
void set_canvas_with_options(Rice::Array arguments) {
  const Rice::Array moved = std::move(arguments);
  const std::vector<Rice::Object> given = ruby::elements(moved);
  const Rice::Object depthstencil = element(given, 1);
  Graphics &instance = graphics();
  Graphics::RenderTargets targets;

  const std::vector<Rice::Object> colors = array_elements(element(given, 0));
  const bool table_of_tables = !colors.empty() && ruby::is_array(colors.front());
  targets.shaderLayer = ruby::truthy(element(given, 4));
  for (const Rice::Object &color : colors) {
    if (table_of_tables) {
      targets.colors.push_back(render_target_of(color, targets.shaderLayer));
      continue;
    }
    targets.colors.emplace_back(texture_at(color), 0);
    if (targets.colors.back().texture->getTextureType() != love::graphics::TEXTURE_2D &&
        !targets.shaderLayer) {
      throw love::Exception("Non-2D textures must use the table-of-tables variant of setCanvas.");
    }
  }

  const love::uint32 tempdepthflag = Graphics::TEMPORARY_RT_DEPTH;
  const love::uint32 tempstencilflag = Graphics::TEMPORARY_RT_STENCIL;

  if (ruby::is_array(depthstencil)) {
    targets.depthStencil = render_target_of(depthstencil, targets.shaderLayer);
  } else if (ruby::is_boolean(depthstencil)) {
    targets.temporaryRTFlags |= ruby::is_true(depthstencil) ? (tempdepthflag | tempstencilflag) : 0;
  } else if (!ruby::is_nil(depthstencil)) {
    targets.depthStencil.texture = texture_at(depthstencil);
  }

  if (targets.depthStencil.texture == nullptr && (targets.temporaryRTFlags & tempdepthflag) == 0) {
    targets.temporaryRTFlags |= ruby::truthy(element(given, 2)) ? tempdepthflag : 0;
  }

  if (targets.depthStencil.texture == nullptr &&
      (targets.temporaryRTFlags & tempstencilflag) == 0) {
    targets.temporaryRTFlags |= ruby::truthy(element(given, 3)) ? tempstencilflag : 0;
  }

  set_render_targets(instance, targets);
}

// pushRenderTarget (wrap_Graphics.cpp:395-413): a target as an Array of
// its texture, its layer for an array or volume texture, its face for a
// cube, each nil otherwise, and its mipmap, each counting from 1, as
// render_target_of reads one.
Rice::Array render_target_fields(const Graphics::RenderTarget &rt) {
  const love::graphics::TextureType type = rt.texture->getTextureType();
  const bool layered =
      type == love::graphics::TEXTURE_2D_ARRAY || type == love::graphics::TEXTURE_VOLUME;
  const bool cube = type == love::graphics::TEXTURE_CUBE;
  constexpr std::size_t field_count = 4;
  Rice::Array fields = ruby::array_with_room(field_count);
  fields.push(rt.texture, false);
  for (const bool named : {layered, cube}) {
    if (named) {
      fields.push(rt.slice + 1, false);
    } else {
      fields.push(ruby::nil(), false);
    }
  }
  fields.push(rt.mipmap + 1, false);
  return fields;
}

// w_getCanvas (wrap_Graphics.cpp:415-458): whether LÖVE returns the
// targets as a table, which it does for a depth and stencil texture, a
// mipmap but the first, a texture that is not 2D, or targets whose layer
// the vertex shader chooses; the targets, each as render_target_fields
// gives it; the depth and stencil texture's, or nil; and whether the
// vertex shader chooses the layer. Lota::Graphics.canvas returns them as
// LÖVE's values.
Rice::Array canvas() {
  const Graphics::RenderTargets targets = graphics().getRenderTargets();
  bool tables = targets.depthStencil.texture != nullptr || targets.shaderLayer;
  Rice::Array colors = ruby::array_with_room(targets.colors.size());
  for (const Graphics::RenderTarget &rt : targets.colors) {
    tables = tables || rt.mipmap != 0 || rt.texture->getTextureType() != love::graphics::TEXTURE_2D;
    colors.push(render_target_fields(rt), false);
  }
  Rice::Array result;
  result.push(tables, false);
  result.push(colors, false);
  result.push(targets.depthStencil.texture != nullptr
                  ? Rice::Object(render_target_fields(targets.depthStencil))
                  : ruby::nil(),
              false);
  result.push(targets.shaderLayer, false);
  return result;
}

// luaL_checkinteger and luaL_optinteger of an argument in an Array, as a
// 64-bit number: a byte offset or size, which does not truncate to an int.
long long long_at(const std::vector<Rice::Object> &arguments, std::size_t index) {
  return Rice::detail::From_Ruby<long long>().convert(element(arguments, index).value());
}

long long optional_long_at(const std::vector<Rice::Object> &arguments, std::size_t index,
                           long long fallback) {
  return none_or_nil(arguments, index) ? fallback : long_at(arguments, index);
}

// w_copyBuffer (wrap_Graphics.cpp:3834-3853) of the arguments after the
// two buffers: the byte offset in the source, the byte offset in the
// destination, and a size that is as much as both have left unless given.
void copy_buffer(Buffer *source, Buffer *dest, Rice::Array arguments) {
  constexpr std::size_t destoffset_index = 1;
  constexpr std::size_t size_index = 2;
  const Rice::Array moved = std::move(arguments);
  const std::vector<Rice::Object> given = ruby::elements(moved);
  Graphics &instance = graphics();

  const auto sourceoffset = static_cast<std::ptrdiff_t>(optional_long_at(given, 0, 0));
  const auto destoffset = static_cast<std::ptrdiff_t>(optional_long_at(given, destoffset_index, 0));

  auto size = static_cast<std::ptrdiff_t>(
      std::min(source->getSize() - static_cast<std::size_t>(sourceoffset),
               dest->getSize() - static_cast<std::size_t>(destoffset)));
  if (!none_or_nil(given, size_index)) {
    size = static_cast<std::ptrdiff_t>(long_at(given, size_index));
  }

  if (sourceoffset < 0 || destoffset < 0) {
    throw love::Exception("copyBuffer offsets cannot be negative.");
  }
  if (size <= 0) {
    throw love::Exception("copyBuffer size must be greater than 0.");
  }
  instance.copyBuffer(source, dest, static_cast<std::size_t>(sourceoffset),
                      static_cast<std::size_t>(destoffset), static_cast<std::size_t>(size));
}

// The rectangle of a texture's mipmap that w_copyBufferToTexture and
// w_copyTextureToBuffer read from four numbers at +index+, or all of the
// mipmap when the first is nil.
love::Rect rect_of(const Texture &t, int mipmap, const std::vector<Rice::Object> &given,
                   std::size_t index) {
  love::Rect rect = {.x = 0, .y = 0, .w = t.getPixelWidth(mipmap), .h = t.getPixelHeight(mipmap)};
  if (!none_or_nil(given, index)) {
    rect.x = integer_at(given, index);
    rect.y = integer_at(given, index + 1);
    rect.w = integer_at(given, index + 2);
    rect.h = integer_at(given, index + 3);
  }
  return rect;
}

// w_copyBufferToTexture (wrap_Graphics.cpp:3855-3885) of the arguments
// after the buffer and the texture: the byte offset in the buffer, the
// width of a row in the buffer in pixels, the slice, counting from 1, which
// a texture that is not 2D needs, the mipmap, counting from 1, and a
// rectangle of x, y, width, and height.
void copy_buffer_to_texture(Buffer *source, Texture *dest, Rice::Array arguments) {
  constexpr std::size_t sourcewidth_index = 1;
  constexpr std::size_t slice_index = 2;
  constexpr std::size_t mipmap_index = 3;
  constexpr std::size_t rect_index = 4;
  const Rice::Array moved = std::move(arguments);
  const std::vector<Rice::Object> given = ruby::elements(moved);
  Graphics &instance = graphics();

  const auto sourceoffset = static_cast<std::ptrdiff_t>(optional_long_at(given, 0, 0));
  if (sourceoffset < 0) {
    throw love::Exception("copyBufferToTexture source offset cannot be negative.");
  }

  const int sourcewidth = optional_integer_at(given, sourcewidth_index, 0);

  int slice = 0;
  if (dest->getTextureType() != love::graphics::TEXTURE_2D) {
    slice = integer_at(given, slice_index) - 1;
  }

  const int mipmap = optional_integer_at(given, mipmap_index, 1) - 1;
  const love::Rect rect = rect_of(*dest, mipmap, given, rect_index);

  instance.copyBufferToTexture(source, dest, static_cast<std::size_t>(sourceoffset), sourcewidth,
                               slice, mipmap, rect);
}

// w_copyTextureToBuffer (wrap_Graphics.cpp:3887-3917) of the arguments
// after the texture and the buffer: the slice, counting from 1, which a
// texture that is not 2D needs, the mipmap, counting from 1, a rectangle
// of x, y, width, and height, the byte offset in the buffer, and the width
// of a row in the buffer in pixels.
void copy_texture_to_buffer(Texture *source, Buffer *dest, Rice::Array arguments) {
  constexpr std::size_t mipmap_index = 1;
  constexpr std::size_t rect_index = 2;
  constexpr std::size_t destoffset_index = 6;
  constexpr std::size_t destwidth_index = 7;
  const Rice::Array moved = std::move(arguments);
  const std::vector<Rice::Object> given = ruby::elements(moved);
  Graphics &instance = graphics();

  int slice = 0;
  if (source->getTextureType() != love::graphics::TEXTURE_2D) {
    slice = integer_at(given, 0) - 1;
  }

  const int mipmap = optional_integer_at(given, mipmap_index, 1) - 1;
  const love::Rect rect = rect_of(*source, mipmap, given, rect_index);

  const auto destoffset = static_cast<std::ptrdiff_t>(optional_long_at(given, destoffset_index, 0));
  if (destoffset < 0) {
    throw love::Exception("copyTextureToBuffer dest offset cannot be negative.");
  }

  const int destwidth = optional_integer_at(given, destwidth_index, 0);

  instance.copyTextureToBuffer(source, dest, slice, mipmap, rect,
                               static_cast<std::size_t>(destoffset), destwidth);
}

// SPDX-SnippetEnd

} // namespace

void define_texture(const Rice::Module &native) {
  // The settings luax_checktexturesettings reads from its table
  // (wrap_Graphics.cpp:780-892) start from Texture::Settings' own
  // defaults (graphics/Texture.h:187-204).
  Rice::define_class_under<Texture::Settings>(native, "TextureSettings")
      .define_constructor(Rice::Constructor<Texture::Settings>())
      .define_singleton_function("check_name", &check_setting_name, Rice::Arg("name"))
      .define_attr("width", &Texture::Settings::width)
      .define_attr("height", &Texture::Settings::height)
      .define_attr("layers", &Texture::Settings::layers)
      .define_attr("mipmapcount", &Texture::Settings::mipmapCount)
      .define_attr("linear", &Texture::Settings::linear)
      .define_attr("msaa", &Texture::Settings::msaa)
      .define_attr("canvas", &Texture::Settings::renderTarget)
      .define_attr("computewrite", &Texture::Settings::computeWrite)
      .define_attr("debugname", &Texture::Settings::debugName)
      .define_method("dpiscale", &dpi_scale)
      .define_method("dpiscale=", &set_dpi_scale, Rice::Arg("dpiscale"))
      .define_method("readable=", &set_readable, Rice::Arg("readable"))
      .define_method("set_format", &set_format, Rice::Arg("str"))
      .define_method("set_type", &set_type, Rice::Arg("str"))
      .define_method("type", &type)
      .define_method("set_mipmaps", &set_mipmaps, Rice::Arg("str"))
      .define_method("add_view_format", &add_view_format, Rice::Arg("str"));

  Rice::define_class_under<Texture>(native, "Texture")
      .define_method("width", &texture_width, Rice::Arg("mipmap") = std::optional<int>())
      .define_method("height", &texture_height, Rice::Arg("mipmap") = std::optional<int>())
      .define_method("depth", &texture_depth, Rice::Arg("mipmap") = std::optional<int>())
      .define_method("pixel_width", &texture_pixel_width,
                     Rice::Arg("mipmap") = std::optional<int>())
      .define_method("pixel_height", &texture_pixel_height,
                     Rice::Arg("mipmap") = std::optional<int>())
      .define_method("replace_pixels", &texture_replace_pixels, Rice::Arg("imagedata"),
                     Rice::Arg("arguments"))
      .define_method("view_formats", &texture_view_formats)
      .define_method("new_image_data", &texture_new_image_data, Rice::Arg("arguments"),
                     Rice::Return().takeOwnership());

  // Its other methods are generated (ext/lota/native/generated/graphics.cpp).
  define_engine_class<love::graphics::GraphicsReadback>(native, "GraphicsReadback")
      .define_method("buffer_data", &readback_buffer_data)
      .define_method("image_data", &readback_image_data);

  Rice::define_module_under(native, "Graphics")
      .define_singleton_function("canvas_size", &canvas_size)
      .define_singleton_function("new_canvas", &new_canvas, Rice::Arg("settings"),
                                 Rice::Arg("dpiscaleset"), Rice::Return().takeOwnership())
      .define_singleton_function("new_empty_texture", &new_empty_texture, Rice::Arg("settings"),
                                 Rice::Return().takeOwnership())
      .define_singleton_function("new_texture", &new_texture, Rice::Arg("settings"),
                                 Rice::Arg("dpiscaleset"), Rice::Arg("images"),
                                 Rice::Return().takeOwnership())
      .define_singleton_function("new_cube_texture", &new_cube_texture, Rice::Arg("settings"),
                                 Rice::Arg("dpiscaleset"), Rice::Arg("images"),
                                 Rice::Return().takeOwnership())
      .define_singleton_function("new_array_texture", &new_array_texture, Rice::Arg("settings"),
                                 Rice::Arg("dpiscaleset"), Rice::Arg("images"),
                                 Rice::Return().takeOwnership())
      .define_singleton_function("new_volume_texture", &new_volume_texture, Rice::Arg("settings"),
                                 Rice::Arg("dpiscaleset"), Rice::Arg("images"),
                                 Rice::Return().takeOwnership())
      .define_singleton_function("readback_texture", &readback_texture, Rice::Arg("texture"),
                                 Rice::Arg("arguments"), Rice::Return().takeOwnership())
      .define_singleton_function("new_texture_view", &new_texture_view, Rice::Arg("base"),
                                 Rice::Arg("settings"), Rice::Return().takeOwnership())
      .define_singleton_function("readback_texture_async", &readback_texture_async,
                                 Rice::Arg("texture"), Rice::Arg("arguments"),
                                 Rice::Return().takeOwnership())
      .define_singleton_function("copy_buffer", &copy_buffer, Rice::Arg("source"),
                                 Rice::Arg("dest"), Rice::Arg("arguments"))
      .define_singleton_function("copy_buffer_to_texture", &copy_buffer_to_texture,
                                 Rice::Arg("source"), Rice::Arg("dest"), Rice::Arg("arguments"))
      .define_singleton_function("copy_texture_to_buffer", &copy_texture_to_buffer,
                                 Rice::Arg("source"), Rice::Arg("dest"), Rice::Arg("arguments"))
      .define_singleton_function("reset_canvas", &reset_canvas)
      .define_singleton_function("canvas", &canvas)
      .define_singleton_function("set_canvas", &set_canvas, Rice::Arg("arguments"))
      .define_singleton_function("set_canvas_with_options", &set_canvas_with_options,
                                 Rice::Arg("arguments"));
}

} // namespace lota::native
