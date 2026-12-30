# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "cpp_types"
require_relative "statements"

module Bindings
  # A wrap function that leaves its results to a method of the engine, which
  # it passes the lua_State.
  #
  # LÖVE's Box2D classes push their own results (Body::getMassData), so Lota's
  # physics patch changes those methods, and one takes the place of the
  # pushes with floats that it fills, or with a list that it returns.
  # PatchedCall reads how from the patch, and writes the wrap function as LÖVE
  # writes one whose method does the same: declarations of the floats, the
  # call, and a push of each, or a loop that pushes each element.
  #
  # A method that takes anything else is left as it is. LÖVE's reads what it
  # needs from the lua_State, and only the engine's code shows how.
  class PatchedCall
    # The call, whose count of results the wrap function returns or keeps in a
    # variable.
    CALL = /\A(?:(?<count>\w+)\s*=\s*)?(?<receiver>\w+)\s*->\s*(?<method>\w+)\s*\(\s*L\s*\)\z/
    # LÖVE takes the object off the stack, which the method then counts.
    REMOVES = /\Alua_remove\s*\(\s*L\s*,\s*1\s*\)\z/
    FILLED = "float &"
    LIST = /\Astd::vector\s*<\s*(?<element>.+?)\s*>\z/
    # How LÖVE pushes an element of each type that isn't an engine object.
    PUSHERS = { "int" => "lua_pushinteger", "float" => "lua_pushnumber" }.freeze

    # [nodes] The statements of the wrap function.
    # [method] The CppTypes::Method that a patch declares, given the
    #   receiver's name and the method's.
    def initialize(nodes, &method)
      @nodes = nodes.flat_map { |node| (node.kind == :catch) ? node.body : [node] }
      @call = @nodes.filter_map { |node| node.text.match(CALL) }.first
      @method = method.call(@call[:receiver], @call[:method]) if @call
    end

    # Whether a patch says what the method does in place of its pushes.
    def readable?
      !@method.nil? && (fills? || lists?)
    end

    # The statements, with what the method does in place of the call.
    def statements
      count = @call[:count]
      @nodes.flat_map do |node|
        next made(node) if node.text == @call[0]
        next [] if node.text.match?(REMOVES) || (count && node.text.match?(/\A(?:int\s+#{count}\s*=\s*0|#{count})\z/))

        [node]
      end
    end

    # The types of the variables that the statements declare, by name.
    def locals
      fills? ? names.to_h { |name| [name, "float"] } : {}
    end

    private def fills?
      @method.return_type == "void" && @method.parameters.any? && @method.parameters.all? { |parameter| parameter.type == FILLED }
    end

    private def lists?
      @method.parameters.empty? && @method.return_type.match?(LIST)
    end

    # The names of the floats, which the patch ends with _o, for "out".
    private def names
      @method.parameters.map { |parameter| parameter.name.delete_suffix("_o") }
    end

    private def made(node)
      statement = -> (text, kind: :expression, body: []) { node.with(kind:, text:, body:, alternative: []) }
      fills? ? filled(statement) : listed(statement)
    end

    private def filled(statement)
      [
        *names.map { |name| statement.call("float #{name}") },
        statement.call("#{called}(#{names.join(', ')})"),
        *names.map { |name| statement.call("lua_pushnumber(L, #{name})") },
        statement.call(names.size.to_s, kind: :return),
      ]
    end

    private def listed(statement)
      list = @call[:method].delete_prefix("get").downcase
      pusher = PUSHERS.fetch(@method.return_type[LIST, :element], "luax_pushtype")
      [
        statement.call("#{@method.return_type} #{list} = #{called}()"),
        statement.call("int i = 0; i < (int) #{list}.size(); i++", kind: :loop,
          body: [statement.call("#{pusher}(L, #{list}[i])")]),
        statement.call("(int) #{list}.size()", kind: :return),
      ]
    end

    private def called
      "#{@call[:receiver]}->#{@call[:method]}"
    end
  end
end
