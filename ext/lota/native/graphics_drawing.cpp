// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// love.graphics' drawing of textures, batches, meshes, and the rest, and the
// quads and sprite batches it draws from.

#include "native/binding.hpp"
#include "native/errors.hpp"
#include "native/graphics_module.hpp"
#include "native/ruby.hpp"

#include "common/Color.h"
#include "common/Matrix.h"
#include "common/Module.h"
#include "graphics/Buffer.h"
#include "graphics/Graphics.h"
#include "graphics/Mesh.h"
#include "graphics/ParticleSystem.h"
#include "graphics/Quad.h"
#include "graphics/SpriteBatch.h"
#include "graphics/Texture.h"
#include "graphics/Video.h"
#include "graphics/vertex.h"
#include "math/Transform.h"

#include <cstddef>
#include <exception>
#include <optional>
#include <utility>
#include <vector>

namespace lota::native {

using graphics_module::created_graphics;
using graphics_module::elements;
using graphics_module::graphics;
using graphics_module::MODULE;
using graphics_module::placement_of;
using love::graphics::Graphics;
using love::graphics::Texture;

namespace {

// SPDX-SnippetBegin
// SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
// SPDX-License-Identifier: Zlib
//
// Ported from LÖVE's C++, as cited below, and changed to take its
// arguments from Rice instead of a lua_State.

// luax_checkstandardtransform (wrap_SpriteBatch.h:32-64): the matrix of a
// Transform, or the placement placement_of builds from the nine numbers
// Lota::Graphics passes in its place.
love::Matrix4 standard_transform(const Rice::Object &placement) {
  if (ruby::is_kind_of(placement, Rice::Data_Type<love::math::Transform>::klass())) {
    return ruby::read<love::math::Transform *>(placement)->getMatrix();
  }
  return placement_of(Rice::Array(placement));
}

// w_draw of a Drawable with numbers (wrap_Graphics.cpp:3266-3300): the
// drawable, placed by luax_checkstandardtransform's nine numbers. Lota
// draws textures so far, which are LÖVE's Drawables.
void draw(Texture *texture, Rice::Array placement) {
  const Rice::Array numbers = std::move(placement);
  graphics().draw(texture, placement_of(numbers));
}

// w_draw of a SpriteBatch with numbers (wrap_Graphics.cpp:3266-3300):
// every sprite in the batch, placed together by the nine numbers.
void draw_sprite_batch(love::graphics::SpriteBatch *batch, Rice::Array placement) {
  const Rice::Array numbers = std::move(placement);
  graphics().draw(batch, placement_of(numbers));
}

// w_draw of a Mesh or a ParticleSystem with numbers or a Transform
// (wrap_Graphics.cpp:3266-3300).
void draw_mesh(love::graphics::Mesh *mesh, Rice::Array placement) {
  const Rice::Array numbers = std::move(placement);
  graphics().draw(mesh, placement_of(numbers));
}

void draw_mesh_with_transform(love::graphics::Mesh *mesh, const love::math::Transform *transform) {
  graphics().draw(mesh, transform->getMatrix());
}

void draw_particle_system(love::graphics::ParticleSystem *system, Rice::Array placement) {
  const Rice::Array numbers = std::move(placement);
  graphics().draw(system, placement_of(numbers));
}

void draw_particle_system_with_transform(love::graphics::ParticleSystem *system,
                                         const love::math::Transform *transform) {
  graphics().draw(system, transform->getMatrix());
}

// w_draw of a Video with numbers or a Transform (wrap_Graphics.cpp:
// 3266-3300), which shows the stream's newest decoded frame.
void draw_video(love::graphics::Video *video, Rice::Array placement) {
  const Rice::Array numbers = std::move(placement);
  graphics().draw(video, placement_of(numbers));
}

void draw_video_with_transform(love::graphics::Video *video,
                               const love::math::Transform *transform) {
  graphics().draw(video, transform->getMatrix());
}

// w_drawInstanced (wrap_Graphics.cpp:3334-3345): +instancecount+ copies
// of a Mesh, placed by the nine numbers or a Transform.
void draw_instanced(love::graphics::Mesh *mesh, NumberOrText<int> instancecount,
                    Rice::Array placement) {
  const Rice::Array numbers = std::move(placement);
  graphics().drawInstanced(mesh, placement_of(numbers), instancecount.value);
}

void draw_instanced_with_transform(love::graphics::Mesh *mesh, NumberOrText<int> instancecount,
                                   const love::math::Transform *transform) {
  graphics().drawInstanced(mesh, transform->getMatrix(), instancecount.value);
}

// w_drawIndirect (wrap_Graphics.cpp:3347-3357): a Mesh drawn as the
// element +argsindex+, counting from 1, of +argsbuffer+ says.
void draw_indirect(love::graphics::Mesh *mesh, love::graphics::Buffer *argsbuffer,
                   NumberOrText<int> argsindex, Rice::Array placement) {
  const Rice::Array numbers = std::move(placement);
  graphics().drawIndirect(mesh, placement_of(numbers), argsbuffer, argsindex.value - 1);
}

void draw_indirect_with_transform(love::graphics::Mesh *mesh, love::graphics::Buffer *argsbuffer,
                                  NumberOrText<int> argsindex,
                                  const love::math::Transform *transform) {
  graphics().drawIndirect(mesh, transform->getMatrix(), argsbuffer, argsindex.value - 1);
}

// w_draw of a Texture through a Quad (wrap_Graphics.cpp:3266-3300): the
// part of +texture+ the quad shows, placed by the nine numbers.
void draw_quad(Texture *texture, love::graphics::Quad *quad, Rice::Array placement) {
  const Rice::Array numbers = std::move(placement);
  graphics().draw(texture, quad, placement_of(numbers));
}

// w_draw placed by a Transform (wrap_Graphics.cpp:3266-3300 and
// wrap_SpriteBatch.h:33-64): a texture, a sprite batch, or the part of a
// texture a quad shows, placed by the transform's matrix.
void draw_with_transform(Texture *texture, const love::math::Transform *transform) {
  graphics().draw(texture, transform->getMatrix());
}

void draw_sprite_batch_with_transform(love::graphics::SpriteBatch *batch,
                                      const love::math::Transform *transform) {
  graphics().draw(batch, transform->getMatrix());
}

void draw_quad_with_transform(Texture *texture, love::graphics::Quad *quad,
                              const love::math::Transform *transform) {
  graphics().draw(texture, quad, transform->getMatrix());
}

// w_drawLayer (wrap_Graphics.cpp:3302-3334): the layer of an array
// texture +layer+ names, counting from 1 as Lua does, or the part of it
// +quad+ shows unless it is nil, placed by the nine numbers or by a
// Transform.
void draw_layer(Texture *texture, NumberOrText<int> layer, love::graphics::Quad *quad,
                Rice::Array placement) {
  const Rice::Array numbers = std::move(placement);
  Graphics &instance = graphics();
  const love::Matrix4 m = placement_of(numbers);
  if (quad != nullptr) {
    instance.drawLayer(texture, layer.value - 1, quad, m);
  } else {
    instance.drawLayer(texture, layer.value - 1, m);
  }
}

void draw_layer_with_transform(Texture *texture, NumberOrText<int> layer,
                               love::graphics::Quad *quad, const love::math::Transform *transform) {
  Graphics &instance = graphics();
  if (quad != nullptr) {
    instance.drawLayer(texture, layer.value - 1, quad, transform->getMatrix());
  } else {
    instance.drawLayer(texture, layer.value - 1, transform->getMatrix());
  }
}

// The viewport a Quad shows, from an Array of its left edge, top edge,
// width, and height, each read as LÖVE reads them, as doubles
// (wrap_Graphics.cpp:1360-1364 and wrap_Quad.cpp:38-42).
love::graphics::Quad::Viewport viewport_of(const Rice::Array &sides) {
  const std::vector<Rice::Object> given = elements(sides);
  const auto number = [&given](std::size_t index) {
    return ruby::read<NumberOrText<double>>(given.at(index));
  };
  love::graphics::Quad::Viewport v{};
  v.x = number(0);
  v.y = number(1);
  v.w = number(2);
  v.h = number(3);
  return v;
}

// w_newQuad (wrap_Graphics.cpp:1356-1401) of the layer of an array
// texture it shows, counting from 1 as Lua does, a viewport, as
// viewport_of reads it, and the size of the texture it is a part of.
// Lota::Graphics::Quad.new reads the size from a texture, or as numbers,
// as w_newQuad chooses between them. Its one reference goes to the Ruby
// wrapper.
love::graphics::Quad *new_quad(NumberOrText<int> layer, Rice::Array viewport,
                               NumberOrText<double> sw, NumberOrText<double> sh) {
  const Rice::Array sides = std::move(viewport);
  Graphics &instance = created_graphics();
  love::graphics::Quad *quad = instance.newQuad(viewport_of(sides), sw.value, sh.value);
  quad->setLayer(layer.value - 1);
  return quad;
}

// w_newQuad's forms that take the size from a texture
// (wrap_Graphics.cpp:1370-1382): its width and height, as w_newQuad reads
// them.
love::graphics::Quad *new_quad_of_texture(NumberOrText<int> layer, Rice::Array viewport,
                                          Texture *texture) {
  created_graphics();
  return new_quad(layer, std::move(viewport), {static_cast<double>(texture->getWidth())},
                  {static_cast<double>(texture->getHeight())});
}

// Quad:setViewport (wrap_Quad.cpp:34-54): a viewport, as viewport_of reads
// it, within the same texture, or within a texture of +sw+ by +sh+ when
// they are given.
void quad_set_viewport(love::graphics::Quad &quad, Rice::Array viewport,
                       std::optional<NumberOrText<double>> sw,
                       std::optional<NumberOrText<double>> sh) {
  require_main_thread(MODULE);
  const Rice::Array sides = std::move(viewport);
  const love::graphics::Quad::Viewport v = viewport_of(sides);
  if (!sw.has_value()) {
    quad.setViewport(v);
  } else {
    quad.refresh(v, sw.value().value, required(sh, "sh").value);
  }
}

// w_newSpriteBatch (wrap_Graphics.cpp:1459-1481): a batch of +size+
// sprites, 1000 unless given, drawn from +texture+, with a usage hint,
// dynamic unless given. Its one reference goes to the Ruby wrapper.
love::graphics::SpriteBatch *new_sprite_batch(Texture *texture,
                                              std::optional<NumberOrText<int>> size,
                                              const std::optional<TextOrNumber> &usagestr) {
  Graphics &instance = created_graphics();
  love::graphics::BufferDataUsage usage = love::graphics::BUFFERDATAUSAGE_DYNAMIC;
  if (usagestr.has_value() && !love::graphics::getConstant(usagestr->c_str(), usage)) {
    raise_enum_error("usage hint", love::graphics::getConstants(usage), *usagestr);
  }
  constexpr int default_size = 1000;
  return instance.newSpriteBatch(texture, value_or(size, default_size), usage);
}

// w_SpriteBatch_add (wrap_SpriteBatch.cpp:36-56 and 85-93): adds a sprite
// of the whole texture, or of +quad+ unless it is nil, placed by a
// Transform or the nine numbers, and returns its index, counting from 1 as
// Lua does.
int sprite_batch_add(love::graphics::SpriteBatch &batch, love::graphics::Quad *quad,
                     Rice::Object placement_given) {
  require_main_thread(MODULE);
  const Rice::Object placement = std::move(placement_given);
  const love::Matrix4 m = standard_transform(placement);
  const int index = (quad != nullptr) ? batch.add(quad, m, -1) : batch.add(m, -1);
  return index + 1;
}

// w_SpriteBatch_set (wrap_SpriteBatch.cpp:36-56 and 95-103): replaces the
// sprite at +index+, counting from 1 as Lua does, as sprite_batch_add adds
// one.
void sprite_batch_set(love::graphics::SpriteBatch &batch, NumberOrText<int> index,
                      love::graphics::Quad *quad, Rice::Object placement_given) {
  require_main_thread(MODULE);
  const Rice::Object placement = std::move(placement_given);
  const love::Matrix4 m = standard_transform(placement);
  if (quad != nullptr) {
    batch.add(quad, m, index.value - 1);
  } else {
    batch.add(m, index.value - 1);
  }
}

// w_SpriteBatch_addLayer (wrap_SpriteBatch.cpp:59-83 and 105-113): adds a
// sprite on +layer+ of the batch's array texture, counting from 1, of the
// whole texture or of +quad+ unless it is nil, placed by a Transform or
// the nine numbers, and returns its index, counting from 1 as Lua does.
int sprite_batch_add_layer(love::graphics::SpriteBatch &batch, NumberOrText<int> layer,
                           love::graphics::Quad *quad, Rice::Object placement_given) {
  require_main_thread(MODULE);
  const Rice::Object placement = std::move(placement_given);
  const love::Matrix4 m = standard_transform(placement);
  const int index = (quad != nullptr) ? batch.addLayer(layer.value - 1, quad, m, -1)
                                      : batch.addLayer(layer.value - 1, m, -1);
  return index + 1;
}

// w_SpriteBatch_setLayer (wrap_SpriteBatch.cpp:59-83 and 115-123):
// replaces the sprite at +index+, counting from 1 as Lua does, as
// sprite_batch_add_layer adds one.
void sprite_batch_set_layer(love::graphics::SpriteBatch &batch, NumberOrText<int> index,
                            NumberOrText<int> layer, love::graphics::Quad *quad,
                            Rice::Object placement_given) {
  require_main_thread(MODULE);
  const Rice::Object placement = std::move(placement_given);
  const love::Matrix4 m = standard_transform(placement);
  if (quad != nullptr) {
    batch.addLayer(layer.value - 1, quad, m, index.value - 1);
  } else {
    batch.addLayer(layer.value - 1, m, index.value - 1);
  }
}

// SpriteBatch:setColor with numbers (wrap_SpriteBatch.cpp:154-182), as
// set_color binds love.graphics.setColor.
void sprite_batch_set_color(love::graphics::SpriteBatch &batch, NumberOrText<double> red,
                            NumberOrText<double> green, NumberOrText<double> blue,
                            NumberOrText<double> alpha) {
  require_main_thread(MODULE);
  batch.setColor(love::Colorf(static_cast<float>(red.value), static_cast<float>(green.value),
                              static_cast<float>(blue.value), static_cast<float>(alpha.value)));
}

// Texture:renderTo (wrap_Texture.cpp:459-514): draws to the texture, or
// to the slice of it that +slice+ names, counting from 1, for a texture
// that is not 2D, while +block+ runs, then puts back the render targets
// that were set before, also when the block raises, and raises again what
// it raised, as LÖVE raises the error its function raised after putting
// them back. The old targets are held while the block runs, as LÖVE holds
// them. Without the graphics module open, LÖVE neither draws nor calls the
// function, and neither does Lota.
void texture_render_to(Texture &texture, std::optional<NumberOrText<int>> slice,
                       Rice::Object block) {
  require_main_thread(MODULE);
  const Rice::Object function = std::move(block);
  Graphics::RenderTarget target(&texture);

  if (target.texture->getTextureType() != love::graphics::TEXTURE_2D) {
    target.slice = required(slice, "slice").value - 1;
  }

  auto *instance = love::Module::getInstance<Graphics>(love::Module::M_GRAPHICS);
  if (instance == nullptr) {
    return;
  }

  // Save the current render targets so we can restore them when we're done.
  const Graphics::RenderTargets oldtargets = instance->getRenderTargets();
  const auto release = [&oldtargets] {
    for (const auto &color : oldtargets.colors) {
      color.texture->release();
    }
    if (oldtargets.depthStencil.texture != nullptr) {
      oldtargets.depthStencil.texture->release();
    }
  };

  for (const auto &color : oldtargets.colors) {
    color.texture->retain();
  }
  if (oldtargets.depthStencil.texture != nullptr) {
    oldtargets.depthStencil.texture->retain();
  }

  try {
    instance->setRenderTarget(target, 0);
  } catch (...) {
    release();
    throw;
  }

  std::exception_ptr raised;
  try {
    function.call("call");
  } catch (...) {
    raised = std::current_exception();
  }

  instance->setRenderTargets(oldtargets);
  release();

  if (raised) {
    std::rethrow_exception(raised);
  }
}

// SPDX-SnippetEnd

} // namespace

void define_graphics_drawing(const Rice::Module &native) {
  const Rice::Module graphics_module = Rice::define_module_under(native, "Graphics");
  // Its methods are generated (ext/lota/native/generated/graphics_objects.cpp).
  Methods(define_engine_class<Texture>(native, "Texture"))
      .method("render_to", &texture_render_to, Rice::Arg("slice"), Rice::Arg("block"));
  // Their other methods are generated too.
  Methods(define_engine_class<love::graphics::Quad>(native, "Quad"))
      .method("set_viewport", &quad_set_viewport, Rice::Arg("viewport"),
              Rice::Arg("sw") = std::optional<NumberOrText<double>>(),
              Rice::Arg("sh") = std::optional<NumberOrText<double>>());
  Methods(define_engine_class<love::graphics::SpriteBatch>(native, "SpriteBatch"))
      .method("add", &sprite_batch_add, Rice::Arg("quad"), Rice::Arg("placement"))
      .method("set", &sprite_batch_set, Rice::Arg("index"), Rice::Arg("quad"),
              Rice::Arg("placement"))
      .method("add_layer", &sprite_batch_add_layer, Rice::Arg("layer"), Rice::Arg("quad"),
              Rice::Arg("placement"))
      .method("set_layer", &sprite_batch_set_layer, Rice::Arg("index"), Rice::Arg("layer"),
              Rice::Arg("quad"), Rice::Arg("placement"))
      .method("set_color", &sprite_batch_set_color, Rice::Arg("red"), Rice::Arg("green"),
              Rice::Arg("blue"), Rice::Arg("alpha"));
  Methods(graphics_module)
      .function("draw", &draw, Rice::Arg("texture"), Rice::Arg("placement"))
      .function("draw_sprite_batch", &draw_sprite_batch, Rice::Arg("batch"), Rice::Arg("placement"))
      .function("draw_mesh", &draw_mesh, Rice::Arg("mesh"), Rice::Arg("placement"))
      .function("draw_mesh_with_transform", &draw_mesh_with_transform, Rice::Arg("mesh"),
                Rice::Arg("transform"))
      .function("draw_particle_system", &draw_particle_system, Rice::Arg("system"),
                Rice::Arg("placement"))
      .function("draw_particle_system_with_transform", &draw_particle_system_with_transform,
                Rice::Arg("system"), Rice::Arg("transform"))
      .function("draw_video", &draw_video, Rice::Arg("video"), Rice::Arg("placement"))
      .function("draw_video_with_transform", &draw_video_with_transform, Rice::Arg("video"),
                Rice::Arg("transform"))
      .function("draw_instanced", &draw_instanced, Rice::Arg("mesh"), Rice::Arg("instancecount"),
                Rice::Arg("placement"))
      .function("draw_instanced_with_transform", &draw_instanced_with_transform, Rice::Arg("mesh"),
                Rice::Arg("instancecount"), Rice::Arg("transform"))
      .function("draw_indirect", &draw_indirect, Rice::Arg("mesh"), Rice::Arg("argsbuffer"),
                Rice::Arg("argsindex"), Rice::Arg("placement"))
      .function("draw_indirect_with_transform", &draw_indirect_with_transform, Rice::Arg("mesh"),
                Rice::Arg("argsbuffer"), Rice::Arg("argsindex"), Rice::Arg("transform"))
      .function("draw_quad", &draw_quad, Rice::Arg("texture"), Rice::Arg("quad"),
                Rice::Arg("placement"))
      .function("draw_with_transform", &draw_with_transform, Rice::Arg("texture"),
                Rice::Arg("transform"))
      .function("draw_sprite_batch_with_transform", &draw_sprite_batch_with_transform,
                Rice::Arg("batch"), Rice::Arg("transform"))
      .function("draw_quad_with_transform", &draw_quad_with_transform, Rice::Arg("texture"),
                Rice::Arg("quad"), Rice::Arg("transform"))
      .function("draw_layer", &draw_layer, Rice::Arg("texture"), Rice::Arg("layer"),
                Rice::Arg("quad"), Rice::Arg("placement"))
      .function("draw_layer_with_transform", &draw_layer_with_transform, Rice::Arg("texture"),
                Rice::Arg("layer"), Rice::Arg("quad"), Rice::Arg("transform"))
      .function("new_quad", &new_quad, Rice::Arg("layer"), Rice::Arg("viewport"), Rice::Arg("sw"),
                Rice::Arg("sh"), Rice::Return().takeOwnership())
      .function("new_quad_of_texture", &new_quad_of_texture, Rice::Arg("layer"),
                Rice::Arg("viewport"), Rice::Arg("texture"), Rice::Return().takeOwnership())
      .function("new_sprite_batch", &new_sprite_batch, Rice::Arg("texture"), Rice::Arg("size"),
                Rice::Arg("usage"), Rice::Return().takeOwnership());
}

} // namespace lota::native
