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
  def port(body, arguments: nil, assume: {}, helpers: {}, checks: {}, header: HEADER)
    source = Bindings::CppSource.new("src/modules/thing/wrap_Thing.cpp", "int w_thing(lua_State *L)\n{\n#{body}}\n")
    wrap = Bindings::WrapFile.new(source)
    definition = wrap.functions.first
    function = Bindings::Catalog::LoveFunction.new(module_name: "thing", type_name: nil, lua_name: "thing",
      file: source.path, line: 1, definition:, wrap:)
    analysis = Bindings::Analysis.new(definition, source, helpers:)
    entry = Bindings::Survey::Entry.new(function:, analysis:, translation: nil, source: :cpp)
    binding = Bindings::BindingList::Generated.new(love_name: function.love_name, arguments:, assume:, reason: nil)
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

  def test_an_optional_read_that_the_binding_leaves_out_takes_loves_default
    code = port("\tdouble x = luaL_optnumber(L, 2, 5);\n\tinstance()->set(x);\n\treturn 0;\n", arguments: 1).definition

    assert_includes code, "instance()->set(5)"
  end

  def test_a_value_pushed_where_nothing_is_returned_is_refused
    assert_equal "love.thing.thing pushes a result it does not return",
      refusal("\tint w = 0;\n\tlua_pushinteger(L, w);\n\treturn 0;\n")
  end

  def test_a_number_that_is_no_integer_and_no_float_is_refused
    assert_equal "love.thing.thing pushes b (bool) with lua_pushnumber",
      refusal("\tbool b = true;\n\tlua_pushnumber(L, b);\n\treturn 1;\n")
  end

  # v is no C array that the body declares, so nothing says what it holds.
  def test_an_element_of_no_declared_array_is_refused
    assert_equal "love.thing.thing pushes v[0], whose C++ type the headers do not give",
      refusal("\tlua_pushnumber(L, v[0]);\n\treturn 1;\n")
  end

  def test_objects_that_are_released_only_in_part_are_refused
    body = "\tThing *a = make();\n\tThing *b = make();\n\tluax_pushtype(L, a);\n\tluax_pushtype(L, b);\n" \
      "\ta->release();\n\treturn 2;\n"

    assert_equal "love.thing.thing releases some of the objects it pushes and not others", refusal(body)
  end

  def test_one_result_of_one_of_two_types_is_refused
    body = "\tdouble x = 0;\n\tif (lua_toboolean(L, 1))\n\t\tlua_pushnumber(L, x);\n\telse\n" \
      "\t\tlua_pushstring(L, \"x\");\n\treturn 1;\n"

    assert_equal "love.thing.thing returns Float or String", refusal(body)
  end

  # A binding that assumes a test ports a body that the analysis couldn't
  # read whole, whose other statements may be anything.
  def test_a_return_of_something_that_is_no_count_and_no_call_is_refused
    body = "\tif (lua_toboolean(L, 1))\n\t\treturn 0;\n\treturn count;\n"

    assert_equal "love.thing.thing returns count", refusal(body, assume: { "lua_toboolean(L,1)" => false })
  end

  # LÖVE's own checks name one condition each. One with two is bracketed
  # behind the test that the object is given.
  def test_a_check_of_two_conditions_on_an_optional_object_is_bracketed
    check = Bindings::Catalog::Check.new(variable: "t", condition: "!t->a() || !t->b()", message: '"gone"')
    body = "\tThing *t = nullptr;\n\tif (!lua_isnoneornil(L, 1))\n\t\tt = luax_checkthing(L, 1);\n" \
      "\tinstance()->set(t);\n\treturn 0;\n"

    code = port(body, helpers: { "luax_checkthing" => "Thing" }, checks: { "luax_checkthing" => check }).definition

    assert_includes code, "if (argument1.has_value() && (!argument1.value()->a() || !argument1.value()->b())) {"
  end

  # A field that a check compares with 0 is compared with nullptr only where
  # it is a pointer, as clang-tidy's modernize-use-nullptr asks.
  def test_a_check_of_a_number_field_compares_it_with_0
    check = Bindings::Catalog::Check.new(variable: "t", condition: "t->count == 0", message: '"gone"')
    header = "class Thing\n{\npublic:\n\tint count;\n};\n"

    code = port("\tThing *t = luax_checkthing(L, 1);\n\tt->go();\n\treturn 0;\n",
      helpers: { "luax_checkthing" => "Thing" }, checks: { "luax_checkthing" => check }, header:).definition

    assert_includes code, "->count == 0) {"
  end

  # An auto that takes what a method returns stays auto, since only a
  # vector is what a loop over it has to know.
  def test_a_value_the_module_returns_that_is_no_list_stays_auto
    code = port("\tauto x = instance()->self();\n\tx->go();\n\treturn 0;\n").definition

    assert_includes code, "x = instance()->self();"
    refute_includes code, "Thing * x"
  end

  def test_an_integer_that_love_reads_into_a_float_is_read_as_a_long
    code = port("\tdouble n = luaL_checkinteger(L, 1);\n\tinstance()->set(n);\n\treturn 0;\n").definition

    assert_includes code, "NumberOrText<long long> n"
  end

  # A name the headers give no parameter for is its position.
  def test_an_argument_of_an_unknown_method_is_named_by_its_position
    code = port("\tinstance()->missing(luaL_checknumber(L, 1));\n\treturn 0;\n").definition

    assert_includes code, "w_thing(NumberOrText<double> argument1)"
  end

  def test_an_object_passed_to_a_method_the_headers_do_not_have_is_not_const
    code = port("\tThing *t = luax_checkthing(L, 1);\n\tt->missing();\n\treturn 0;\n",
      helpers: { "luax_checkthing" => "Thing" }).definition

    assert_includes code, "w_thing(Thing *t)"
  end

  def test_an_object_called_only_through_const_methods_that_take_arguments_is_const
    header = "class Thing\n{\npublic:\n\tvoid look(int at) const;\n};\n"
    code = port("\tThing *t = luax_checkthing(L, 1);\n\tt->look(2);\n\treturn 0;\n",
      helpers: { "luax_checkthing" => "Thing" }, header:).definition

    assert_includes code, "w_thing(const Thing *t)"
  end

  def test_a_cast_of_an_object_to_another_type_is_kept
    code = port("\tThing *t = luax_checkthing(L, 1);\n\tinstance()->set((Other *) t);\n\treturn 0;\n",
      helpers: { "luax_checkthing" => "Thing" }).definition

    assert_includes code, "instance()->set((Other *) t)"
  end

  SOURCE = <<~CPP
    class Thing
    {
    public:
    	Thing *self() const;
    	Thing *next() const;
    };
  CPP

  # What an auto holds says whether it is a pointer, as clang-tidy's
  # readability-qualified-auto asks of one, and const where nothing changes
  # it.
  def test_an_auto_pointer_that_is_changed_is_not_const
    body = "\tThing *t = luax_checkthing(L, 1);\n\tauto next = t->next();\n\tnext = next->next();\n" \
      "\tnext->go();\n\treturn 0;\n"

    code = port(body, helpers: { "luax_checkthing" => "Thing" }, header: SOURCE).definition

    assert_includes code, "auto *next = t->next();"
  end

  def test_an_auto_pointer_that_is_used_is_a_const_pointer_to_what_it_may_change
    body = "\tThing *t = luax_checkthing(L, 1);\n\tauto next = t->next();\n\tnext->go();\n\treturn 0;\n"

    code = port(body, helpers: { "luax_checkthing" => "Thing" }, header: SOURCE).definition

    assert_includes code, "\nauto *const next = t->next();"
  end

  def test_a_number_cast_to_lua_integer_past_the_last_argument_is_a_long
    code = port("\tinstance()->set((lua_Integer) luaL_optnumber(L, 2, 5));\n\treturn 0;\n", arguments: 1).definition

    assert_includes code, "instance()->set(static_cast<long long>(5))"
  end

  def test_a_value_of_a_local_that_is_no_parameter_keeps_its_cast
    code = port("\tInfo info = instance()->info();\n\tinstance()->set((int) info.value);\n\treturn 0;\n").definition

    assert_includes code, "instance()->set(static_cast<int>(info.value));"
  end

  def test_a_copy_of_a_string_that_is_no_parameter_is_kept
    body = "\tconst char *s = name();\n\tinstance()->set(std::string(s.c_str()), luaL_checknumber(L, 1));\n\treturn 0;\n"

    code = port(body).definition

    assert_includes code, "std::string(s.c_str())"
  end

  # luax_optboolean takes its default for a nil, which a test that the
  # argument is given can't stand for.
  def test_a_boolean_that_is_tested_and_read_with_a_default_is_refused
    body = "\tbool b = false;\n\tif (!lua_isnoneornil(L, 1))\n\t\tb = luax_optboolean(L, 1, true);\n" \
      "\tinstance()->set(b);\n\treturn 0;\n"

    assert_equal "love.thing.thing tests whether its boolean argument1 is given", refusal(body)
  end

  def test_a_form_that_returns_no_count_returns_nothing
    body = "\tif (lua_toboolean(L, 1))\n\t\treturn luaL_error(L, \"no\");\n\treturn 0;\n"

    assert_includes port(body, assume: { "lua_toboolean(L,1)" => true }).rbs, "-> nil"
  end

  def test_a_number_that_love_casts_to_the_type_it_pushes
    code = port("\tdouble x = 0;\n\tlua_pushnumber(L, (float) x);\n\treturn 1;\n").definition

    assert_includes code, "return static_cast<double>(static_cast<float>(x));"
  end

  def test_a_method_called_on_what_is_no_object_of_the_modules_keeps_its_arguments
    code = port("\tHelper h;\n\th.set(luaL_checknumber(L, 1));\n\treturn 0;\n").definition

    assert_includes code, "h.set(argument1.value)"
  end
end
