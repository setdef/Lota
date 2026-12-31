# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/bindings/port"
require_relative "../../tasks/bindings/binding_list"
require_relative "../../tasks/bindings/survey"

# What the port makes of a shape of wrap function that no LÖVE function at
# the pinned commit has, and that a later one may. Each is written here as
# LÖVE writes its wrap functions, and read by the parsers that read LÖVE's.
# test/tasks/bindings/port_test.rb ports LÖVE's own.
class BindingsPortShapesTest < Minitest::Test
  HEADER = <<~CPP
    class Thing
    {
    public:
    	Thing *self() const;
    };
  CPP

  # The Port of a module function love.thing.thing whose wrap function's
  # body is +body+.
  def port(body, arguments: nil, helpers: {}, checks: {}, header: HEADER)
    source = Bindings::CppSource.new("src/modules/thing/wrap_Thing.cpp", "int w_thing(lua_State *L)\n{\n#{body}}\n")
    wrap = Bindings::WrapFile.new(source)
    definition = wrap.functions.first
    function = Bindings::Catalog::LoveFunction.new(module_name: "thing", type_name: nil, lua_name: "thing",
      file: source.path, line: 1, definition:, wrap:)
    analysis = Bindings::Analysis.new(definition, source, helpers:)
    entry = Bindings::Survey::Entry.new(function:, analysis:, translation: nil, source: :cpp)
    binding = Bindings::BindingList::Generated.new(love_name: function.love_name, arguments:, assume: {}, reason: nil)
    types = Bindings::CppTypes.new([Bindings::CppSource.new("src/modules/thing/Thing.h", header)])
    Bindings::Port.new(entry, binding, native_name: "thing", types:, module_class: "Thing", helpers:, checks:)
  end

  def refusal(body, **)
    assert_raises(Bindings::Port::Unsupported) { port(body, **).rbs }.message
  end

  # A count of arguments smaller than what LÖVE requires would otherwise
  # write the argument's position where the value it reads goes.
  def test_a_required_read_that_the_binding_leaves_out_is_refused
    expected = "love.thing.thing reads argument 2, which its binding leaves out, with no default"

    assert_equal expected, refusal("\tdouble x = luaL_checknumber(L, 2);\n\tinstance()->set(x);\n\treturn 0;\n",
      arguments: 1)
    assert_equal expected, refusal("\tinstance()->set(lua_toboolean(L, 2));\n\treturn 0;\n", arguments: 1)
    assert_equal expected,
      refusal("\tThing *t = luax_checkthing(L, 2);\n\tt->go();\n\treturn 0;\n", arguments: 1,
        helpers: { "luax_checkthing" => "Thing" })
  end
end
