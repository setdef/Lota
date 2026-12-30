# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Bindings
  # The statements of a C++ function body, as a tree.
  #
  # A wrap function's body is straight-line code with a few branches: read
  # the arguments, call the engine, push the results. Its control flow is
  # what tells one overload from another (if (lua_isnoneornil(L, 5))), so
  # the parser needs the branches, but not the expressions inside them.
  # Statements splits a body into blocks, if/else, loops, switches,
  # returns, and expression statements, and keeps each expression as text.
  # A lambda passed to luax_catchexcept is opened up as a block of its own,
  # since LÖVE wraps most engine calls in one.
  module Statements
    # One statement.
    #
    # [kind] :expression, :return, :block, :if, :loop, :switch, :label,
    #   :jump (break or continue), :catch (a luax_catchexcept lambda), or
    #   :try (a try block).
    # [text] The statement's own text: the expression, the returned value,
    #   the condition of an if, loop, or switch, or the exception a try's
    #   catch declares.
    # [line] The line it starts on, in its file.
    # [body] The statements inside it (a block, a branch, a loop, a lambda).
    # [alternative] An if's else branch, a try's catch block, or an empty
    #   Array.
    class Node < Data.define(:kind, :text, :line, :body, :alternative)
      # This statement and every statement inside it, depth first.
      def each_node(&)
        return enum_for(:each_node) unless block_given?

        yield self
        (body + alternative).each { |node| node.each_node(&) }
      end

      # This statement with what the block makes of its text, and of the
      # text of every statement inside it.
      def map_text(&)
        with(text: yield(text), body: body.map { |node| node.map_text(&) },
          alternative: alternative.map { |node| node.map_text(&) })
      end
    end

    # Raised when a body has a shape this parser does not read, such as an
    # unbalanced bracket.
    class Unreadable < StandardError; end

    KEYWORDS = %w[if for while do switch return break continue case default else try].freeze
    # A declaration's type, and the declarators after it: a name, with
    # the pointer or reference marks before it and an initializer after.
    DECLARATION = /\A(?<type>(?:const\s+)?[\w:]+)\s*(?<declarators>[*&]*\s*[A-Za-z_]\w*\s*(?:=.*)?,.*)\z/m
    DECLARATOR = /\A[*&]*\s*[A-Za-z_]\w*\s*(?:=.+)?\z/m
    # A call that hands the matrix of a Transform, or of the nine numbers in
    # its place, to a lambda.
    PLACE = /\Aluax_checkstandardtransform\s*\(\s*L\s*,\s*(?<index>\w+)\s*,\s*\[&\]\s*\(\s*const\s+Matrix4\s*&\s*(?<name>\w+)\s*\)\s*\{/
    CATCH = /\Aluax_catchexcept\s*\(\s*L\s*,\s*\[[^\]]*\]\s*\(\s*\)\s*(?:->\s*[\w:]+\s*)?\{/

    # The statements of +text+, which starts at +offset+ in +source+ (a
    # CppSource), for line numbers.
    def self.parse(text, offset, source)
      Parser.new(text, offset, source).statements(0, text.length)
    end

    # +text+ split at each comma outside parentheses, brackets, braces,
    # and literals, each part stripped.
    def self.top_level_split(text)
      parts = [+""]
      index = 0
      while index < text.length
        char = text[index]
        finish = if "([{".include?(char)
          matching(text, index) + 1
        elsif ['"', "'"].include?(char)
          skip_literal(text, index)
        else
          index + 1
        end
        (char == ",") ? parts << +"" : parts.last << text[index...finish]
        index = finish
      end
      parts.map(&:strip)
    end

    # The offset of the bracket that closes the one at +open+ in +text+.
    def self.matching(text, open)
      closers = { "(" => ")", "[" => "]", "{" => "}" }
      stack = []
      index = open
      while index < text.length
        char = text[index]
        if closers.key?(char)
          stack << closers.fetch(char)
        elsif closers.value?(char)
          raise Unreadable, "unbalanced #{char}" unless stack.pop == char
          return index if stack.empty?
        elsif ['"', "'"].include?(char)
          index = skip_literal(text, index) - 1
        end
        index += 1
      end
      raise Unreadable, "no bracket closes the one at offset #{open}"
    end

    # The offset just past the literal at +start+.
    def self.skip_literal(text, start)
      quote = text[start]
      index = start + 1
      index += (text[index] == "\\") ? 2 : 1 while index < text.length && text[index] != quote
      index + 1
    end

    # +text+ with each variable or parameter +names+ has the new name of
    # renamed, and what is a member, belongs to a class, or stands in a
    # literal left alone.
    def self.rename(text, names)
      text.gsub(/"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'|(?:(?:\.|->|::)\s*)?[A-Za-z_]\w*/) { |piece| names.fetch(piece, piece) }
    end

    # Reads statements from a span of text.
    class Parser
      def initialize(text, offset, source)
        @text = text
        @offset = offset
        @source = source
      end

      # The statements between +start+ and +finish+.
      def statements(start, finish)
        nodes = []
        index = skip_space(start, finish)
        while index < finish
          node, index = statement(index, finish)
          nodes.concat(declarations(node)) if node
          index = skip_space(index, finish)
        end
        nodes
      end

      # +node+, or, where it declares several variables of one type
      # (int width = 0, height = 0; SoundData *t = ..., *c = nullptr),
      # one declaration of each, as if LÖVE had written them apart, so
      # each variable has its own type and initializer.
      private def declarations(node)
        return [node] unless node.kind == :expression

        match = node.text.match(DECLARATION) or return [node]
        declarators = Statements.top_level_split(match[:declarators])
        return [node] unless declarators.size > 1 && declarators.all? { |part| part.match?(DECLARATOR) }

        declarators.map { |part| node.with(text: "#{match[:type]} #{part}") }
      end

      private def statement(index, finish)
        word = @text[index..][/\A[A-Za-z_]\w*/]
        return block(index) if @text[index] == "{"
        return [nil, index + 1] if @text[index] == ";"
        return keyword(word, index, finish) if KEYWORDS.include?(word)

        expression(index, finish)
      end

      private def block(index)
        close = Statements.matching(@text, index)
        [node(:block, "", index, statements(index + 1, close)), close + 1]
      end

      private def keyword(word, index, finish)
        case word
        when "if" then conditional(index, finish)
        when "for", "while", "switch" then looping(word, index, finish)
        when "do" then do_loop(index, finish)
        when "return" then simple(:return, index, index + "return".length, finish)
        when "break", "continue" then simple(:jump, index, index, finish)
        when "case", "default" then label(index)
        when "try" then attempt(index, finish)
        else raise Unreadable, "#{word} without an if"
        end
      end

      private def conditional(index, finish)
        condition, after = parenthesized(index + 2)
        consequent, after = statement(skip_space(after, finish), finish)
        alternative = []
        rest = skip_space(after, finish)
        if @text[rest..][/\Aelse\b/]
          other, after = statement(skip_space(rest + 4, finish), finish)
          alternative = [other].compact
        end
        [Node.new(kind: :if, text: condition, line: line(index), body: [consequent].compact, alternative:), after]
      end

      private def looping(word, index, finish)
        header, after = parenthesized(index + word.length)
        inner, after = statement(skip_space(after, finish), finish)
        [node((word == "switch") ? :switch : :loop, header, index, [inner].compact), after]
      end

      private def do_loop(index, finish)
        inner, after = statement(skip_space(index + 2, finish), finish)
        rest = skip_space(after, finish)
        raise Unreadable, "do without while" unless @text[rest..][/\Awhile\b/]

        header, after = parenthesized(rest + 5)
        [node(:loop, header, index, [inner].compact), @text.index(";", after) + 1]
      end

      # A try block and its one catch, as w_File_open catches the
      # engine's exception around the call that throws it (wrap_File.cpp:
      # 84-91).
      private def attempt(index, finish)
        body, after = statement(skip_space(index + 3, finish), finish)
        rest = skip_space(after, finish)
        raise Unreadable, "try without a catch" unless @text[rest..][/\Acatch\b/]

        exception, after = parenthesized(rest + 5)
        handler, after = statement(skip_space(after, finish), finish)
        node = Node.new(kind: :try, text: exception, line: line(index), body: opened(body),
          alternative: opened(handler))
        [node, after]
      end

      # The statements of +node+, a block's own where it is one.
      private def opened(node)
        return [] unless node

        (node.kind == :block) ? node.body : [node]
      end

      private def label(index)
        colon = @text.index(/:(?!:)/, index)
        [node(:label, @text[index...colon].strip, index, []), colon + 1]
      end

      private def simple(kind, index, start, finish)
        stop = statement_end(start, finish)
        [node(kind, @text[start...stop].strip, index, []), stop + 1]
      end

      private def expression(index, finish)
        stop = statement_end(index, finish)
        text = @text[index...stop].strip
        match = CATCH.match(text) || PLACE.match(text)
        return [node(:expression, text, index, []), stop + 1] unless match

        open = index + match.end(0) - 1
        body = statements(open + 1, Statements.matching(@text, open))
        [match.names.empty? ? node(:catch, text, index, body) : placed(match, index, body), stop + 1]
      end

      # The statements of the lambda of PLACE, after one that reads the matrix
      # into the lambda's parameter.
      private def placed(match, index, body)
        read = "const Matrix4 #{match[:name]} = luax_checkstandardtransform(L, #{match[:index]})"
        node(:block, "", index, [node(:expression, read, index, []), *body])
      end

      # The text inside the parentheses that open at or after +index+,
      # and the offset after them.
      private def parenthesized(index)
        open = @text.index("(", index)
        close = Statements.matching(@text, open)
        [@text[(open + 1)...close].strip, close + 1]
      end

      # The offset of the semicolon that ends the statement at +index+.
      private def statement_end(index, finish)
        while index < finish
          char = @text[index]
          return index if char == ";"

          index = if "([{".include?(char)
            Statements.matching(@text, index) + 1
          elsif ['"', "'"].include?(char)
            Statements.skip_literal(@text, index)
          else
            index + 1
          end
        end
        raise Unreadable, "a statement has no semicolon"
      end

      private def skip_space(index, finish)
        index += 1 while index < finish && @text[index].match?(/\s/)
        index
      end

      private def node(kind, text, index, body)
        Node.new(kind:, text:, line: line(index), body:, alternative: [])
      end

      private def line(index)
        @source.line_of(@offset + index)
      end
    end
  end
end
