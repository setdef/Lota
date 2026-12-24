// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// love.graphics' fonts, printed text, and text batches.

#include "native/binding.hpp"
#include "native/errors.hpp"
#include "native/font.hpp"
#include "native/graphics_module.hpp"
#include "native/ruby.hpp"

#include "common/Color.h"
#include "common/Data.h"
#include "common/Exception.h"
#include "common/Matrix.h"
#include "common/Module.h"
#include "common/Object.h"
#include "common/int.h"
#include "filesystem/FileData.h"
#include "font/Font.h"
#include "font/Rasterizer.h"
#include "font/TextShaper.h"
#include "font/TrueTypeRasterizer.h"
#include "graphics/Font.h"
#include "graphics/Graphics.h"
#include "graphics/TextBatch.h"
#include "image/ImageData.h"
#include "math/Transform.h"

#include <algorithm>
#include <optional>
#include <string>
#include <utility>
#include <vector>

namespace lota::native {

using graphics_module::created_graphics;
using graphics_module::elements;
using graphics_module::graphics;
using graphics_module::MODULE;
using graphics_module::placement_of;
using graphics_module::to_float;
using love::graphics::Font;
using love::graphics::Graphics;

namespace {

// SPDX-SnippetBegin
// SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
// SPDX-License-Identifier: Zlib
//
// Ported from LÖVE's C++, as cited below, and changed to take its
// arguments from Rice instead of a lua_State.

// The font module, which rasterizes the glyphs of every font the graphics
// module makes, with Graphics::newDefaultFont's message when it is not
// open (Graphics.cpp:338-340).
love::font::Font &font_module() {
  auto *instance = love::Module::getInstance<love::font::Font>(love::Module::M_FONT);
  if (instance == nullptr) {
    throw love::Exception("Font module has not been loaded.");
  }
  return *instance;
}

// w_newFont (wrap_Graphics.cpp:1403-1429) of the Rasterizer +rasterizer+,
// which the font takes its own reference to; the font's one reference goes
// to the Ruby wrapper.
Font *new_font(Graphics &instance, love::font::Rasterizer *made) {
  const love::StrongRef<love::font::Rasterizer> rasterizer(made, love::Acquire::NORETAIN);
  return instance.newFont(rasterizer.get());
}

// w_newFont with a Rasterizer (wrap_Graphics.cpp:1403-1429): a font whose
// glyphs +rasterizer+ makes, which the font takes its own reference to.
Font *new_font_of_rasterizer(love::font::Rasterizer *rasterizer) {
  return created_graphics().newFont(rasterizer);
}

// w_newFont with a size or nothing, through w_newTrueTypeRasterizer
// (wrap_Font.cpp:106-121): LÖVE's default font, 13 pixels tall unless
// told otherwise.
Font *new_default_font(std::optional<NumberOrText<int>> size,
                       const std::optional<TextOrNumber> &hinting,
                       std::optional<NumberOrText<double>> dpiscale, bool sdf) {
  Graphics &instance = created_graphics();
  const love::font::TrueTypeRasterizer::Settings settings =
      truetype_settings(hinting, dpiscale, sdf);
  constexpr int default_size = 13;
  return new_font(instance,
                  font_module().newTrueTypeRasterizer(value_or(size, default_size), settings));
}

// w_newFont with data and a size, through w_newTrueTypeRasterizer
// (wrap_Font.cpp:122-145): the TrueType font in +data+.
Font *new_truetype_font(love::Data *data, NumberOrText<int> size,
                        const std::optional<TextOrNumber> &hinting,
                        std::optional<NumberOrText<double>> dpiscale, bool sdf) {
  Graphics &instance = created_graphics();
  const love::font::TrueTypeRasterizer::Settings settings =
      truetype_settings(hinting, dpiscale, sdf);
  return new_font(instance, font_module().newTrueTypeRasterizer(data, size.value, settings));
}

// w_newFont with a file's data alone, through w_newRasterizer
// (wrap_Font.cpp:45-59): Font::newRasterizer reads a TrueType font at 12
// pixels, or a BMFont definition, as the data holds.
Font *new_font_from_file(love::filesystem::FileData *data) {
  Graphics &instance = created_graphics();
  return new_font(instance, font_module().newRasterizer(data));
}

// w_newImageFont (wrap_Graphics.cpp:1431-1456) of the image +data+, through
// w_newImageRasterizer (wrap_Font.cpp:198-215): the glyphs in +glyphs+ in
// the order they are drawn in the image, spaced +extraspacing+ pixels
// further apart than the image draws them, at +dpiscale+.
Font *new_image_font(love::image::ImageData *data, const TextOrNumber &glyphs,
                     std::optional<NumberOrText<int>> extraspacing,
                     std::optional<NumberOrText<double>> dpiscale) {
  Graphics &instance = created_graphics();
  return new_font(instance,
                  font_module().newImageRasterizer(data, glyphs, value_or(extraspacing, 0),
                                                   static_cast<float>(value_or(dpiscale, 1.0))));
}

// w_newFont with a BMFont definition and its images, through
// w_newBMFontRasterizer (wrap_Font.cpp:158-196): the definition in
// +definition+ and the pages it names, in order, from +images+. A page
// left out is loaded from the definition's folder.
Font *new_bmfont(love::filesystem::FileData *definition, Rice::Array images,
                 std::optional<NumberOrText<double>> dpiscale) {
  Graphics &instance = created_graphics();
  const Rice::Array pages = std::move(images);
  std::vector<love::image::ImageData *> list;
  for (const auto page : pages) {
    list.push_back(ruby::read<love::image::ImageData *>(page));
  }
  return new_font(instance, font_module().newBMFontRasterizer(
                                definition, list, static_cast<float>(value_or(dpiscale, 1.0))));
}

// luax_checkcoloredstring (wrap_Font.cpp:33-76), from what Lota::Graphics
// passes: an Array of Arrays, each a string and the red, green, blue, and
// alpha it is drawn in.
std::vector<love::font::ColoredString> colored_strings(const Rice::Array &text) {
  std::vector<love::font::ColoredString> strings;
  for (const auto item : text) {
    const std::vector<Rice::Object> part = elements(Rice::Array(item.value()));
    love::font::ColoredString colored;
    colored.str = Rice::String(part.at(0).value()).str();
    colored.color = love::Colorf(to_float(part.at(1)), to_float(part.at(2)), to_float(part.at(3)),
                                 to_float(part.at(4)));
    strings.push_back(colored);
  }
  return strings;
}

// w_Font_getWidth with a string (wrap_Font.cpp:90-104): the width of
// +text+'s widest line.
double font_text_width(Font &font, const TextOrNumber &text) {
  require_main_thread(MODULE);
  return font.getWidth(text);
}

// w_Font_getWidth with a number: the width of one glyph, by its code
// point, read as LÖVE reads it (uint32 of a number).
double font_glyph_width(Font &font, NumberOrText<double> glyph) {
  require_main_thread(MODULE);
  return font.getWidth(static_cast<love::uint32>(glyph.value));
}

// w_Font_getWrap (wrap_Font.cpp:106-133): +text+, as colored_strings
// reads it, wrapped at +wraplimit+, as the width of its widest line and
// its lines.
Rice::Array font_wrap(Font &font, Rice::Array text, NumberOrText<double> wraplimit) {
  require_main_thread(MODULE);
  const Rice::Array parts = std::move(text);
  const std::vector<love::font::ColoredString> strings = colored_strings(parts);
  std::vector<std::string> lines;
  std::vector<float> widths;
  font.getWrap(strings, static_cast<float>(wraplimit.value), lines, &widths);
  float max_width = 0;
  for (const float width : widths) {
    max_width = std::max(max_width, width);
  }
  Rice::Array wrapped = ruby::array_with_room(lines.size());
  for (const std::string &line : lines) {
    wrapped.push(line, false);
  }
  Rice::Array results;
  results.push(static_cast<double>(max_width), false);
  results.push(wrapped, false);
  return results;
}

// w_Font_hasGlyphs with a string (wrap_Font.cpp:204-226): whether the
// font has every glyph of +text+.
bool font_has_text_glyphs(const Font &font, const TextOrNumber &text) {
  require_main_thread(MODULE);
  return font.hasGlyphs(text);
}

// w_Font_hasGlyphs with a number: whether the font has the glyph of one
// code point.
bool font_has_glyph(const Font &font, NumberOrText<double> glyph) {
  require_main_thread(MODULE);
  return font.hasGlyph(static_cast<love::uint32>(glyph.value));
}

// w_Font_getKerning with strings (wrap_Font.cpp:228-251): the kerning
// between the first characters of +left+ and +right+.
double font_text_kerning(Font &font, const TextOrNumber &left, const TextOrNumber &right) {
  require_main_thread(MODULE);
  return font.getKerning(left, right);
}

// w_Font_getKerning with numbers: the kerning between two glyphs, by
// their code points.
double font_glyph_kerning(Font &font, NumberOrText<double> left, NumberOrText<double> right) {
  require_main_thread(MODULE);
  return font.getKerning(static_cast<love::uint32>(left.value),
                         static_cast<love::uint32>(right.value));
}

// w_Font_setFallbacks (wrap_Font.cpp:253-262): the fonts whose glyphs
// stand in, in order, for those +font+ lacks; none clears them.
void font_set_fallbacks(Font &font, Rice::Array fallbacks) {
  require_main_thread(MODULE);
  const Rice::Array given = std::move(fallbacks);
  std::vector<Font *> fonts;
  for (const auto item : given) {
    fonts.push_back(ruby::read<Font *>(item));
  }
  font.setFallbacks(fonts);
}

// w_print with numbers (wrap_Graphics.cpp:3431-3454): +text+ in +font+,
// or in the current font when +font+ is nil, from the top left of its
// first line.
void print(Rice::Array text, Font *font, Rice::Array placement) {
  const Rice::Array parts = std::move(text);
  const Rice::Array numbers = std::move(placement);
  const std::vector<love::font::ColoredString> strings = colored_strings(parts);
  if (font != nullptr) {
    graphics().print(strings, font, placement_of(numbers));
  } else {
    graphics().print(strings, placement_of(numbers));
  }
}

// w_printf with numbers (wrap_Graphics.cpp:3456-3513): +text+ in +font+,
// or in the current font when +font+ is nil, wrapped at +limit+ and aligned within it. The
// alignment is checked after the numbers, and before the module.
void printf(Rice::Array text, Font *font, Rice::Array placement, NumberOrText<double> limit,
            const std::optional<TextOrNumber> &align) {
  const Rice::Array parts = std::move(text);
  const Rice::Array numbers = std::move(placement);
  const std::vector<love::font::ColoredString> strings = colored_strings(parts);
  const love::Matrix4 matrix = placement_of(numbers);
  Font::AlignMode mode = Font::ALIGN_LEFT;
  if (align.has_value() && !Font::getConstant(align->c_str(), mode)) {
    raise_enum_error("alignment", Font::getConstants(mode), *align);
  }
  if (font != nullptr) {
    graphics().printf(strings, font, static_cast<float>(limit.value), mode, matrix);
  } else {
    graphics().printf(strings, static_cast<float>(limit.value), mode, matrix);
  }
}

// w_print placed by a Transform (wrap_Graphics.cpp:3431-3454 and
// wrap_SpriteBatch.h:33-64): +text+ in +font+, or in the current font
// when +font+ is nil.
void print_with_transform(Rice::Array text, Font *font, const love::math::Transform *transform) {
  const Rice::Array parts = std::move(text);
  const std::vector<love::font::ColoredString> strings = colored_strings(parts);
  if (font != nullptr) {
    graphics().print(strings, font, transform->getMatrix());
  } else {
    graphics().print(strings, transform->getMatrix());
  }
}

// w_printf placed by a Transform (wrap_Graphics.cpp:3456-3513), as
// print_with_transform.
void printf_with_transform(Rice::Array text, Font *font, const love::math::Transform *transform,
                           NumberOrText<double> limit, const std::optional<TextOrNumber> &align) {
  const Rice::Array parts = std::move(text);
  const std::vector<love::font::ColoredString> strings = colored_strings(parts);
  Font::AlignMode mode = Font::ALIGN_LEFT;
  if (align.has_value() && !Font::getConstant(align->c_str(), mode)) {
    raise_enum_error("alignment", Font::getConstants(mode), *align);
  }
  if (font != nullptr) {
    graphics().printf(strings, font, static_cast<float>(limit.value), mode, transform->getMatrix());
  } else {
    graphics().printf(strings, static_cast<float>(limit.value), mode, transform->getMatrix());
  }
}

// w_newTextBatch (wrap_Graphics.cpp:2342-2362): a batch drawn in +font+,
// holding +text+ unless it is nil. Its one reference goes to the Ruby
// wrapper.
love::graphics::TextBatch *new_text_batch(Font *font, std::optional<Rice::Array> text) {
  Graphics &instance = created_graphics();
  if (!text.has_value()) {
    return instance.newTextBatch(font);
  }
  const Rice::Array parts = std::move(text.value());
  return instance.newTextBatch(font, colored_strings(parts));
}

// The alignment w_TextBatch_setf and w_TextBatch_addf read
// (wrap_TextBatch.cpp:50-56 and 131-135).
Font::AlignMode text_alignment(const std::string &align) {
  Font::AlignMode mode = Font::ALIGN_MAX_ENUM;
  if (!Font::getConstant(align.c_str(), mode)) {
    raise_enum_error("align mode", Font::getConstants(mode), align);
  }
  return mode;
}

// w_TextBatch_set (wrap_TextBatch.cpp:35-44): replaces the batch's text.
void text_batch_set(love::graphics::TextBatch &batch, Rice::Array text) {
  require_main_thread(MODULE);
  const Rice::Array parts = std::move(text);
  batch.set(colored_strings(parts));
}

// w_TextBatch_setf (wrap_TextBatch.cpp:46-67): replaces the batch's text
// with text wrapped at +wraplimit+ and aligned within it. The text is what
// +text+ returns when called, after the alignment is read, since LÖVE
// reads the wrap limit and the alignment before the text.
void text_batch_setf(love::graphics::TextBatch &batch, NumberOrText<double> wraplimit,
                     const TextOrNumber &align, Rice::Object text_given) {
  require_main_thread(MODULE);
  const Rice::Object text = std::move(text_given);
  const Font::AlignMode mode = text_alignment(align);
  const Rice::Array parts(text.call("call"));
  batch.set(colored_strings(parts), static_cast<float>(wraplimit.value), mode);
}

// w_TextBatch_add (wrap_TextBatch.cpp:69-107): adds +text+ placed by the
// nine numbers, and returns its index, counting from 1 as Lua does.
int text_batch_add(love::graphics::TextBatch &batch, Rice::Array text, Rice::Array placement) {
  require_main_thread(MODULE);
  const Rice::Array parts = std::move(text);
  const Rice::Array numbers = std::move(placement);
  return batch.add(colored_strings(parts), placement_of(numbers)) + 1;
}

// w_TextBatch_add placed by a Transform.
int text_batch_add_with_transform(love::graphics::TextBatch &batch, Rice::Array text,
                                  const love::math::Transform *transform) {
  require_main_thread(MODULE);
  const Rice::Array parts = std::move(text);
  return batch.add(colored_strings(parts), transform->getMatrix()) + 1;
}

// w_TextBatch_addf (wrap_TextBatch.cpp:109-150): adds +text+ wrapped at
// +wraplimit+ and aligned within it, placed by the nine numbers.
int text_batch_addf(love::graphics::TextBatch &batch, Rice::Array text,
                    NumberOrText<double> wraplimit, const TextOrNumber &align,
                    Rice::Array placement) {
  require_main_thread(MODULE);
  const Rice::Array parts = std::move(text);
  const Rice::Array numbers = std::move(placement);
  const Font::AlignMode mode = text_alignment(align);
  return batch.addf(colored_strings(parts), static_cast<float>(wraplimit.value), mode,
                    placement_of(numbers)) +
         1;
}

// w_TextBatch_addf placed by a Transform.
int text_batch_addf_with_transform(love::graphics::TextBatch &batch, Rice::Array text,
                                   NumberOrText<double> wraplimit, const TextOrNumber &align,
                                   const love::math::Transform *transform) {
  require_main_thread(MODULE);
  const Rice::Array parts = std::move(text);
  const Font::AlignMode mode = text_alignment(align);
  return batch.addf(colored_strings(parts), static_cast<float>(wraplimit.value), mode,
                    transform->getMatrix()) +
         1;
}

// w_draw of a TextBatch with numbers (wrap_Graphics.cpp:3266-3300).
void draw_text_batch(love::graphics::TextBatch *batch, Rice::Array placement) {
  const Rice::Array numbers = std::move(placement);
  graphics().draw(batch, placement_of(numbers));
}

void draw_text_batch_with_transform(love::graphics::TextBatch *batch,
                                    const love::math::Transform *transform) {
  graphics().draw(batch, transform->getMatrix());
}

// SPDX-SnippetEnd

} // namespace

void define_graphics_text(const Rice::Module &native) {
  const Rice::Module graphics_module = Rice::define_module_under(native, "Graphics");
  Methods(define_engine_class<love::graphics::TextBatch>(native, "TextBatch"))
      .method("set", &text_batch_set, Rice::Arg("text"))
      .method("setf", &text_batch_setf, Rice::Arg("wraplimit"), Rice::Arg("align"),
              Rice::Arg("text"))
      .method("add", &text_batch_add, Rice::Arg("text"), Rice::Arg("placement"))
      .method("add_with_transform", &text_batch_add_with_transform, Rice::Arg("text"),
              Rice::Arg("transform"))
      .method("addf", &text_batch_addf, Rice::Arg("text"), Rice::Arg("wraplimit"),
              Rice::Arg("align"), Rice::Arg("placement"))
      .method("addf_with_transform", &text_batch_addf_with_transform, Rice::Arg("text"),
              Rice::Arg("wraplimit"), Rice::Arg("align"), Rice::Arg("transform"));
  // LÖVE's graphics Font is Native::Graphics::Font, since Native::Font is
  // love.font, the module that rasterizes its glyphs (native/font.cpp).
  // Its other methods are generated (generated/graphics_objects.cpp).
  Methods(define_engine_class<Font>(graphics_module, "Font"))
      .method("text_width", &font_text_width, Rice::Arg("text"))
      .method("glyph_width", &font_glyph_width, Rice::Arg("glyph"))
      .method("wrap", &font_wrap, Rice::Arg("text"), Rice::Arg("wraplimit"))
      .method("text_glyphs?", &font_has_text_glyphs, Rice::Arg("text"))
      .method("glyph?", &font_has_glyph, Rice::Arg("glyph"))
      .method("text_kerning", &font_text_kerning, Rice::Arg("left"), Rice::Arg("right"))
      .method("glyph_kerning", &font_glyph_kerning, Rice::Arg("left"), Rice::Arg("right"))
      .method("set_fallbacks", &font_set_fallbacks, Rice::Arg("fallbacks"));
  Methods(graphics_module)
      .function("new_default_font", &new_default_font, Rice::Arg("size"), Rice::Arg("hinting"),
                Rice::Arg("dpiscale"), Rice::Arg("sdf"), Rice::Return().takeOwnership())
      .function("new_truetype_font", &new_truetype_font, Rice::Arg("data"), Rice::Arg("size"),
                Rice::Arg("hinting"), Rice::Arg("dpiscale"), Rice::Arg("sdf"),
                Rice::Return().takeOwnership())
      .function("new_font_from_file", &new_font_from_file, Rice::Arg("data"),
                Rice::Return().takeOwnership())
      .function("new_font_of_rasterizer", &new_font_of_rasterizer, Rice::Arg("rasterizer"),
                Rice::Return().takeOwnership())
      .function("new_image_font", &new_image_font, Rice::Arg("data"), Rice::Arg("glyphs"),
                Rice::Arg("extraspacing"), Rice::Arg("dpiscale"), Rice::Return().takeOwnership())
      .function("new_bmfont", &new_bmfont, Rice::Arg("definition"), Rice::Arg("images"),
                Rice::Arg("dpiscale"), Rice::Return().takeOwnership())
      .function("print_with_transform", &print_with_transform, Rice::Arg("text"), Rice::Arg("font"),
                Rice::Arg("transform"))
      .function("printf_with_transform", &printf_with_transform, Rice::Arg("text"),
                Rice::Arg("font"), Rice::Arg("transform"), Rice::Arg("limit"), Rice::Arg("align"))
      .function("new_text_batch", &new_text_batch, Rice::Arg("font"), Rice::Arg("text"),
                Rice::Return().takeOwnership())
      .function("draw_text_batch", &draw_text_batch, Rice::Arg("batch"), Rice::Arg("placement"))
      .function("draw_text_batch_with_transform", &draw_text_batch_with_transform,
                Rice::Arg("batch"), Rice::Arg("transform"))
      .function("print", &print, Rice::Arg("text"), Rice::Arg("font"), Rice::Arg("placement"))
      .function("printf", &printf, Rice::Arg("text"), Rice::Arg("font"), Rice::Arg("placement"),
                Rice::Arg("limit"), Rice::Arg("align"));
}

} // namespace lota::native
