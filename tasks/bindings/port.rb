# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "analysis"
require_relative "calls"
require_relative "list_loop"
require_relative "patched_call"
require_relative "positions"
require_relative "records"
require_relative "rules"
require_relative "table_argument"

module Bindings
  # One wrap function, ported to a Rice binding.
  #
  # A wrap function reads its arguments from the Lua stack, calls the
  # engine, and pushes its results. A binding does the same with C++
  # parameters and a return value, so the port keeps LÖVE's own statements,
  # in LÖVE's order, and replaces only what touches Lua: a read becomes a
  # parameter, a push becomes the return value, luaL_error becomes a
  # love::Exception (which Lota's error translation passes to Ruby), and
  # luax_enumerror becomes raise_enum_error. A form the binding list
  # leaves out is pruned first, by the conditions that select it. Anything
  # else that touches Lua stops the port with Unsupported, naming it,
  # rather than guessing.
  class Port
    # A body or form the port cannot write.
    class Unsupported < StandardError; end

    # A parameter of the binding: one argument of the wrap function.
    #
    # [index] Its Lua stack position.
    # [name] Its C++ and Ruby name, in snake_case.
    # [kind] Its Analysis::Read kind.
    # [cpp] The C++ type LÖVE reads it as, before std::optional.
    # [object] The class of an :object parameter.
    # [optional] Whether a game may give nil for it, or leave it out, so it
    #   is a std::optional: the binding tests for it at run time
    #   (lua_isnoneornil), or reads it with a default (luaL_optnumber).
    # [default] The C++ literal LÖVE's read takes for it where it is nil or
    #   left out, or what Rice passes for a boolean LÖVE reads that way, and
    #   nil where there is neither.
    # [checked] Whether it is optional only because it follows an optional
    #   parameter, as a Ruby method's positional parameters must, while LÖVE
    #   reads it with a check: the form that reads it requires it. An
    #   optional parameter LÖVE reads with a check is required there too
    #   (read_value), since no test of its presence need guard that read
    #   (w_setStencilState tests its first two arguments together).
    # [nullable] Whether it is an object that Ruby passes nil for, as a null
    #   pointer, where LÖVE's helper returns one (optional_helpers).
    class Parameter < Data.define(:index, :name, :kind, :cpp, :object, :optional, :default, :checked, :nullable)
      def initialize(nullable: false, **members)
        super
      end

      # Its C++ declaration. An optional class, such as a String, is taken
      # by reference, as the class itself is: Rice converts it once.
      def declaration
        return "const std::optional<#{base}> &#{name}" if optional && cpp.end_with?("&")
        return "std::optional<#{base}> #{name}" if optional
        return "const #{base} &#{name}" if kind == :string
        return "#{cpp} #{name}_given" if moved?

        cpp.end_with?("*") ? "#{cpp}#{name}" : "#{base} #{name}"
      end

      # The numbers clang-tidy's readability-magic-numbers lets stand in a
      # default (its IgnoredIntegerValues and IgnoredFloatingPointValues,
      # and zero).
      PLAIN_DEFAULTS = %w[0 1 2 3 4 0.0 1.0 100.0].freeze

      # Whether its default is a number clang-tidy's
      # readability-magic-numbers refuses in the binding.
      def magic_default?
        !default.nil? && default.match?(/\A-?\d+(?:\.\d+)?\z/) && !PLAIN_DEFAULTS.include?(default.delete_prefix("-"))
      end

      # Its Rice::Arg, with what Rice passes when it is left out.
      def rice_arg
        return %(Rice::Arg("#{name}") = std::optional<#{base}>()) if optional
        return %(Rice::Arg("#{name}") = #{default}) if kind == :boolean && default

        %(Rice::Arg("#{name}"))
      end

      # Its RBS.
      def rbs
        type = {
number: "number_or_text",
integer: "number_or_text",
string: "text_or_number",
boolean: "bool",
truthy: "bool",
touch_id: "Integer",
object:,
list: object,
placement: "Array[number_or_text] | Transform",
}.fetch(kind)
        type = "(#{type})" if type.include?("|")
        # luax_optboolean takes nil, as it takes anything, for its default.
        return "#{type}? #{name}" if nullable
        return "?#{type}? #{name}" if optional || (kind == :boolean && default)

        "#{type} #{name}"
      end

      # Its type without references and const, for std::optional. A number or
      # text has the type that says which values it takes
      # (native/arguments.hpp): LÖVE's readers convert between the two, but a
      # touch's id is a light userdata, which Lua converts to neither.
      def base
        case kind
        when :number, :integer then "NumberOrText<#{cpp}>"
        when :touch_id then "NumberOnly<#{cpp}>"
        when :string then "TextOrNumber"
        else cpp.sub(/\Aconst\s+/, "").delete("&").strip
        end
      end

      # Whether it's a Ruby value that the port takes by value, as Rice hands
      # it over, and moves into a const one.
      def moved?
        kind in :list | :placement
      end

      # Whether it's a number, whose C++ type holds it as its value.
      def number?
        kind in :number | :integer | :touch_id
      end
    end

    # What a lua_Integer is in Lota, which has no Lua: the 64-bit integer
    # Lua holds.
    LUA_INTEGER = "long long"
    INTEGRAL = /\A(?:const\s+)?(?:unsigned\s+|signed\s+)?(?:int|long|short|long long|size_t|ptrdiff_t|u?int\d+(?:_t)?|lua_Integer)\z/
    # An integer of one byte, which Rice would give Ruby as a character, so
    # it is returned as the int it widens to.
    BYTE = /\A(?:u?int8(?:_t)?|(?:un)?signed char|char)\z/
    # The readers that return a Lua number as a float.
    FLOAT_READERS = %w[luax_checkfloat luax_tofloat].freeze
    FLOATING = /\A(?:const\s+)?(?:float|double|lua_Number)\z/
    # What only Lua's API names: the lua_State, or a function of Lua's or
    # LÖVE's Lua glue, which a statement the port does not translate still
    # calls.
    LUA_LEFT = /\bL\b|\b(?:lua|luaL|luax)_\w+\s*\(|\bLUA_\w+/
    COUNT_TEST = /lua_gettop\s*\(\s*L\s*\)\s*(>=|>|<=|<)\s*(\d+)/
    # The pushes of an engine object: luax_pushshape and luax_pushjoint push
    # a Shape or a Joint as the class its type names (wrap_Shape.cpp:36-63,
    # wrap_Joint.cpp:44-76), and nil for none, as Rice wraps a pointer as the
    # most derived class Lota::Native binds for it, and nullptr as nil.
    OBJECT_PUSHERS = %w[luax_pushtype luax_pushshape luax_pushjoint].freeze
    # A C array LÖVE declares (int v[3]), which the port declares as a
    # std::array, as clang-tidy's modernize-avoid-c-arrays asks.
    C_ARRAY = /\A([\w:]+)\s+(\w+)\s*\[\s*(\d+)\s*\]\z/
    # A number's C++ type, as LÖVE casts to it.
    NUMERIC = /(?:unsigned\s+)?(?:int|long|short|char)|float|double|size_t|ptrdiff_t|u?int(?:8|16|32|64)/
    # A C-style cast to a number, (size_t) offset, or one that looks like a
    # call, int(size), up to what it casts.
    CAST = /\(\s*(?<type>#{NUMERIC})\s*\)\s*(?=[\w(])|(?<![\w:<>.])(?<type>#{NUMERIC})(?=\()/
    # What a cast applies to, once its brackets are found: a name, and any
    # calls, subscripts, and members after it.
    OPERAND = /\G(?:[\w:]+(?:<[\w:\s*]+>)?|->|\.)/
    # A call that raises an error, where nothing returns its result.
    RAISES = /\A(?:luax_enumerror|luaL_error)\s*\(/
    # A declaration of a vector, which is empty with no initializer.
    VECTOR = /\Astd::vector\s*<[^;=]*>\s+\w+\z/
    RELEASE = /\A(\w+)\s*->\s*release\s*\(\s*\)\z/
    STRING_READERS = {
"luaL_checkstring" => :c_str,
"luaL_checklstring" => :c_str,
"luaL_optstring" => :c_str,
"luax_checkstring" => :string,
"lua_tostring" => :c_str,
}.freeze
    # A C++ null pointer, as an optional read's default.
    NULL_POINTER = /\A(?:nullptr|NULL|0)\z/
    # The reads of a port that can raise: of a missing argument (required),
    # or of a boolean that is not true or false (check_boolean).
    RAISING_READ = /\b(?:required|check_boolean)\(/

    # A number LÖVE writes in a comparison or a division, with what it
    # limits or divides, a variable or a getter's call. A string literal
    # matches first, so that a number in a message isn't one.
    UNNAMED = %r{"(?:[^"\\]|\\.)*"|\b(?<subject>\w+)(?<read>\.value|\(\))?(?<between>\s*(?<operator>[<>]=?|/)\s*)(?<number>0x\h+|\d+(?:\.\d+)?)(?<suffix>[uUlLfF]*)\b}

    attr_reader :function, :native_name, :parameters, :self_parameter

    # [entry] The Survey::Entry of a readable wrap function.
    # [binding] Its BindingList::Generated entry.
    # [native_name] Its name in Lota::Native.
    # [types] A CppTypes.
    # [module_class] The class LÖVE's instance() names in its wrap file.
    # [helpers] LÖVE's luax_check* helpers, to the classes they check for
    #   (Catalog#helpers).
    # [main_thread] The Lota module to name when a method checks for the
    #   main thread (Lota::Graphics), or nil when any thread may call it.
    # [checks] The helpers that check the object they read, to their
    #   Catalog::Check (Catalog#checks).
    # [optional_helpers] The helpers that read an object or return a null
    #   pointer, to the helper each reads it with (Catalog#optional_helpers).
    # [guards] The helpers that check a condition of the module's, to
    #   their Catalog::Check (Catalog#guards).
    def initialize(entry, binding, native_name:, types:, module_class:, helpers: {}, main_thread: nil, checks: {},
      guards: {}, optional_helpers: {}
    )
      @function = entry.function
      @analysis = entry.analysis
      @table_index = binding.assume.filter_map { |test, held| test[/\Alua_istable\(L, (\d+)\)\z/, 1]&.to_i if held }.first
      @types = types
      @module_dir = File.dirname(@function.wrap.path)
      @patched = patched_call
      # What stops the analysis may be in a form the binding leaves out.
      readable = @analysis&.readable? || (binding.assume.any? && @analysis&.statements) || @patched
      raise Unsupported, "#{@function.love_name} is not readable" unless readable

      @native_name = native_name
      @form = binding.native
      @nil_when = binding.nil_when
      @helpers = helpers.merge(optional_helpers.transform_values { |checked| helpers.fetch(checked) })
      @checks = checks.merge(optional_helpers.transform_values { |checked| checks[checked] }.compact)
      @optional_helpers = optional_helpers
      @guards = guards
      @module_class = module_class
      @main_thread = main_thread
      @offset = @function.type_name ? 1 : 0
      @arity = binding.arguments ? binding.arguments + @offset : Float::INFINITY
      @assume = binding.assume.transform_keys { |key| key.gsub(/\s+/, "") }
      @body = named_lists(Records.read(pruned_form))
      loop = ListLoop.new(@body, @analysis)
      @list = loop.list?
      @body = loop.statements if @list
      @elements = loop.elements.merge(@patched&.locals.to_h)
      collect
    end

    # The C++ name of the ported function: LÖVE's own (w_getWidth), with
    # a double underscore made single, since C++ reserves names with one
    # (w_RandomGenerator__random). One of several forms has its native name
    # after LÖVE's (w_unmount_unmount_data).
    def cpp_name
      [@function.definition.name.squeeze("_"), @form&.delete("?=")].compact.join("_")
    end

    # Whether it binds a module function rather than a method.
    def singleton?
      @function.type_name.nil?
    end

    # Its wrap file and lines, as a citation.
    def citation
      definition = @function.definition
      "#{File.basename(@function.wrap.path)}:#{definition.line}-#{definition.end_line}"
    end

    # The C++ function.
    def definition
      @definition ||= begin
        @result_mode = result_mode
        body = emit(constructed(@body), top: true)
        lua = body.find { |line| line.match?(LUA_LEFT) }
        raise Unsupported, "#{@function.love_name} still reaches Lua after its port: #{lua.strip}" if lua

        body = named_numbers(body)
        body.unshift(*helper_checks)
        # Room for the most values it returns, so Ruby keeps them in the
        # Array's own slot: grown by push past three, an Array moves them
        # to a buffer from malloc, which Ruby 4.1 counts toward a major
        # collection (oldmalloc). The count is a named constant, as
        # clang-tidy asks of every number above four.
        if @result_mode == :many
          body.unshift("constexpr long most_results = #{returns(@body).max};",
            "Rice::Array results(rb_ary_new_capa(most_results));")
        end
        body.unshift(*parameters.select(&:moved?).map { |given| "const #{given.cpp} #{given.name} = std::move(#{given.name}_given);" })
        body.unshift("require_main_thread(MODULE);") if @main_thread && !singleton?
        params = ([@self_parameter && "#{self_const? ? 'const ' : ''}#{@self_parameter[:type]} &#{@self_parameter[:name]}"] +
          parameters.map(&:declaration)).compact
        <<~CPP
          // #{@function.love_name}: #{@function.definition.name} (#{citation}).
          #{return_type} #{cpp_name}(#{params.join(', ')}) {
          #{body.join("\n")}
          }
        CPP
      end
    end

    # The Rice call that binds it, on a Rice::Module or Data_Type.
    def registration
      args = parameters.map(&:rice_arg)
      args << "Rice::Return().takeOwnership()" if owned?
      kind = singleton? ? "function" : "method"
      ".#{kind}(#{[%("#{native_name}"), "&#{cpp_name}", *args].join(', ')})"
    end

    # The constants it declares for the defaults of its parameters that are
    # magic numbers, as C++ lines, each named for the function and the
    # parameter (W_VIBRATE_SECONDS).
    def default_constants
      parameters.select(&:magic_default?).map do |parameter|
        "constexpr #{parameter.cpp} #{default_constant(parameter)} = #{parameter.default};"
      end
    end

    # The engine classes of the objects it returns (luax_pushtype), whose
    # headers its file includes.
    def result_classes
      results.filter_map { |cpp, _rbs| cpp.delete("*").strip.split("::").last if cpp&.end_with?("*") }
    end

    # The engine classes of the objects it takes, on their own or in an Array,
    # whose headers its file includes.
    def argument_classes
      parameters.filter_map do |parameter|
        (parameter.kind == :list) ? parameter.object[/\AArray\[([A-Z]\w*)\]\z/, 1] : parameter.object
      end
    end

    # Whether Ruby owns the object it returns: the wrap function pushes a
    # new object and releases its own reference (luax_pushtype, then
    # release), so the reference it was made with goes to the Ruby wrapper
    # (Return().takeOwnership(), native/binding.hpp), which the port does
    # not release.
    def owned?
      return @owned if defined?(@owned)

      released = []
      walk_texts(@body) { |text, _node| released << Regexp.last_match(1) if text =~ RELEASE }
      pushed = pushes(@body).select { |push| OBJECT_PUSHERS.include?(push.base_name) }.map { |push| push.arguments[1].strip }
      owned = pushed.map { |name| released.include?(name) }.uniq
      raise Unsupported, "#{@function.love_name} releases some of the objects it pushes and not others" if owned.size > 1
      raise Unsupported, "#{@function.love_name} releases #{(released - pushed).join(', ')}, which it does not push" if (released - pushed).any?

      @owned = owned.first || false
    end

    # Its RBS signature.
    def rbs
      definition
      params = parameters.map(&:rbs).join(", ")
      returns = (native_name.end_with?("=") && parameters.size == 1) ? parameters.first.rbs.split.first : rbs_result
      "def #{singleton? ? 'self.' : ''}#{native_name}: (#{params}) -> #{returns}"
    end

    # The types its results take, as [C++, RBS] pairs, in push order.
    def results
      @results ||= pushes(@body).reject { |push| own_object?(push) }.map { |push| result_type(push) }
    end

    # Whether +push+ pushes the method's own object back, as
    # w_Transform_translate does for Lua's chaining (lua_pushvalue(L, 1)).
    # The Ruby wrapper returns itself instead, so the port returns nothing
    # for it.
    private def own_object?(push)
      !singleton? && push.base_name == "lua_pushvalue" && push.arguments[1].strip == "1"
    end

    # Whether the method's object is only read: every method the body
    # calls on it is a const method, by LÖVE's headers.
    private def self_const?
      name = @self_parameter[:name]
      calls = []
      walk_texts(@body) do |text, _node|
        Calls.in(text).each { |call| calls << call if call.member && call.receiver == name }
      end
      helper_checks.each do |text|
        Calls.in(text).each { |call| calls << call if call.member && call.receiver == name }
      end
      calls.all? do |call|
        count = call.arguments.size
        method = @types.methods(self_type, call.base_name, module_dir: @module_dir).find do |candidate|
          candidate.parameters.size == count
        end
        method&.const
      end
    end

    private def return_type
      case @result_mode
      when :none then "void"
      when :list then "Rice::Array"
      when :record then "Rice::Hash"
      when :one then optional_result? ? "std::optional<#{results.filter_map(&:first).first}>" : results.filter_map(&:first).first
      else "Rice::Array"
      end
    end

    # Whether the one value a form returns is a value, not an object, that
    # it pushes as nil on another path, as w_Texture_getDebugName pushes
    # nil for a texture with no name: a std::optional, which Rice returns
    # as nil when it is empty.
    private def optional_result?
      types = results.map(&:first)
      types.include?(nil) && types.compact.any? && types.compact.none? { |type| type.end_with?("*") }
    end

    private def rbs_result
      case result_mode
      when :none then "nil"
      when :list then "Array[#{record? ? record_rbs : results.map(&:last).uniq.join(' | ')}]"
      when :record then record_rbs
      when :one then one_result_rbs
      else many_results_rbs
      end
    end

    # Whether what the form returns has named fields (Records).
    private def record?
      @body.any? { |node| node.each_node.any? { |inner| inner.kind == :record } }
    end

    # The RBS of a table with a field for each push that names one: an Array of
    # the values in a list, and a Hash on its own.
    private def record_rbs
      return "[#{results.map(&:last).join(', ')}]" if @list

      fields = pushes(@body).map { |push| "#{push.arguments[2].delete('"')}: #{result_type(push).last}" }
      "{ #{fields.join(', ')} }"
    end

    # The RBS of the Array a form that returns several values returns: a
    # tuple of their types where every path returns the same values, in
    # the order it pushes them (w_getDesktopDimensions' width and height),
    # and an Array of any of them otherwise.
    private def many_results_rbs
      return "[#{results.map(&:last).join(', ')}]" if returns(@body) == [results.size] && !io_error? && !results.empty?

      "Array[#{(results.map(&:last) + (io_error? ? %w[nil String] : [])).uniq.join(' | ')}]"
    end

    # The RBS of the one value a form returns: an object or nil where it
    # pushes nil on a path (w_Decoder_decode).
    private def one_result_rbs
      types = results.map(&:last).uniq
      types << "nil" if returns(@body).include?(0) || @nil_when
      return types.first if types.size == 1
      raise Unsupported, "#{@function.love_name} returns #{types.join(' or ')}" unless types.size == 2 && types.include?("nil")

      "#{(types - ['nil']).first}?"
    end

    # Rule 4: a function that returns several values returns an Array of
    # all of them, whatever it returns on the way, so a form that can
    # return more than one value returns an Array on every path, empty
    # where LÖVE returns none (doc/contributors/design/translation.md). A form
    # that returns one value on some paths and none on others is not one rule 4
    # covers.
    private def result_mode
      return :list if @list
      return :record if record?

      counts = returns(@body)
      return :none if counts == [1] && pushes(@body).all? { |push| own_object?(push) } && !pushes(@body).empty?
      return :many if counts.max > 1
      return :one if counts.sort == [0, 1] && results.all? { |cpp, _| cpp.to_s.end_with?("*") }
      raise Unsupported, "#{@function.love_name} returns #{counts.join(' or ')} values in the bound form" if counts.uniq.size > 1

      (counts.first == 0) ? :none : :one
    end

    # Whether the form returns luax_ioError's nil and message on a path.
    private def io_error?
      found = false
      walk_texts(@body) { |text, node| found ||= node.kind == :return && text.start_with?("luax_ioError") }
      found
    end

    # Each check a helper makes of the object it reads, as the helper makes
    # it before the wrap function goes on (luax_checkbody's "Attempt to use
    # destroyed body."), on the method's object or the parameter it reads.
    # A pointer compared with 0 is compared with nullptr, as clang-tidy's
    # modernize-use-nullptr asks. An object read only when given, as
    # w_computeLinearStiffness reads its second Body (wrap_Physics.cpp:
    # 805-808), is checked only when given, as LÖVE checks it only then.
    private def helper_checks
      @reads.uniq { |read| read[:index] }.filter_map do |read|
        check = @checks[read[:call].base_name] or next
        given = nil
        target = if read[:index] == 1 && @offset == 1
          "#{@self_parameter[:name]}."
        else
          parameter = parameters.find { |candidate| candidate.index == read[:index] } or next
          given = "#{parameter.name}.has_value()" if parameter.optional
          given = "#{parameter.name} != nullptr" if parameter.nullable
          parameter.optional ? "#{parameter.name}.value()->" : "#{parameter.name}->"
        end
        variable = Regexp.escape(check.variable)
        condition = check.condition.gsub(/\b#{variable}\s*->\s*(\w+)\s*==\s*0\b/) do
          field = Regexp.last_match(1)
          type = @types.field(helper_type(read[:call]), field, module_dir: @module_dir).to_s
          "#{check.variable}->#{field} == #{type.include?('*') ? 'nullptr' : '0'}"
        end
        condition = condition.gsub(/\b#{variable}\s*->\s*/, target)
        condition = "#{given} && #{condition.include?('||') ? "(#{condition})" : condition}" if given
        "if (#{condition}) {\nthrow love::Exception(#{check.message});\n}"
      end
    end

    # The PatchedCall that the wrap function leaves its results to, or nil
    # where it pushes them itself, or where no patch says what the method does.
    private def patched_call
      call = PatchedCall.new(@analysis&.statements.to_a) do |receiver, method|
        @types.patched_method(@analysis.type_of(receiver), method, module_dir: @module_dir)
      end
      call if call.readable?
    end

    # --- Pruning: the statements of the bound form.

    # The statements of the bound form. Where it reads a table, they read
    # the Array that Ruby passes for it.
    private def pruned_form
      return @patched.statements if @patched
      nodes = TableArgument.without_flags(@analysis.statements)
      @positions = Positions.new(nodes)
      nodes = Positions.without_counts(prune(nodes))
      return declared_where_read(nodes) unless @table_index

      @table = TableArgument.new(@table_index, @helpers)
      @table.statements(nodes)
    end

    # +nodes+, with each variable that LÖVE declares for both of its forms
    # and the bound one then reads an argument into, as w_newFrictionJoint's
    # xB is (wrap_Physics.cpp:530-543), declared where it's read. A read is
    # used where its variable is, and clang-tidy's
    # bugprone-easily-swappable-parameters refuses numbers that are each read
    # in a statement of their own. A variable that something else uses first,
    # as w_setX's x is filled with the pointer's position, stays as it
    # is.
    private def declared_where_read(nodes)
      nodes.each_with_object([]) do |node, kept|
        name = node.text[/\A(\w+)\s*=(?!=)/, 1]
        reads = name && Calls.in(node.text).any? { |call| Analysis::READERS.key?(call.base_name) }
        named = reads ? kept.select { |earlier| earlier.each_node.any? { |inner| inner.text.match?(/\b#{name}\b/) } } : []
        declaration = named.first if named.one? && named.first.text.match?(/\A[\w:]+\s+#{name}\z/)
        kept.delete(declaration) if declaration
        kept << (declaration ? node.with(text: declaration.text.sub(/#{name}\z/, node.text)) : node)
      end
    end

    private def prune(nodes)
      nodes.each_with_object([]) do |node, kept|
        node = node.with(text: @positions.numbered(chosen(node.text)))
        next if @positions.set?(node.text)

        case node.kind
        when :block, :catch then kept.concat(prune(node.body))
        when :if then kept.concat(prune_if(node))
        when :loop then kept << node.with(body: branch(node.body))
        when :try then kept << node.with(body: prune(node.body), alternative: prune(node.alternative))
        else kept << node
        end
        break kept if ends?(kept.last)
      end
    end

    # +nodes+, with each list the module returns to an auto declared with its
    # type, as w_pause's sources are (wrap_Audio.cpp:186), so that the loop
    # over it can tell what it holds.
    private def named_lists(nodes)
      nodes.map do |node|
        match = node.text.match(/\Aauto\s+(?<name>\w+\s*=\s*instance\(\)\s*->\s*(?<method>\w+)\s*\((?<arguments>.*)\))\z/m) or next node
        type = method_type(@module_class, match[:method], match[:arguments]).to_s
        type.start_with?("std::vector") ? node.with(text: "#{type} #{match[:name]}") : node
      end
    end

    # +text+ with a choice between two values that the bound form decides
    # made the value it takes.
    private def chosen(text)
      text.sub(/(?<==)\s*(?<test>[^=?"]+?)\s*\?\s*(?<yes>[^:"]+?)\s*:\s*(?<no>[^:"]+)\z/) do |choice|
        match = Regexp.last_match
        { true => " #{match[:yes]}", false => " #{match[:no]}" }.fetch(@assume[match[:test].gsub(/\s+/, "")], choice)
      end
    end

    private def prune_if(node)
      case condition(node.text)
      when true then prune(node.body)
      when false then prune(node.alternative)
      else [node.with(body: branch(node.body), alternative: branch(node.alternative))]
      end
    end

    # The statements of a branch that the binding takes at run time, which
    # can't work out a position for what follows it.
    private def branch(nodes)
      before = @positions.dup
      prune(nodes).tap { raise Unsupported, "#{@function.love_name} works out a position at run time" if @positions != before }
    end

    # Whether +node+ ends its block: a return with nothing after it.
    private def ends?(node)
      node&.kind == :return
    end

    # true or false when the binding decides +text+, or nil when it is
    # tested at run time.
    private def condition(text)
      key = text.gsub(/\s+/, "")
      return @assume.fetch(key) if @assume.key?(key)
      return false if key[/\A!(.+?)&&/, 1].then { |test| @assume[test] }
      return key[/\A\d+/].to_i < 0 if key.match?(/\A\d+<0\z/)

      match = key.match(/\A(?<not>!?)lua_isnone(?:ornil)?\(L,(?<index>\d+)\)\z/) or return nil
      return nil if match[:index].to_i <= @arity

      match[:not].empty?
    end

    # --- Parameters.

    private def collect
      @reads = []
      @optional = []
      @aliases = {}
      @renames = {}
      walk_texts(@body) do |text, node|
        @optional.concat(text.scan(/lua_isnone(?:ornil)?\s*\(\s*L\s*,\s*(\d+)\s*\)/).flatten.map(&:to_i))
        @optional.concat(text.scan(COUNT_TEST).map { |operator, count| counted(operator, count) })
        Calls.in(text).each { |call| record_read(call, text, node) if read?(call) }
      end
      @parameters = trailing_optional(
        @reads.group_by { |read| read[:index] }.sort.filter_map { |index, reads| parameter(index, reads) }
      )
      @parameters << list_parameter if @table
      @hoisted = {}
      @reads.select { |read| read[:variable] }.each do |read|
        value = read_value(read[:call], read[:cast] || cast_of(read[:declared], read[:call]))
        value = "(#{value} #{read[:rest]})" unless read[:rest].empty?
        changed = reassigned?(read)
        next @aliases[read[:variable]] = value unless changed || value.match?(RAISING_READ)

        local = "#{Rules.snake_case(read[:variable])}_value"
        @hoisted[read[:text]] = hoisted(read, local, value, changed:)
        @aliases[read[:variable]] = local
      end
    end

    # The declaration that reads a variable LÖVE reads with a check into
    # a local of its own, where LÖVE reads it. Every other read is used
    # where LÖVE uses its variable, but a missing argument or a boolean
    # that is not one raises from this one, and C++ leaves the order of a
    # call's arguments unspecified (GCC evaluates them right to left on
    # x86_64), so inlining it would raise for another argument than LÖVE's
    # first. A variable LÖVE changes afterward is a local too, which it can
    # change, since no expression can stand for it.
    private def hoisted(read, local, value, changed:)
      declared = read[:declared].gsub(/\blua_Number\b/, "double")
      type = if changed then declared
      elsif declared == "auto" && object?(read) then "auto *const"
      elsif declared.end_with?("*") then "#{read[:constant] ? 'const ' : ''}#{declared}const"
      else "const #{declared}"
      end
      "#{type} #{local} = #{value.gsub(/\blua_Number\b/, 'double')}"
    end

    # Whether +read+ reads one of LÖVE's objects.
    private def object?(read)
      Analysis::READERS.fetch(read[:call].base_name, :object) == :object
    end

    # Whether a statement after +read+'s assigns or steps its variable, as
    # w_BezierCurve_insertControlPoint counts its index down
    # (wrap_BezierCurve.cpp:90-91).
    private def reassigned?(read)
      change = %r{(?<![\w.>])#{Regexp.escape(read[:variable])}\s*(?:[-+*/%|&^]?=(?!=)|\+\+|--)}
      walk_texts(@body) do |text, _node|
        return true if text != read[:text] && text.match?(change)
      end
      false
    end

    # +parameters+, each after an optional one made optional too: Ruby
    # cannot leave out a positional argument and pass a later one, and
    # LÖVE reads such an argument only in the form that reads the optional
    # one before it (w_Quad_setViewport reads its texture's height only
    # with a width), so the port requires it there (read_value).
    private def trailing_optional(parameters)
      seen = false
      parameters.map do |parameter|
        optional = parameter.optional || parameter.default
        next parameter.tap { seen ||= optional } if optional || !seen

        parameter.with(optional: true, checked: true)
      end
    end

    private def read?(call)
      call.lua? && (Analysis::READERS.key?(call.base_name) || @helpers.key?(call.base_name))
    end

    private def record_read(call, text, node)
      index = call.arguments[1].to_s
      raise Unsupported, "#{@function.love_name} reads argument #{index}, a position it computes" unless index.match?(/\A\d+\z/)

      index = index.to_i
      cast = text[/\(\s*([\w:]+)\s*\)\s*#{Regexp.escape(call.name)}\s*\(/, 1]
      declared = text.match(/\A(?<const>const\s+)?(?<type>[\w:]+(?:\s*[*&]+\s*|\s+))(?<name>\w+)\s*=\s*(?:\([\w:]+\)\s*)?#{Regexp.escape(call.name)}\s*\(/)
      field = text[/\A\w+\.(\w+)\s*=/, 1]
      # What a declaration adds to its read (int start = (int)
      # luaL_checkinteger(L, 2) - 1 subtracts 1), which the variable keeps.
      rest = declared ? text[(Statements.matching(text, text.index("(", call.offset)) + 1)..].strip : ""
      @reads << {
index:,
call:,
cast:,
variable: declared&.[](:name),
declared: declared&.[](:type)&.strip,
constant: !declared&.[](:const).nil?,
field:,
rest:,
text:,
line: node.line,
}
    end

    private def parameter(index, reads)
      read = reads.first
      call = read[:call]
      if index == 1 && @offset == 1
        type = (Analysis::READERS[call.base_name] == :object) ? call.template : helper_type(call)
        @self_parameter = { name: read[:variable] || "self", type: }
        return nil
      end
      return nil if index > @arity

      kind = reads.map { |r| Analysis::READERS[r[:call].base_name] || :object }.uniq
      raise Unsupported, "#{@function.love_name} reads argument #{index} as #{kind.join(' and ')}" if kind.size > 1

      kind = kind.first
      name = parameter_name(index, read)
      cpp = cpp_type(kind, read)
      optional = @optional.include?(index)
      # luax_optboolean's default is taken where LÖVE takes it
      # (boolean_value), so Rice passes a boolean left out as nil.
      nullable = @optional_helpers.key?(call.base_name)
      defaulted = !optional && !nullable && call.base_name.match?(/opt/)
      default = if !defaulted then nil
      elsif kind == :boolean then "BooleanArgument()"
      else literal_default(call.arguments.last, cpp)
      end
      optional ||= defaulted && kind != :boolean
      Parameter.new(index:, name:, kind:, cpp:, object: (kind == :object) ? helper_type(call) : nil, optional:, default:,
        checked: false, nullable:)
    end

    # The Array Ruby passes for the table.
    private def list_parameter
      Parameter.new(index: @table_index, name: TableArgument::NAME, kind: :list, cpp: "Rice::Array", object: @table.rbs,
        optional: false, default: nil, checked: false)
    end

    private def helper_type(call)
      call.template || @helpers.fetch(call.base_name)
    end

    private def cpp_type(kind, read)
      case kind
      when :number then "double"
      when :integer then integral(read[:cast]) || integral(read[:declared]) || "long long"
      when :string then "const std::string &"
      when :boolean then "BooleanArgument"
      when :truthy then "bool"
      # A touch's id, which LÖVE reads from a light userdata and Lota's
      # event module gives Ruby as the Integer its pointer holds.
      when :touch_id then "std::uintptr_t"
      when :placement then "Rice::Object"
      when :object
        type = helper_type(read[:call])
        spelled = read[:call].qualified_template || type
        "#{'const ' if read[:constant] || const_only?(read[:variable], type)}#{spelled} *"
      else raise Unsupported, "#{@function.love_name} reads a #{kind} argument"
      end
    end

    # Whether the body uses the object it reads into +name+ only to call
    # const methods on it, by LÖVE's headers, as w_Transform_inverseOf
    # calls its source's getMatrix, so clang-tidy's misc-const-correctness
    # asks that it be const. Reading a field counts as a const use, as
    # w_computeLinearStiffness reads its Body's body (wrap_Physics.cpp:
    # 812); assigning one does not.
    private def const_only?(name, type)
      return false unless name

      uses = 0
      calls = []
      reads = 0
      word = /(?<![\w.>])#{Regexp.escape(name)}\b/
      walk_texts(@body) do |text, _node|
        next if parameter_declaration?(text) || @reads.any? { |read| read[:text] == text }

        uses += text.scan(word).size
        calls.concat(text.scan(/#{word}\s*(?:->|\.)\s*(\w+)\s*\(([^()]*)\)/))
        reads += text.scan(%r{#{word}\s*(?:->|\.)\s*\w+\b(?!\s*\()(?!\s*(?:[-+*/%|&^]?=(?!=)|\+\+|--|\[))}).size
      end
      return false if uses.zero? || uses != calls.size + reads

      calls.all? do |method_name, arguments|
        count = arguments.strip.empty? ? 0 : Calls.split(arguments).size
        @types.methods(type, method_name, module_dir: @module_dir)
          .find { |method| method.parameters.size == count }&.const
      end
    end

    # The C++ integer +type+ names, or nil. Lua's lua_Integer is not a type
    # Lota's extension knows; it is the 64-bit integer Lua holds, long long.
    private def integral(type)
      type&.strip&.then do |name|
        name.match?(INTEGRAL) ? name.sub(/\Aconst\s+/, "").sub(/\Alua_Integer\z/, LUA_INTEGER) : nil
      end
    end

    # The name LÖVE gives the value: the variable it reads it into, the
    # field it assigns, the enum it checks it as, or the engine
    # parameter it passes it to.
    private def parameter_name(index, read)
      return "placement" if read[:call].base_name == "luax_checkstandardtransform"

      if read[:variable] && (enum = enum_variable(read[:variable]))
        @renames[enum] = "#{Rules.snake_case(enum)}_value"
        return Rules.snake_case(enum)
      end
      return Rules.snake_case(read[:variable]) if read[:variable]
      return Rules.snake_case(read[:field]) if read[:field]

      engine_parameter(read) || "argument#{index - @offset}"
    end

    # The enum variable +variable+'s string is checked into, by
    # getConstant(variable, enum).
    private def enum_variable(variable)
      walk_texts(@body) do |text, _node|
        found = text[/\bgetConstant\s*\(\s*#{Regexp.escape(variable)}\s*,\s*(\w+)\s*\)/, 1]
        return found if found
      end
      nil
    end

    # The argument that is this read's own call, with its own arguments, so
    # that two reads with one reader in one engine call
    # (c->setPoint(luaL_checknumber(L, 2), luaL_checknumber(L, 3)),
    # wrap_CircleShape.cpp:65) each find their own position.
    private def engine_parameter(read)
      own = read[:call]
      pattern = /#{Regexp.escape(own.name)}\s*\(\s*#{own.arguments.map { |argument| Regexp.escape(argument) }.join('\s*,\s*')}\s*\)/
      Calls.in(read[:text]).each do |call|
        next unless call.member

        position = call.arguments.index { |argument| argument.match?(pattern) } or next
        owner = (call.receiver == "instance()") ? @module_class : self_type
        method = @types.methods(owner, call.base_name, module_dir: @module_dir)
          .find { |candidate| candidate.parameters.size == call.arguments.size }
        return Rules.snake_case(method.parameters[position].name) if method
      end
      nil
    end

    private def literal_default(text, cpp)
      value = text.strip.sub(/(?<=\d)[fF]\z/, "")
      return nil unless value.match?(/\A-?\d+(?:\.\d+)?\z/) || %w[true false].include?(value)
      return value.include?(".") ? value : "#{value}.0" if cpp == "double"

      value
    end

    # The name of the constant that holds +parameter+'s default, or nil
    # when the default is no magic number.
    private def default_constant(parameter)
      "#{cpp_name}_#{parameter.name}".upcase if parameter.magic_default?
    end

    # --- Emission.

    # +nodes+, with each value that LÖVE declares and then sets field by field,
    # as w_setColor does its Colorf (wrap_Graphics.cpp:2512-2536), made by the
    # constructor that takes them all. clang-tidy's
    # bugprone-easily-swappable-parameters refuses parameters of one type that
    # a function uses each in a statement of its own.
    private def constructed(nodes)
      nodes.each_with_index do |node, position|
        type, name = node.text.match(/\A([\w:]+)\s+(\w+)\z/)&.captures
        fields = type ? @types.constructed_fields(type) : []
        set = nodes[(position + 1)..].take_while { |later| later.text.match?(/\A#{name}\.\w+\s*=(?!=)/) }
          .map { |later| later.text.split(/\s*=\s*/, 2) }
        next if fields.empty? || set.map(&:first) != fields.map { |field| "#{name}.#{field}" }

        rest = nodes[(position + 1 + set.size)..]
        changed = false
        walk_texts(rest) { |text, _node| changed ||= text.match?(/(?<![\w.>])#{name}\s*=(?!=)/) }
        made = node.with(text: "#{'const ' unless changed}#{type} #{name}(#{set.map(&:last).join(', ')})")
        return [*nodes[0...position], made, *constructed(rest)]
      end
    end

    private def emit(nodes, top: false)
      lines = []
      nodes.each_with_index do |node, position|
        last = top && position == nodes.size - 1
        lines.concat(emit_node(node, last:))
      end
      lines
    end

    private def emit_node(node, last:)
      case node.kind
      when :expression then emit_expression(node.text)
      when :return then emit_return(node.text, last:)
      when :if then emit_if(node)
      # Room for every value, so Ruby keeps them in the Array's own slot
      # (native/ruby.hpp).
      when :list then ["Rice::Array results = ruby::array_with_room(#{rewrite(node.text)});"]
      when :record then emit_record
      when :stored then ["results.push(fields, false);"]
      when :each then ["for (#{rewrite(node.text)}) {", *emit(node.body), "}"]
      when :try then ["try {", *emit(node.body), "}", "catch (#{node.text}) {", *emit(node.alternative), "}"]
      else raise Unsupported, "#{@function.love_name} has a #{node.kind} in its bound form (line #{node.line})"
      end
    end

    # What holds a table's fields. An Array has room for them all, so Ruby keeps
    # them in its own slot (native/ruby.hpp), and their count is a named
    # constant, as clang-tidy asks of every number above four.
    private def emit_record
      return ["Rice::Hash fields;"] unless @list

      ["constexpr std::size_t field_count = #{results.size};", "Rice::Array fields = ruby::array_with_room(field_count);"]
    end

    private def emit_expression(text)
      return @hoisted.key?(text) ? ["#{@hoisted.fetch(text)};"] : [] if parameter_declaration?(text)
      return ["std::array<#{Regexp.last_match(1)}, #{Regexp.last_match(3)}> #{Regexp.last_match(2)}{};"] if text =~ C_ARRAY
      return [] if text.match?(RELEASE) && owned?
      return emit_guard(@guards.fetch(Regexp.last_match(1))) if text =~ /\A(\w+)\s*\(\s*L\s*\)\z/ && @guards.key?(Regexp.last_match(1))
      return emit_push(text) if push?(text)
      # A deprecation notice names the game's line that called the function,
      # which only Ruby knows, and the function by its Ruby name, so the
      # Ruby that calls the binding marks it with Lota::Deprecation.mark
      # (test/tasks/bindings/generator_test.rb checks that it does).
      return [] if Calls.in(text).first&.base_name == "luax_markdeprecated" && text.start_with?("luax_markdeprecated")
      # luax_enumerror and luaL_error raise whether or not their caller
      # returns what they return, as Joystick:hasSensor calls the one
      # (wrap_Joystick.cpp:390-391) and w_getFullscreen the other
      # (wrap_Window.cpp:340).
      return emit_return(text, last: false) if text.match?(RAISES)

      ["#{declaration(rewrite(text))};"]
    end

    # +lines+, with each number clang-tidy's readability-magic-numbers refuses
    # in a comparison or a division named for what it limits or divides, and
    # the constants that name them first.
    private def named_numbers(lines)
      constants = {}
      lines = lines.map do |line|
        line.gsub(UNNAMED) do |text|
          match = Regexp.last_match
          next text if match[:number].nil? || Parameter::PLAIN_DEFAULTS.include?(match[:number])

          name = "#{Rules.snake_case(match[:subject]).delete_prefix('get_')}_#{(match[:operator] == '/') ? 'divisor' : 'limit'}"
          constants[name] = "#{match[:number]}#{match[:suffix]}"
          "#{match[:subject]}#{match[:read]}#{match[:between]}#{name}"
        end
      end
      constants.map { |name, number| "constexpr auto #{name} = #{number};" } + lines
    end

    # A guard helper's check, made where the wrap function calls it.
    private def emit_guard(guard)
      ["if (#{rewrite(guard.condition)}) {", "throw love::Exception(#{guard.message});", "}"]
    end

    # An if, and its else unless its body ends by returning or throwing,
    # when what the else holds follows the if instead, as clang-tidy's
    # readability-else-after-return asks.
    private def emit_if(node)
      body = emit(node.body)
      condition = pointer_tests(rewrite(node.text))
      lines = ["if (#{condition}) {", *body, "}"]
      return lines if node.alternative.empty?

      alternative = emit(node.alternative)
      body.last.to_s.match?(/\A(?:return|throw)\b|\Araise_(?:enum|argument)_error\(/) ? lines.concat(alternative) : lines.push("else {", *alternative, "}")
    end

    private def emit_return(text, last:)
      return ["return results;"] if @list && text == "results"
      return ["return fields;"] if @result_mode == :record && text == "1"

      if text.match?(/\A\d+\z/)
        return ["return results;"] if @result_mode == :many
        return ["return nullptr;"] if @result_mode == :one && text == "0"
        return [] if @result_mode == :one || last

        return ["return;"]
      end
      call = Calls.in(text).first
      case call&.base_name
      when "luaL_error" then ["throw love::Exception(#{rewrite(call.arguments[1..].join(', '))});"]
      when "luax_ioError" then ["return io_error(#{rewrite(call.arguments[1..].join(', '))});"]
      when "luax_enumerror" then ["raise_enum_error(#{enum_error_arguments(call)});"]
      # Its message alone, as an ArgumentError says which argument by its
      # backtrace (native/errors.hpp).
      when "luaL_argerror" then ["raise_argument_error(#{rewrite(call.arguments.last)});"]
      else raise Unsupported, "#{@function.love_name} returns #{text}"
      end
    end

    # luax_enumerror's arguments, for raise_enum_error, which takes the
    # bad name as the std::string the parameter already is.
    private def enum_error_arguments(call)
      arguments = call.arguments[1..].map { |argument| rewrite(argument) }
      arguments[-1] = arguments[-1].delete_suffix(".c_str()")
      arguments.join(", ")
    end

    private def emit_push(text)
      call = Calls.in(text).first
      return [] if own_object?(call)

      type, = result_type(call)
      value = type ? convert(rewrite(whole_result(call.arguments[1], type)), call, type) : nil_value
      value = "#{value}.get()" if referenced(call.arguments[1])
      return emit_field(call.arguments[2], many_value(value, call, type)) if call.arguments[2]

      case @result_mode
      when :one then ["return #{value};"]
      when :many, :list then ["results.push(#{many_value(value, call, type)}, false);"]
      else raise Unsupported, "#{@function.love_name} pushes a result it does not return"
      end
    end

    # +value+ put in the table's field +name+.
    private def emit_field(name, value)
      [@list ? "fields.push(#{value}, false);" : "ruby::set_field(fields, #{name}, #{value});"]
    end

    # What a form returns where LÖVE pushes nil: an empty std::optional
    # for a value, and a null pointer for an object.
    private def nil_value
      (@result_mode == :one && optional_result?) ? "std::nullopt" : "nullptr"
    end

    # +text+ without a C-style cast of a parameter to the pointer type it
    # already has, as w_ImageData_paste's (love::image::ImageData *)src,
    # which clang-tidy's modernize-avoid-c-style-cast refuses as redundant.
    private def uncast(text)
      text.gsub(/\(\s*(?<type>[\w:]+)\s*\*\s*\)\s*(?<name>\w+)\b(?!\s*[(\[.]|\s*->)/) do
        match = Regexp.last_match
        same = parameters.compact.any? do |parameter|
          parameter.name == match[:name] && parameter.cpp.delete(" ").sub(/\A(?:\w+::)+/, "") == "#{match[:type].split('::').last}*"
        end
        same ? match[:name] : match[0]
      end
    end

    # The pushed +argument+ without its c_str() where it is a std::string
    # already and the result is one, as FileData::getFilename's is: the
    # copy through a const char * is what clang-tidy's
    # readability-redundant-string-cstr refuses.
    private def whole_result(argument, type)
      match = argument.strip.match(/\A(?<string>.+)\.c_str\(\)\z/m)
      return argument unless type == "std::string" && match && expression_type(match[:string]).to_s.include?("std::string")

      match[:string]
    end

    # +condition+ with each pointer it tests for truth compared with
    # nullptr, as clang-tidy's readability-implicit-bool-conversion asks:
    # "typestr && ..." becomes "typestr != nullptr && ...", and "!typestr"
    # becomes "typestr == nullptr".
    private def pointer_tests(condition)
      condition.gsub(/(?<before>\A|[(]|&&|\|\|)(?<space>\s*)(?<not>!?)\s*(?<name>[A-Za-z_]\w*)(?<after>\s*)(?=\z|\)|&&|\|\|)/) do
        match = Regexp.last_match
        next match[0] unless @analysis.declared_type(match[:name]).to_s.include?("*") || auto_pointer?(match[:name])

        "#{match[:before]}#{match[:space]}#{match[:name]} #{match[:not].empty? ? '!=' : '=='} nullptr#{match[:after]}"
      end
    end

    # Whether LÖVE declares +name+ auto, from a call that returns a
    # pointer, as w_Video_getSource's source is video->getSource()
    # (graphics/wrap_Video.cpp:48).
    private def auto_pointer?(name)
      return false unless @analysis.declared_type(name).to_s.strip == "auto"

      found = false
      walk_texts(@body) do |text, _node|
        initializer = text[/\A\s*(?:const\s+)?auto\s+#{Regexp.escape(name)}\s*=\s*(.+)\z/m, 1] or next
        found ||= expression_type(initializer).to_s.include?("*")
      end
      found
    end

    # Whether the wrap function uses the local +name+ only in conditions
    # once it declares it, as w_Video_getSource tests its source and then
    # pushes video->getSource() again (graphics/wrap_Video.cpp:48-53).
    private def only_tested?(name)
      used = false
      walk_texts(@body) do |text, node|
        next if node.kind == :if || text.match?(/\A\s*(?:const\s+)?auto\s+#{Regexp.escape(name)}\s*=/)

        used ||= text.match?(/\b#{Regexp.escape(name)}\b/)
      end
      !used
    end

    # A value pushed into the results Array: a string LÖVE holds as a
    # const char * goes in as the std::string a single result returns as,
    # so Rice gives Ruby a String in the same encoding either way.
    private def many_value(value, call, type)
      # An object the wrap function releases once it has pushed it goes to
      # its wrapper with the reference it was made with, as
      # Return().takeOwnership() gives a returned one; Rice::Array#push
      # would retain it, and the reference would never go.
      return "Rice::Object(Rice::detail::wrap_engine_object(#{value}, true))" if owned? && type.to_s.end_with?("*")
      return value unless type == "std::string" && expression_type(call.arguments[1]).to_s.include?("char")

      "std::string(#{value})"
    end

    # A declaration with no initializer gets one, one never changed
    # afterward becomes const, and a pointer to what new makes is auto, as
    # the type is already named once (clang-tidy's modernize-use-auto).
    # LÖVE's integer types are named in full, as cast_to names them, since
    # Box2D's global uint32 (b2_types.h), which binding.hpp brings in, is
    # the one misc-include-cleaner otherwise finds for w_GlyphData_getGlyph's.
    private def declaration(written)
      return written if written.match?(VECTOR)

      text = written.sub(/\A(const\s+)?(u?int(?:8|16|32|64))(?=\s)/, '\1love::\2')
      match = text.match(/\A(?<type>(?:const\s+)?[\w:]+(?:\s*<[^;=]*?>)?)(?<pointer>\s*\*\s*|\s+)(?<name>\w+)(?<rest>\s*=.*)?\z/m)
      return text unless match && !text.match?(/\A(?:return|throw|delete)\b/)

      name = match[:name]
      pointer = match[:pointer].include?("*")
      type = "#{match[:type]}#{pointer ? ' *' : ' '}"
      return "#{type}#{name}#{pointer ? ' = nullptr' : '{}'}" unless match[:rest]
      return "auto *#{name}#{match[:rest]}" if pointer && match[:rest].match?(/\A\s*=\s*new\s+#{Regexp.escape(match[:type])}\b/)
      return text.sub(/\?\s*0\s*:/, "? nullptr :").sub(/=\s*0\z/, "= nullptr") if pointer
      # An auto that holds a pointer says so, as clang-tidy's
      # readability-qualified-auto asks, and misc-const-correctness has it
      # const when nothing changes it, and point to const when it is only
      # tested.
      local = @renames.key(name) || name
      if match[:type] == "auto" && auto_pointer?(local)
        return "auto *#{name}#{match[:rest]}" if modified?(local, written)

        return "#{only_tested?(local) ? 'const ' : ''}auto *const #{name}#{match[:rest]}"
      end
      return text if modified?(@renames.key(name) || name, written) || match[:type].start_with?("const ")
      return text if match[:type].include?("std::") && returned?(@renames.key(name) || name)

      return "const #{match[:type]} &#{name}#{match[:rest]}" if returned_by_reference?(match[:rest])

      "const #{text}"
    end

    # Whether +initializer+ calls a method of LÖVE's that returns a reference
    # to a const object, which a local that never changes can refer to, as
    # clang-tidy's performance-unnecessary-copy-initialization asks of
    # w_ParticleSystem_getPosition's pos (wrap_ParticleSystem.cpp:174).
    private def returned_by_reference?(initializer)
      expression_type(initializer.sub(/\A\s*=\s*/, "")).to_s.match?(/\Aconst\b.*&\s*\z/m)
    end

    # Whether the form returns the local +name+ itself, as
    # w_getGamepadMappingString pushes its std::string mapping
    # (wrap_JoystickModule.cpp:175-184): a const local cannot move into
    # what the form returns, which clang-tidy's
    # performance-no-automatic-move refuses.
    private def returned?(name)
      pushes(@body).any? { |call| call.arguments[1].to_s.strip == name }
    end

    # Whether a statement other than +declaration+ changes +name+.
    private def modified?(name, declaration)
      walk_texts(@body) do |text, _node|
        next if rewrite(text) == declaration

        return true if text.match?(%r{(?<![\w.>])#{Regexp.escape(name)}(?:\.\w+)*\s*(?:[-+*/]?=(?!=)|\+\+|--)})
        return true if text.match?(/getConstant\s*\([^,]+,\s*#{Regexp.escape(name)}(?:\.\w+)*\s*\)/)
        return true if Calls.in(text).any? { |call| fills?(call, name) }
      end
      false
    end

    # Whether +call+, a method call, passes +name+ where the method takes a
    # reference it may write through, by LÖVE's headers, as
    # SpriteBatch::getDrawRange fills its start and count.
    private def fills?(call, name)
      return false unless call.member

      position = call.arguments.index { |argument| argument.strip == name } or return false
      owner = (call.receiver == "instance()") ? @module_class : variable_type(call.receiver.to_s)
      method = @types.methods(owner, call.base_name, module_dir: @module_dir)
        .find { |candidate| candidate.parameters.size == call.arguments.size }
      type = method&.parameters&.[](position)&.type.to_s
      type.end_with?("&") && !type.start_with?("const ")
    end

    private def parameter_declaration?(text)
      @reads.any? { |read| read[:variable] && read[:text] == text }
    end

    private def push?(text)
      Calls.in(text).first&.then { |call| call.lua? && call.base_name.match?(Analysis::PUSHERS) && text.start_with?(call.name) }
    end

    # +text+ with each Lua read replaced by its parameter, each renamed
    # variable renamed, and the method's object reached with a dot.
    # Lua's number, lua_Number, is a double in the LuaJIT LÖVE builds
    # with (luaconf.h, LUA_NUMBER), so a wrap function's limits on it, as
    # Source:setPitch's std::numeric_limits<lua_Number>, are a double's. A
    # float literal's suffix, as in .0f, is written F, as clang-tidy's
    # readability-uppercase-literal-suffix asks.
    private def rewrite(text)
      text = replace_reads(text)
      text = Statements.rename(text, @renames.merge(@aliases))
      text = text.gsub(/\blua_Number\b/, "double")
      text = text.gsub(/(?<![\w.])(\d+\.\d*|\.\d+)f\b/, '\1F')
      text = self_reference(text) if @self_parameter
      text = keep_strings(text)
      text = static_calls(text)
      text = whole_strings(text)
      text = uncast(text)
      text = array_arguments(text)
      text = named_casts(text)
      text = text.gsub(COUNT_TEST) do
        index = counted(Regexp.last_match(1), Regexp.last_match(2))
        parameter = parameters.find { |candidate| candidate.index == index }
        raise Unsupported, "#{@function.love_name} counts its arguments past one it does not bind" unless parameter

        "#{Regexp.last_match(1).start_with?('<') ? '!' : ''}#{parameter.name}.has_value()"
      end
      text.gsub(/(!?)\s*lua_isnone(?:ornil)?\s*\(\s*L\s*,\s*(\d+)\s*\)/) do
        parameter = parameters.find { |candidate| candidate.index == Regexp.last_match(2).to_i }
        raise Unsupported, "#{@function.love_name} tests argument #{Regexp.last_match(2)}, which it does not bind" unless parameter

        "#{Regexp.last_match(1).empty? ? '!' : ''}#{parameter.name}.has_value()"
      end
    end

    # +text+ with each of LÖVE's casts to a number written as a
    # static_cast, as clang-tidy's modernize-avoid-c-style-cast asks, or
    # left out where what it casts has that type already, as
    # readability-redundant-casting asks: w_RecordingDevice_start casts its
    # channels to int twice (wrap_RecordingDevice.cpp:45).
    private def named_casts(text)
      start = 0
      while (match = CAST.match(text, start))
        finish = operand_end(text, match.end(0))
        operand = named_casts(text[(match.end(0))...finish])
        operand = operand[1...-1] if operand.start_with?("(") && Statements.matching(operand, 0) == operand.length - 1
        cast = (number_type_of(operand) == match[:type]) ? operand : cast_to(operand, match[:type])
        text = "#{match.pre_match}#{cast}#{text[finish..]}"
        start = match.begin(0) + cast.length
      end
      text
    end

    # The offset in +text+ after the operand that starts at +index+.
    private def operand_end(text, index)
      loop do
        if "([".include?(text[index].to_s) && !text[index].nil?
          index = Statements.matching(text, index) + 1
        elsif (match = OPERAND.match(text, index))
          index = match.end(0)
        else
          return index
        end
      end
    end

    # The C++ type of the number a read became, or that a cast makes, or nil
    # for any other expression.
    private def number_type_of(expression)
      name = expression[/\Avalue_or\((\w+),.*\)\z/m, 1] || expression[/\A(\w+)\.value\z/, 1] ||
        expression[/\Arequired\((\w+), "\w+"\)\.value\z/, 1]
      return parameters.find { |parameter| parameter.name == name }&.cpp if name

      expression[/\Astatic_cast<([\w:]+)>\(.*\)\z/m, 1]
    end

    # +text+ with each C array LÖVE passes whole to a call, which it
    # passes as a pointer to its first element, passed as the std::array's
    # data(), and each element it reads read with at(), as clang-tidy's
    # cppcoreguidelines-pro-bounds-avoid-unchecked-container-access asks.
    private def array_arguments(text)
      arrays = []
      walk_texts(@body) { |statement, _node| arrays << Regexp.last_match(2) if statement =~ C_ARRAY }
      return text if arrays.empty?

      names = arrays.map { |name| Regexp.escape(name) }.join("|")
      text = text.gsub(/(?<=[(,])\s*(#{names})\s*(?=[,)])/) { "#{Regexp.last_match(1)}.data()" }
      text.gsub(/\b(#{names})\s*\[\s*(\d+)\s*\]/) { "#{Regexp.last_match(1)}.at(#{Regexp.last_match(2)})" }
    end

    # A string LÖVE reads as a const char * becomes a std::string
    # parameter, which a read passes on with c_str(); where the engine
    # method takes a std::string, as System::setClipboardText does, the
    # parameter passes as it is, rather than as a new copy of its bytes.
    private def keep_strings(text)
      Calls.in(text).select(&:member).reverse_each do |call|
        owner = (call.receiver == "instance()") ? @module_class : (@self_parameter && self_type)
        method = owner && @types.methods(owner, call.base_name, module_dir: @module_dir)
          .find { |candidate| candidate.parameters.size == call.arguments.size }
        next unless method

        start = text.index("(", call.offset)
        finish = Statements.matching(text, start)
        arguments = call.arguments.each_with_index.map do |argument, position|
          argument_as(method.parameters[position].type, argument.strip)
        end
        text = "#{text[0..start]}#{arguments.join(', ')}#{text[finish..]}"
      end
      text
    end

    # +argument+ as an engine method's parameter of +type+ takes it. A count
    # LÖVE passes for an int is cast to one, as w_newChainShape's
    # coords.size() is (wrap_Physics.cpp:488), since clang-tidy's
    # bugprone-narrowing-conversions refuses the conversion.
    private def argument_as(type, argument)
      return argument.delete_suffix(".c_str()") if type.include?("std::string")

      (type == "int" && argument.match?(/\A\w+\.size\(\)\z/)) ? cast_to(argument, type) : argument
    end

    # A std::string a read made of a const char * that LÖVE copies into a
    # std::string again, as w_ImageData_encode's std::string(fmt), is
    # the parameter itself, which clang-tidy's
    # readability-redundant-string-cstr asks for.
    private def whole_strings(text)
      text.gsub(/std::string\(\s*(\w+)\.c_str\(\)\s*\)/) do
        name = Regexp.last_match(1)
        (parameters.compact.any? { |parameter| parameter.name == name && !parameter.optional && parameter.cpp.include?("std::string") }) ? name : Regexp.last_match(0)
      end
    end

    private def replace_reads(text)
      Calls.in(text).select { |call| read?(call) }.reverse_each do |call|
        start = call.offset
        finish = Statements.matching(text, text.index("(", start)) + 1
        cast = text[0...start][/\(\s*([\w:]+)\s*\)\s*\z/]
        start -= cast.length if cast
        text = text[0...start] + read_value(call, cast && cast[/[\w:]+/]) + text[finish..]
      end
      text
    end

    # +text+ with the object a method is called on, which LÖVE holds as a
    # pointer and the port takes by reference, reached with a dot where
    # LÖVE writes ->, and its address passed where LÖVE passes the pointer
    # itself to a call, as w_getIndex passes its Joystick to
    # JoystickModule::getIndex (wrap_JoystickModule.cpp:51-60).
    private def self_reference(text)
      name = Regexp.escape(@self_parameter[:name])
      text = text.gsub(/\b#{name}\s*->/, "#{@self_parameter[:name]}.")
      text.gsub(/([(,]\s*)#{name}(?=\s*[,)])/) { "#{Regexp.last_match(1)}&#{@self_parameter[:name]}" }
    end

    # The C++ expression a read becomes.
    private def read_value(call, cast)
      # luaL_checklstring(L, 2, &size) also stores the string's length in
      # size, which a parameter made of the string would leave unwritten.
      if call.base_name == "luaL_checklstring" && call.arguments.size > 2
        length = call.arguments[2].strip.delete_prefix("&").strip
        raise Unsupported, "#{function.love_name} reads a string's length into #{length}, which the port does not write"
      end
      index = call.arguments[1].to_i
      return @self_parameter[:name] if index == 1 && @offset == 1
      return default_beyond_arity(call, cast) if index > @arity

      parameter = parameters.find { |candidate| candidate.index == index }
      return boolean_value(call, parameter) if Analysis::READERS[call.base_name] == :boolean
      return "graphics_module::standard_transform(#{parameter.name})" if parameter.kind == :placement

      value = if parameter.checked || (parameter.optional && call.base_name.match?(/check/))
        %(required(#{parameter.name}, "#{parameter.name}"))
      elsif parameter.optional && STRING_READERS[call.base_name] == :c_str && NULL_POINTER.match?(call.arguments.last.strip)
        # luaL_optstring(L, 1, nullptr) leaves a string not given a null
        # pointer, as w_setPlaybackDevice reads its device, which no
        # std::string can hold.
        return "#{parameter.name}.has_value() ? #{parameter.name}->c_str() : nullptr"
      elsif parameter.optional && call.base_name.match?(/opt/)
        fallback = default_constant(parameter) || rewrite(call.arguments.last)
        parameter.number? ? "value_or(#{parameter.name}, #{fallback})" : "#{parameter.name}.value_or(#{fallback})"
      elsif parameter.optional
        "#{parameter.name}.value()"
      else
        parameter.name
      end
      value = "#{value}.value" if parameter.number? && !value.start_with?("value_or(")
      value = "#{value}.c_str()" if STRING_READERS[call.base_name] == :c_str
      # luax_checktouchid turns the light userdata back into LÖVE's int64
      # through intptr_t (wrap_Touch.cpp:36-42), which the port does to the
      # Integer the pointer holds.
      value = "static_cast<std::intptr_t>(#{value})" if Analysis::READERS[call.base_name] == :touch_id
      # luax_checkfloat and luax_tofloat return the number as a float
      # (common/runtime.h), which the port casts to as they do.
      cast = "double" if cast == "lua_Number"
      cast ||= "float" if FLOAT_READERS.include?(call.base_name) && parameter.cpp == "double"
      cast = LUA_INTEGER if cast == "lua_Integer"
      cast_to(value, (cast == parameter.cpp) ? nil : cast)
    end

    # The C++ expression a read past the binding's last argument becomes:
    # the default LÖVE takes for an argument left out. A read with none
    # raises for one, so a binding with so few arguments can't reach it,
    # and the list has the count wrong.
    private def default_beyond_arity(call, cast)
      if call.base_name.match?(/opt/) && call.arguments.size > 2
        return cast_to(rewrite(call.arguments.last), cast)
      end

      raise Unsupported, "#{function.love_name} reads argument #{call.arguments[1]}, which its binding leaves out, " \
        "with no default"
    end

    # The C++ expression a read with luax_checkboolean or luax_optboolean
    # becomes. They take only true and false as booleans
    # (src/common/runtime.cpp:259-275): the check raises for anything
    # else, nil included, and the optional read takes its default. Rice
    # would fill a bool by Ruby's truth, which is lua_toboolean's, so the
    # parameter is the BooleanArgument Ruby passed, read here as LÖVE reads
    # it (native/binding.hpp).
    private def boolean_value(call, parameter)
      if call.base_name == "luax_checkboolean"
        given = parameter.optional ? %(required(#{parameter.name}, "#{parameter.name}")) : parameter.name
        return "check_boolean(#{given})"
      end
      raise Unsupported, "#{function.love_name} tests whether its boolean #{parameter.name} is given" if parameter.optional

      "opt_boolean(#{parameter.name}, #{rewrite(call.arguments.last)})"
    end

    # The position of the argument whose presence a count of the
    # arguments tests: lua_gettop(L) > 2 asks for a third, and
    # lua_gettop(L) >= 6 for a sixth, and lua_gettop(L) <= 1 whether a
    # second is left out, as lua_gettop(L) < 2 does. Ruby passes a
    # method's positional arguments in order, so the count is at least
    # that position exactly when that argument is given.
    private def counted(operator, count)
      count.to_i + ([">", "<="].include?(operator) ? 1 : 0)
    end

    # +value+ cast to +cast+. LÖVE's integer types (common/int.h's uint32)
    # are named in full, love::uint32, as clang-tidy's misc-include-cleaner
    # finds their header only so.
    private def cast_to(value, cast)
      return value unless cast

      cast = LUA_INTEGER if cast == "lua_Integer"
      "static_cast<#{cast.match?(/\Au?int(?:8|16|32|64)\z/) ? "love::#{cast}" : cast}>(#{value})"
    end

    # +text+ with each call of a static method, which LÖVE's wrap function
    # makes through instance() (Timer::getTime) or through the method's
    # object (Source::getConstant, wrap_Source.cpp:127), made on the class,
    # as clang-tidy's readability-static-accessed-through-instance asks.
    private def static_calls(text)
      receivers = { "instance()" => @module_class }
      receivers[@self_parameter[:name]] = self_type if @self_parameter
      text.gsub(/(?<![\w.>])(?<receiver>#{Regexp.union(receivers.keys)})\s*(?:->|\.)\s*(?<name>\w+)\s*\(/) do
        match = Regexp.last_match
        owner = receivers.fetch(match[:receiver])
        methods = @types.methods(owner, match[:name], module_dir: @module_dir)
        (methods.any? && methods.all?(&:static)) ? "#{owner}::#{match[:name]}(" : match[0]
      end
    end

    # The type a declaration converts its read to, when it differs from
    # the parameter's (float width = luaL_checknumber(L, 1)).
    private def cast_of(declared, call)
      type = declared.strip
      return nil if type.include?("*") || type.include?("string") || type.include?("auto")
      return nil if type == "double" && Analysis::READERS[call.base_name] == :number

      parameter = parameters.find { |candidate| candidate.index == call.arguments[1].to_i }
      (parameter && parameter.cpp == type) ? nil : type
    end

    # --- Results.

    private def pushes(nodes)
      found = []
      walk_texts(nodes) do |text, _node|
        call = Calls.in(text).first
        found << call if call&.lua? && call.base_name.match?(Analysis::PUSHERS) && text.start_with?(call.name)
      end
      found
    end

    # The numbers of values the form's returns give: each return of a
    # count, and luax_ioError's two, nil and its message
    # (src/modules/filesystem/wrap_File.cpp:34-46).
    private def returns(nodes)
      counts = []
      walk_texts(nodes) do |text, node|
        next unless node.kind == :return

        counts << text.to_i if text.match?(/\A\d+\z/)
        counts << 2 if text.start_with?("luax_ioError")
      end
      counts.empty? ? [0] : counts.uniq
    end

    # The C++ return type and RBS type of a push.
    private def result_type(call)
      expression = call.arguments[1]
      case call.base_name
      when "luax_pushboolean", "lua_pushboolean" then %w[bool bool]
      when "lua_pushstring", "luax_pushstring" then ["std::string", "String"]
      when "lua_pushnumber", "lua_pushinteger" then number_type(call.base_name, expression)
      when *OBJECT_PUSHERS then object_type(expression)
      when "lua_pushnil" then [nil, "nil"]
      else raise Unsupported, "#{@function.love_name} pushes with #{call.base_name}"
      end
    end

    # An engine object LÖVE pushes (luax_pushtype): the pointer, which Rice
    # wraps in the class Lota::Native binds for it.
    private def object_type(expression)
      type = expression_type(expression).to_s.sub(/\Aconst\s+/, "").strip
      raise Unsupported, "#{@function.love_name} pushes #{expression}, whose class the headers do not give" unless type.end_with?("*")

      name = type.delete("*").strip
      ["#{name} *", name.split("::").last]
    end

    # Rule 14: an Integer where LÖVE's C++ holds the number as an integer,
    # a Float otherwise.
    private def number_type(pusher, expression)
      type = expression_type(expression)
      raise Unsupported, "#{@function.love_name} pushes #{expression}, whose C++ type the headers do not give" unless type

      type = type.sub(/\Aconst\s+/, "").delete("&").strip
      return ["int", "Integer"] if byte?(expression)
      return [type.sub(/\A(u?int(?:8|16|32|64))\z/, 'love::\1'), "Integer"] if type.match?(INTEGRAL)
      return ["double", "Float"] if type.match?(FLOATING) && pusher == "lua_pushnumber"
      return ["long long", "Integer"] if type.match?(FLOATING) && pusher == "lua_pushinteger"

      raise Unsupported, "#{@function.love_name} pushes #{expression} (#{type}) with #{pusher}"
    end

    # A float pushed as a lua_Number, a double, is widened to one; an
    # integer cast to a lua_Number keeps its own type (rule 14), so the
    # cast goes.
    private def convert(value, call, type)
      return "static_cast<long long>(#{value})" if call.base_name == "lua_pushinteger" && floating?(call.arguments[1])
      return "static_cast<int>(#{value})" if byte?(call.arguments[1])
      return value[/\Astatic_cast<double>\((.*)\)\z/m, 1] || value if type.delete_prefix("love::").match?(INTEGRAL)
      return value unless call.base_name == "lua_pushnumber" && type == "double"

      source = expression_type(call.arguments[1]).to_s.sub(/\Aconst\s+/, "").delete("&").strip
      (source == "double") ? value : "static_cast<double>(#{value})"
    end

    # Whether +expression+ holds a one-byte integer.
    private def byte?(expression)
      expression_type(expression).to_s.sub(/\Aconst\s+/, "").delete("&").strip.match?(BYTE)
    end

    # Whether +expression+ holds a floating-point number, which
    # lua_pushinteger truncates to an integer, as a C cast does.
    private def floating?(expression)
      expression_type(expression).to_s.sub(/\Aconst\s+/, "").delete("&").strip.match?(FLOATING)
    end

    # The C++ type of a pushed expression, from LÖVE's declarations.
    private def expression_type(expression)
      text = expression.strip
      if (match = text.match(/\A\(\s*(?<cast>[\w:]+)\s*\)\s*(?<rest>.+)\z/))
        return match[:cast] unless match[:cast].match?(/lua_Number|lua_Integer/)

        return expression_type(match[:rest])
      end
      return expression_type(Regexp.last_match(1)) if text =~ /\A[^"?]+\?\s*([^:]+?)\s*:/m
      return expression_type(Regexp.last_match(1)) if text =~ /\A-\s*(\w.*)\z/m
      return expression_type(Regexp.last_match(1)) if text =~ %r{\A(\w+)\s*(?:\+|-(?!>)|\*|/)\s*\S.*\z}
      return expression_type(Regexp.last_match(1)) if text =~ %r{\A(.+\))\s*(?:\+|-(?!>)|\*|/)\s*\d+\z}
      return method_type(Regexp.last_match(1), Regexp.last_match(2), Regexp.last_match(3)) if text =~ /\A(\w+)::(\w+)\s*\((.*)\)\z/m
      return method_type(@module_class, Regexp.last_match(1), Regexp.last_match(2)) if text =~ /\Ainstance\(\)\s*->\s*(\w+)\s*\((.*)\)\z/m
      return method_type(variable_type(Regexp.last_match(1)), Regexp.last_match(2), Regexp.last_match(3)) if text =~ /\A(\w+)\s*(?:->|\.)\s*(\w+)\s*\((.*)\)\z/m
      return "#{referenced(text)} *" if referenced(text)
      return @types.field(owner_type(Regexp.last_match(1)), Regexp.last_match(2), module_dir: @module_dir) if text =~ /\A(\w+(?:\.\w+)*)\.(\w+)\z/
      return array_element(Regexp.last_match(1)) if text =~ /\A(\w+)\s*\[\s*\d+\s*\]\z/

      (@elements[text] || @analysis.declared_type(text)) if text.match?(/\A\w+\z/)
    end

    # The class of the object a loop's variable +name+ holds in a StrongRef,
    # as each of w_newCubeFaces's faces is (wrap_Image.cpp:134-137), or nil.
    private def referenced(name)
      @elements[name].to_s[/\AStrongRef\s*<\s*(\w+)\s*>\z/, 1]
    end

    # The type of an element of the C array +name+ LÖVE declares.
    private def array_element(name)
      walk_texts(@body) do |text, _node|
        return Regexp.last_match(1) if text =~ C_ARRAY && Regexp.last_match(2) == name
      end
      nil
    end

    # The type of +owner+, a variable or a field of one, as member.decl is.
    private def owner_type(owner)
      owner.include?(".") ? expression_type(owner) : variable_type(owner)
    end

    private def variable_type(variable)
      return self_type if @self_parameter && variable == @self_parameter[:name]

      @elements[variable] || @analysis.type_of(variable)
    end

    private def self_type
      @self_parameter&.fetch(:type)
    end

    private def method_type(owner, name, arguments)
      count = arguments.strip.empty? ? 0 : Calls.split(arguments).size
      methods = @types.methods(owner, name, module_dir: @module_dir)
      (methods.find { |method| method.parameters.size == count } || methods.first)&.return_type
    end

    private def walk_texts(nodes, &)
      nodes.each do |node|
        yield node.text, node
        walk_texts(node.body, &)
        walk_texts(node.alternative, &)
      end
    end
  end
end
