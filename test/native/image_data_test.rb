# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"
require_relative "../lovetest/lovetest_helper"

# Lota::Image::ImageData's pixels, as LÖVE's LuaJIT code reads and writes
# them in place of ImageData's C++ (src/modules/image/wrap_ImageData.lua),
# where the two differ: components in double precision rather than
# through a float, positions rounded down rather than truncated, LuaJIT's
# bit library's rounding, ties to even, and its conversions of a Lua
# number into a C field. Each format's expected bytes are worked out from
# the Lua's conversions table by hand.
class ImageDataTest < Minitest::Test
  ImageData = Lota::Image::ImageData

  def setup
    EngineHelper.open_window
  end

  def one(format, bytes = nil)
    ImageData.new(1, 1, format, bytes)
  end

  # tolua divides the byte by 255 as a Lua number, a double, where the C++
  # divides in a float: 128 reads as 0.5019607843137255, not
  # 0.501960813999176.
  def test_an_8_bit_pixel_reads_in_double_precision
    assert_equal [128 / 255.0, 0.0, 1.0, 64 / 255.0], one(:rgba8, "\x80\x00\xFF\x40".b).pixel(0, 0)
  end

  # getPixel rounds its position down (math.floor), where the C++ reads
  # it with luaL_checkinteger, which truncates: -0.5 is the column -1,
  # outside the image, and 1.9 the column 1.
  def test_a_position_is_rounded_down
    image = ImageData.new(2, 2, :r8, "\x00\x00\x00\xFF".b)

    assert_equal [1.0, 0.0, 0.0, 1.0], image.pixel(1.9, 1.2)
    error = assert_raises(RuntimeError) { image.pixel(-0.5, 0) }
    assert_equal "Attempt to get out-of-range pixel!", error.message
    assert_raises(RuntimeError) { image.pixel = -0.5, 0, 1, 1, 1 }
  end

  # fromlua stores (clamp01(x) * 255) + 0.5, cut to a whole number by
  # LuaJIT, and a missing alpha as 255; a table of the color works as its
  # four numbers do.
  def test_setting_a_pixel_clamps_rounds_and_fills_in_alpha
    image = one(:rgba8)
    image.pixel = 0, 0, 0.5, 2, -1

    assert_equal "\x80\xFF\x00\xFF".b, image.string.b
    image.pixel = 0, 0, [0, 1, 0, 0.25]

    assert_equal "\x00\xFF\x00\x40".b, image.string.b
  end

  def test_a_color_component_must_be_a_number
    image = one(:rgba8)
    error = assert_raises(TypeError) { image.pixel = 0, 0, 1, nil, 1 }

    assert_equal "bad green color component argument to Lota::Image::ImageData#pixel= (expected number)",
      error.message
    image.pixel = 0, 0, 1, 1, 1, nil

    assert_equal [1.0, 1.0, 1.0, 1.0], image.pixel(0, 0)
  end

  # The 16-bit, half-float, and float formats: 0.5 is stored as 32768
  # (0.5 * 65535 + 0.5), and 0.1 as the float nearest it, each read back
  # as a double.
  def test_wider_formats_store_and_read_as_the_lua_does
    r16 = one(:r16)
    r16.pixel = 0, 0, 0.5, 0, 0

    assert_equal [32_768 / 65_535.0, 0.0, 0.0, 1.0], r16.pixel(0, 0)
    half = one(:rgba16f)
    half.pixel = 0, 0, 0.25, -2.5, 4, nil

    assert_equal [0.25, -2.5, 4.0, 1.0], half.pixel(0, 0)
    single = one(:rg32f)
    single.pixel = 0, 0, 0.1, 3, 0

    assert_equal [[0.1].pack("e").unpack1("e"), 3.0, 0.0, 1.0], single.pixel(0, 0)
  end

  # The packed formats go through LuaJIT's bit library, which rounds to
  # the nearest whole number, ties to even, where the C++ adds 0.5 and
  # truncates: a green of 2.5 / 15 is 2.5 fifteenths, stored as 2, and an
  # alpha of 0.5 in rgb5a1 as 0.
  def test_packed_formats_round_ties_to_even
    rgba4 = one(:rgba4)
    rgba4.pixel = 0, 0, 1, 2.5 / 15, 0, nil

    assert_equal [0xF20F].pack("S"), rgba4.string.b
    assert_equal [1.0, 2 / 15.0, 0.0, 1.0], rgba4.pixel(0, 0)
    rgb5a1 = one(:rgb5a1)
    rgb5a1.pixel = 0, 0, 1, 0, 1, 0.5

    assert_equal [(0x1F << 11) | (0x1F << 1)].pack("S"), rgb5a1.string.b
    assert_equal [1.0, 0.0, 1.0, 0.0], rgb5a1.pixel(0, 0)
    rgb565 = one(:rgb565)
    rgb565.pixel = 0, 0, 0, 1, 0

    assert_equal [0x3F << 5].pack("S"), rgb565.string.b
  end

  # rgb10a2 and rg11b10f are 32-bit words the bit library makes signed,
  # and LuaJIT stores a negative number in the unsigned field as 0 on
  # Apple silicon (FCVTZU), so a pixel whose alpha sets the word's top
  # bit, as the default alpha of 3 does, is stored as 0, as in LÖVE.
  def test_a_32_bit_word_with_its_top_bit_set_is_stored_as_luajit_stores_it
    rgb10a2 = one(:rgb10a2)
    rgb10a2.pixel = 0, 0, 1, 0, 1, 0

    assert_equal [0x3FF | (0x3FF << 20)].pack("L"), rgb10a2.string.b
    assert_equal [1.0, 0.0, 1.0, 0.0], rgb10a2.pixel(0, 0)
    rgb10a2.pixel = 0, 0, 1, 1, 1

    assert_equal [0].pack("L"), rgb10a2.string.b
    rg11b10f = one(:rg11b10f)
    rg11b10f.pixel = 0, 0, 1, 0.5, 0

    assert_equal [1.0, 0.5, 0.0, 1.0], rg11b10f.pixel(0, 0)
  end

  # A format the Lua's conversions table lacks has no pointer in its
  # object cache, so each method raises, naming itself.
  def test_a_format_the_lua_does_not_read_raises
    image = one(:srgba8)
    error = assert_raises(RuntimeError) { image.pixel(0, 0) }

    assert_equal "Lota::Image::ImageData#pixel does not currently support the srgba8 pixel format.", error.message
    assert_raises(RuntimeError) { image.pixel = 0, 0, 1, 1, 1 }
    assert_raises(RuntimeError) { image.map_pixel { [0, 0, 0, 0] } }
  end

  # mapPixel calls its function with each position, as Integers, and
  # color, row by row, and stores what it returns; a rectangle is checked
  # before it is rounded down.
  def test_map_pixel_calls_the_block_for_each_pixel_of_the_rectangle
    image = ImageData.new(3, 2, :rgba8)
    seen = []
    image.map_pixel(1, 0, 2, 2) do |x, y, r, g, b, a|
      seen << [x, y]
      [1 - r, g, b + 1, a + (x * 0.25)]
    end

    assert_equal [[1, 0], [2, 0], [1, 1], [2, 1]], seen
    assert(seen.flatten.all?(Integer))
    assert_equal [0.0, 0.0, 0.0, 0.0], image.pixel(0, 0)
    assert_equal [1.0, 0.0, 1.0, 128 / 255.0], image.pixel(2, 1)
    error = assert_raises(RuntimeError) { image.map_pixel(2, 0, 2, 1) { [0, 0, 0, 0] } }
    assert_equal "Invalid rectangle dimensions", error.message
    image.map_pixel(0.5, 0, 2.5, 1) { [1, 1, 1, 1] }

    assert_equal [1.0, 1.0, 1.0, 1.0], image.pixel(0, 0)
  end

  # mapPixel's Lua checks that each number of the rectangle is a number,
  # then that the function is one (wrap_ImageData.lua:367-372), each with
  # an error of its own message, which names Lota's method (rule 23).
  def test_map_pixel_checks_the_rectangle_before_the_block
    image = ImageData.new(3, 2, :rgba8)

    error = assert_raises(RuntimeError) { image.map_pixel(0, "0") }
    assert_equal "bad argument #3 to Lota::Image::ImageData#map_pixel (expected number)", error.message
    error = assert_raises(RuntimeError) { image.map_pixel(0, 0, 1, :all) { [0, 0, 0, 0] } }
    assert_equal "bad argument #5 to Lota::Image::ImageData#map_pixel (expected number)", error.message
    error = assert_raises(RuntimeError) { image.map_pixel(0, 0, 1, 1) }
    assert_equal "bad argument #1 to Lota::Image::ImageData#map_pixel (expected function)", error.message
  end

  # Lua's local r, g, b, a takes as many values as the function returns,
  # so an r8 image needs only red back.
  def test_map_pixel_takes_as_few_components_as_the_format_needs
    image = one(:r8)
    image.map_pixel { 1 }

    assert_equal [1.0, 0.0, 0.0, 1.0], image.pixel(0, 0)
    assert_raises(TypeError) { one(:rgba8).map_pixel { [1] } }
  end

  # w_newImageData checks the size, then the format, then the bytes'
  # kind (wrap_Image.cpp:40-66).
  def test_a_sized_image_data_checks_its_size_format_and_bytes
    assert_equal "Invalid image size.", assert_raises(RuntimeError) { ImageData.new(0, 1) }.message
    assert_equal "Invalid image size.", assert_raises(RuntimeError) { ImageData.new(0, 1, :rgba7, 42) }.message
    assert_raises(ArgumentError) { ImageData.new(1, 1, :rgba7, 42) }
    error = assert_raises(TypeError) { ImageData.new(1, 1, :rgba8, true) }
    assert_equal "wrong argument type TrueClass (expected String or Lota::Data)", error.message
    assert_match(/\AInvalid pixel format: rgba7/, assert_raises(ArgumentError) { ImageData.new(1, 1, :rgba7) }.message)
    error = assert_raises(RuntimeError) { ImageData.new(1, 1, :rgba8, "\x00".b) }

    assert_equal "The size of the raw byte string must match the ImageData's actual size in bytes.", error.message
    from_data = ImageData.new(1, 1, :rgba8, one(:rgba8, "\x01\x02\x03\x04".b))

    assert_equal "\x01\x02\x03\x04".b, from_data.string.b
    assert_equal [16, 16], [ImageData.new(16, 16).width, ImageData.new(16, 16).height]
  end

  # Ruby's clone and dup make LÖVE's copy, a new ImageData of its own
  # pixels (w_ImageData_clone).
  def test_clone_and_dup_copy_the_pixels
    image = one(:rgba8, "\x10\x20\x30\x40".b)
    copies = [image.clone, image.dup]
    copies.each { |copy| copy.pixel = 0, 0, 1, 1, 1, 1 }

    assert_equal "\x10\x20\x30\x40".b, image.string.b
    copies.each do |copy|
      assert_equal "\xFF\xFF\xFF\xFF".b, copy.string.b
      assert_equal "ImageData", copy.type
      refute_same image.__send__(:native), copy.__send__(:native)
    end
  end

  # w_ImageData_encode (wrap_ImageData.cpp:237-262): a FileData named
  # Image and the format's name, unless given a name, which it also writes
  # to the save directory.
  def test_encode_makes_a_file_and_writes_it_only_when_named
    image = ImageData.new(3, 2)
    image.pixel = 0, 0, 1, 0, 0, 1
    png = image.encode(:png)

    assert_instance_of Lota::Filesystem::FileData, png
    assert_equal "\x89PNG".b, png.string.b.byteslice(0, 4)
    assert_equal [1.0, 0.0, 0.0, 1.0], ImageData.new(png).pixel(0, 0)
    assert_equal "Image.tga", image.encode(:tga).filename
    in_identity("lota-encode-test") do
      image.encode(:png, "encoded.png")
      contents, = Lota::Filesystem.read("encoded.png")

      assert_equal png.string, contents
      Lota::Filesystem.remove("encoded.png")
    end
  end

  def test_encode_refuses_an_unknown_format
    error = assert_raises(ArgumentError) { ImageData.new(1, 1).encode(:jpg) }

    assert_match(/\AInvalid encoded image format 'jpg', expected one of: /, error.message)
  end

  # w_openFile (wrap_Filesystem.cpp:230-252): a File, or nil and LÖVE's
  # message, each as an Array (rule 4 of
  # doc/contributors/design/translation.md); File:close says whether the file
  # was open (wrap_File.cpp:96-101).
  def test_open_file_returns_a_file_or_nil_and_why
    in_identity("lota-encode-test") do
      Lota::Filesystem.write("opened.txt", "hi")
      file, = Lota::Filesystem.open_file("opened.txt", :r)
      missing = Lota::Filesystem.open_file("missing.txt", :r)

      assert_equal "File", file.object_type
      assert_nil missing.first
      assert_kind_of String, missing.last
      assert_raises(ArgumentError) { Lota::Filesystem.open_file("opened.txt", :x) }
      assert file.close
      refute file.close
      Lota::Filesystem.remove("opened.txt")
    end
  end

  # w_ImageData_paste: the rest of the source by default, from its
  # corner.
  def test_paste_copies_a_rectangle_of_another_image_data
    target = ImageData.new(2, 2)
    source = ImageData.new(2, 2)
    source.map_pixel { [0, 0, 1, 1] }
    target.paste(source, 1, 1)

    assert_equal [0.0, 0.0, 0.0, 0.0], target.pixel(0, 0)
    assert_equal [0.0, 0.0, 1.0, 1.0], target.pixel(1, 1)
    assert_raises(TypeError) { target.paste(nil, 0, 0) }
  end

  def test_format_dimensions_and_linear
    image = ImageData.new(3, 2, :r16f)

    assert_equal :r16f, image.format
    assert_equal [3, 2], image.dimensions
    refute_predicate image, :linear?
    image.linear = true
    assert_predicate image, :linear?
    assert_raises(TypeError) { image.linear = 1 }
  end

  # w_newImageData decodes whatever luax_getdata reads (wrap_Image.cpp:86-99):
  # a file name, a File, which it reads to its end, or any Data.
  def test_an_image_is_decoded_from_a_file_name_a_file_or_any_data
    by_name = ImageData.new("resources/love.png")
    file, = Lota::Filesystem.open_file("resources/love.png", :r)
    bytes = Lota::Data::ByteData.new(File.binread(File.join(Lovetest::RESOURCES, "love.png")))

    [ImageData.new(file), ImageData.new(bytes)].each do |image|
      assert_equal [by_name.width, by_name.height], [image.width, image.height]
      assert_equal by_name.pixel(32, 32), image.pixel(32, 32)
    end
    assert_equal "wrong argument type Symbol (expected filename, File, or Data)",
      assert_raises(TypeError) { ImageData.new(:image) }.message
  end

  # love.image.newCubeFaces (wrap_Image.cpp:129-137, Image.cpp:124-197): the
  # six faces of a cube map in one image, in the order +x, -x, +y, -y, +z,
  # -z, as an Array (rules 4 and 17).
  def test_new_cube_faces_cuts_a_cross_into_six_faces
    cross = ImageData.new(3, 4)
    # +y over (+z, +x, -z) over -y over -x, a pixel for each face.
    { [1, 1] => 0, [1, 3] => 1, [1, 0] => 2, [1, 2] => 3, [0, 1] => 4, [2, 1] => 5 }.each do |(x, y), face|
      cross.pixel = x, y, face / 5.0, 0, 0, 1
    end
    faces = Lota::Image.new_cube_faces(cross)

    assert_equal 6, faces.size
    assert(faces.all?(ImageData))
    assert_equal [1, 1], faces.first.then { |face| [face.width, face.height] }
    faces.each_with_index { |face, index| assert_in_delta index / 5.0, face.pixel(0, 0).first, 1e-6 }
  end

  def test_new_cube_faces_cuts_a_row_or_a_column_of_six
    row = ImageData.new(12, 2)
    column = ImageData.new(2, 12)
    6.times do |face|
      row.pixel = face * 2, 0, face / 5.0, 0, 0, 1
      column.pixel = 0, face * 2, face / 5.0, 0, 0, 1
    end

    [row, column].each do |image|
      faces = Lota::Image.new_cube_faces(image)

      assert_equal [2, 2], [faces.first.width, faces.first.height]
      faces.each_with_index { |face, index| assert_in_delta index / 5.0, face.pixel(0, 0).first, 1e-6 }
    end
  end

  def test_new_cube_faces_refuses_an_image_that_is_no_cube_map
    assert_equal "Unknown cubemap image dimensions!",
      assert_raises(RuntimeError) { Lota::Image.new_cube_faces(ImageData.new(5, 5)) }.message
    assert_raises(TypeError) { Lota::Image.new_cube_faces(:image) }
  end

  private def in_identity(identity)
    previous = Lota::Filesystem.identity
    Lota::Filesystem.identity = identity
    yield
  ensure
    Lota::Filesystem.identity = previous
  end

  # An empty Data has no pixels to read, and LÖVE's own message about the
  # size says so.
  def test_an_empty_data_is_refused_for_its_size
    empty, = Lota::Filesystem.new_file_data("", "empty")

    error = assert_raises(RuntimeError) { ImageData.new(1, 1, :rgba8, empty) }
    assert_match(/size of the raw byte string must match/i, error.message)
  end
end
