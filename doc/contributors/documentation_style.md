<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Documentation Style Guide

This project follows a strict and specific documentation style designed to be helpful, readable, and consistent. It combines the structural clarity of Christopher Alexander's Pattern Language with the prose style of William Zinsser's *On Writing Well* and the usability of the U.S. Federal Plain Language Guidelines.

**All agents and contributors must adhere to these standards.**

## Where Doc Comments Go

The doc comment of a public class, module, constant, or method goes right above its declaration in the matching `.rbs` file of `sig/`, so that a caller finds its types and its words in one place. `rake rdoc`, `ri`, and the documentation site read it there, as Markdown.

A `.rb` file has the comments that are about its code: why it does what it does, inside a method or above a private one. It also keeps a `:call-seq:`, alone, above its method, since RDoc reads that directive there and nowhere else:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# :call-seq:
#   read(filename, size = nil)
#   read(container, filename, size = nil)
def self.read(first, second = nil, third = nil)
end
```
<!-- SPDX-SnippetEnd -->

## 1. Core Philosophy

*   **Context, Problem, Solution (Alexandrian Form):** Do not just say *what* a class does. Explain *why* it exists. Start with the context, state the problem (the pain point without this tool), and then present the class as the solution.
*   **Prose Style (Zinsser/Klinkenborg):** Use short, punchy sentences. Use active voice. Cut unnecessary words. Avoid "allow," "enable," "provide," "support," "functionality," and "capability" where possible. Weak verbs hide the action. Strong verbs drive the sentence.
*   **User-Centric (Plain Language):** Speak directly to the user ("You"). Don't abstract them away ("The developer"). Focus on their goals and how this tool helps them achieve those goals.
*   **Tone (Supportive and Authoritative, not Hostile or Prescriptive):** Avoid "must," "requires," "need to," or "mandatory." These words sound bossy. Treat the user as a capable peer. Instead of "You must do X," use imperative "Do X" or cause-and-effect "X ensures Y."

## 2. LÖVE Parity in Documentation

Lota binds LÖVE's own C++ engine and translates its Lua API into Ruby by fixed rules ([translation.md](design/translation.md)). Code parity is mechanical: the nouns, verbs, argument order, defaults, and error messages follow `vendor/love`, and tests verify the mapping. Documentation parity is not mechanical, so it works in two tiers.

### Behavioral Contracts: Port Faithfully

Every behavioral claim, caveat, and edge case on the LÖVE wiki and in LÖVE's source has a counterpart truth. State it. A parity reviewer should be able to read the wiki page and the RDoc side by side and find no contradiction.

Some wiki sentences *define* semantics rather than describe them. Port those near-verbatim, because paraphrasing a specification risks changing it. Check each one against `vendor/love` first: the wiki mostly describes LÖVE 11, and where the two disagree, the source wins. When the RDoc for `Lota::Graphics.push` states how deep pushes can nest, the number comes from `MAX_USER_STACK_DEPTH` in `src/modules/graphics/Graphics.h`, not from a page or a memory.

### Explanatory Prose: Write for Rubyists

Everything else follows this guide's voice, not the wiki's. Do not port sentences about Lua machinery: tables used as objects, metatables, `:` versus `.` calls, `nil`-padding of optional arguments, 1-based indices. Translate the fact and drop the machinery. "Returns a table of joysticks" becomes "Returns an Array of joysticks"; a `love.thread` note about isolated Lua states becomes a statement about Ractor-shareability, or nothing at all.

The wiki's coverage is a floor, not a ceiling. Where LÖVE documents a function in one line, write the full Context-Problem-Solution narrative anyway.

### Translated Names

Because the Ruby name differs from the Lua name by rule (`newSpriteBatch` becomes `SpriteBatch.new`, `setBlendMode` becomes `blend_mode=`), every translated method names its LÖVE original, so a reader who arrives from a tutorial can find their footing. The `lota/compat` aliases need no prose of their own beyond a pointer to the idiomatic method.

### Deliberately Unimplemented APIs

When Lota declines to bind something (`love.thread`, for example, which manages Lua states Lota does not have), the docs say *why*, point to the alternative, and leave the door open when a future version could support it.

### Citations

When a class or method mirrors LÖVE, say so and cite the source file it binds or ports (and lines when they matter):

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```rbs
# Saves the current transformation and restores it when the block returns.
#
# ... matching love.graphics.push and love.graphics.pop
# (src/modules/graphics/wrap_Graphics.cpp).
def self.push: () { () -> void } -> void
```
<!-- SPDX-SnippetEnd -->

These citations are for contributors verifying parity. Keep them short, place them after the user-facing prose, and never let them replace the Context-Problem-Solution narrative. A citation answers "where did this shape come from?" It does not answer "why would I call this?"

Files ported from LÖVE's Lua, such as the `love.run` loop from `boot.lua` and `callbacks.lua`, carry SPDX snippet markers (`Zlib`); doc sentences ported from the LÖVE wiki fall under the wiki's own license and need the same care.

## 3. Class Documentation

Every public class must begin with a **Context-Problem-Solution** narrative.

### Structure

1.  **Summary Line:** A single line explaining the class's role.
2.  **Context (Narrative):** A short paragraph establishing the domain or situation.
3.  **Problem (Narrative):** A sentence or two identifying the specific difficulty, complexity, or "pain" the user faces in this context without the class.
4.  **Solution (Narrative):** A sentence explaining how this class solves that problem, often starting with "This class..." or "Use it to...".
5.  **Usage (Narrative):** A concrete "Use it to..." sentence listing common applications.
6.  **Example:** A comprehensive, copy-pasteable code example under `### Examples`. Provide **multiple** examples to cover different use cases (e.g., basic usage vs. advanced configuration).

### Example

**Bad (Generic/Descriptive):**
<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2025 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```rbs
# A class for managing resources.
# It allows the user to store objects by integer ID.
# Supports adding, fetching, and closing.
class ResourceTable
end
```
<!-- SPDX-SnippetEnd -->

**Good (Alexandrian/Zinsser/Plain Language):**
<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2025 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```rbs
# Stores managed objects behind integer handles.
#
# Frontend JavaScript cannot hold Ruby objects. Serializing large
# binary data through JSON on every call is slow and wasteful.
#
# This table stores the object once and hands the frontend a small
# integer "resource ID" (rid) to pass back later.
#
# Use it to share images, file handles, or other heavy objects with
# the WebView.
class ResourceTable
end
```
<!-- SPDX-SnippetEnd -->

## 4. Method and Attribute Documentation

### Prose Style

*   **Attributes:** Use concise noun phrases. Avoid "This attribute returns..." or "Getter for...".
    *   *Bad:* "This is the label of the webview."
    *   *Good:* "The unique label identifying this webview."
*   **Methods:** Use active, third-person present tense verbs.
    *   *Bad:* "Will calculate the total."
    *   *Good:* "Calculates the total."
*   **Context:** For complex methods, you may use a condensed version of the Context-Problem-Solution pattern, but keep it brief.

### Syntax Standards

*   **Examples:** All public methods must include at least one usage example. Put it under `### Example`, indented by four spaces.
*   **Attributes:** Put the comment above the `attr_reader` in the signature.
*   **Parameters:** Describe parameters in a definition list: the name on a line of its own, then `:` and three spaces before the description. Indent each further line of the description by four spaces, with no blank line among them. RDoc takes an indented line after a blank one for code, so a description is one paragraph. `test/doc_comments_test.rb` fails one that is cut in two.
*   **Formatting:** Put identifiers and code in backticks, such as `nil` or `plugin:image|new`.
    *   Do **not** use RDoc's `+code+` or `<tt>`, which Markdown shows as typed.
    *   Do **not** use smart quotes.

### Example

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2025 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```rbs
# The unique label identifying this webview.
attr_reader label: String

# Creates a new Webview wrapper.
#
# label
# :   String, unique among webviews, such as `"main"`. A second webview
#     with the same label raises ArgumentError.
#
# native
# :   Native::WebView handle from wry.
#
# ### Example
#
#     webview = Webview.new(label: "main", native: handle)
#     webview.label # => "main"
def initialize: (label: String, native: Native::WebView) -> void
```
<!-- SPDX-SnippetEnd -->

## 5. RDoc Specifics

*   **No Endless Methods:** Do **not** use Ruby 3.0+ endless method definitions (`def foo = bar`). RDoc currently has a bug where it fails to correctly parse the end of the method, causing subsequent methods to lose their visibility and comment attachment (they show up as undocumented public methods in `rake rdoc:coverage`). Always use standard `def ... end` blocks.
*   **No YARD:** Do not use `@param`, `@return`, or other YARD tags. Write Markdown.
*   **Directives:** Don't use `:nodoc:`, `:stopdoc:`, or `:enddoc:`. Make internal code private, and give it a file of its own that `.rdoc_options` lists ([public-surface.md](design/public-surface.md)).
*   **Headings:** Use `###` for section headings like `### Examples`.
*   **SPDX in Ruby:** Wrap SPDX headers in `#--` / `#++` so they stay out of the rendered docs. A signature file's header has a blank line below it, which keeps it out too.

## 6. Checklist for Agents

Before finalizing documentation, ask:
1.  Did I explain the *problem* this code solves?
2.  Are my sentences short and active? (Did I remove "allows the user to"?)
3.  Is the code example valid and copy-pasteable?
4.  Did I cite the LÖVE source this mirrors?
5.  Did I preserve every behavioral claim and caveat from the LÖVE wiki?
6.  Did I translate or drop Lua machinery instead of porting it?
7.  Did I put symbols and code values in backticks?
8.  Did I document every attribute and parameter?
