<!--
SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>

SPDX-License-Identifier: CC-BY-SA-4.0
-->

# What a Game Can Reach

What a game can call on Lota is what it may rely on. Ruby refuses the rest, and the signatures that a game's developer gets, the reference, and `rake api:check` all leave it out. This document says how those four are kept in step, and why the signatures have the shape they have.

## Privacy starts below the module `Lota`

Ruby refuses a qualified name of a private constant, such as `Lota::Native`, wherever the code that names it is. It never refuses a bare name that it finds by looking outward through the modules around the code. So Lota's own code opens the module `Lota` and writes `Native`, and so do the entry scripts, the Rake tasks, and the tests that use an internal.

A game's code opens the module too, or defines methods on it, for its callbacks. So a `const_added` hook that makes every new constant of `Lota` private, as [Poka-Yoke Mutation](https://github.com/setdef/PokaYokeMutation/blob/trunk/docs/contributors/design/public-surface.md) has, would make a game's constants private as well. Each file that defines an internal calls `private_constant` instead, and `test/lota_test.rb` lists what is left.

A public class can't make a method private when another of Lota's classes calls it. Such a call goes through `__send__`, as `from_native` is called. When most of a class is for Lota alone, the class is split: `Lota::Boot` has what an entry script calls, and the private `Lota::BootSequence` has the rest.

## Signatures on two sides

RBS has no visibility for a class, a module, or a constant. When it loads a gem's signatures, it skips each folder whose name starts with `_`. So the signature of anything that a game can't reach is in `sig/_internal/`, at the path it would have in `sig/`. Steep reads both for Lota's own code.

One class can be on both sides, since RBS adds up the declarations of a class. `sig/lota/graphics/texture.rbs` declares what a game calls on a Texture. `sig/_internal/lota/graphics/texture.rbs` opens the class again, for its private and protected methods, its instance variables, and the engine class it wraps:

```rbs
class Texture
  attr_reader native: Native::Texture
end
```

That line is how about 50 public classes, which each wrap one of `Lota::Native`'s, are checked in full without naming it in public. `Lota::Object` defines the protected reader, and each class's internal signature narrows what the reader returns and types `@native`. Two rules follow:

- **A class with subclasses that wrap other engine classes has no type for `@native`.** Steep takes one type for an instance variable in a class and all its subclasses. So the signatures of `Lota::Object`, `Lota::Data`, `Lota::Physics::Shape`, and `Lota::Physics::Joint` say `native ()`, which declares the reader without the variable, and their code calls `native`. In their code, Steep doesn't check `@native`, and its default level says nothing.
- **`rake rbs:parity` accepts a reader that a subclass's signature narrows,** though the subclass doesn't define it. A reader only returns what each class set. It still refuses any other inherited method.

`rake rbs:parity` also accepts the methods of the interface `Lota::_Callbacks`, which a game defines and Lota doesn't ([game.md](game.md#what-the-signatures-say-of-the-callbacks)).

A signature also decides what Steep reports in a game that is right, so three shapes are chosen for that:

- **A method that returns several results has a tuple for its type,** `[Float, Float]`. From an `Array[Float]`, each of `x, y = body.position` could be `nil`, and Steep would report the arithmetic after it. `test/native/result_types_test.rb` compares the tuples with what the engine returns. Steep 2.2.1 reports a tuple passed with a splat, and `Lota::Graphics.background_color`, whose use is `clear(*background_color)`, stays an Array for that reason.
- **The lowercase accessors, such as `Lota.graphics`, leave their `nil` to the annotation `implicitly-returns-nil`,** as `Array#[]` does in RBS's own signatures. A game that didn't turn a module off is right to call it without asking. A project that wants to be told writes `implicitly_returns_nil!` in its `Steepfile`.
- **What takes a function takes a `Proc` or a `Method` by name,** beside an interface with `call`, since Steep doesn't take a lambda for an object that has the interface. It reports an object of a game's own whose `call` takes fewer arguments than Lota has.

`initialize_copy` is the one private method declared outside: a game calls it by `clone` and `dup`, and the reference documents what the copy is.

Types that public methods take or return stay in public, whichever code uses them most. `Lota::Event` has the types of an event's arguments, which the private `Lota::Variant` reads.

These lost:

- **A type parameter, `Texture < Object[Native::Texture]`,** which Lota had. The superclass's argument is part of the public declaration, so the public signatures aren't valid without `Lota::Native`'s 3,500 lines.
- **A type parameter whose argument is a public interface,** one for each engine class. A game's developer would get about 50 interfaces that no game can use, and each binding's signature would be written twice.
- **Empty public declarations of `Lota::Native`'s classes.** Steep would accept `Lota::Native::Texture` in a game, where Ruby raises.
- **`untyped`, or a type that every engine class shares, for `native`.** Steep would no longer check the calls that Lota makes to the engine, hundreds of them.
- **Public signatures that a program writes from the full ones** as a gem is built. The files in the repository wouldn't be what a developer gets, and the doc comments need one place to be written.
- **The whole class in `sig/_internal/`, and an interface in public.** A game makes a Texture with `new` and asks `is_a?`, which an interface doesn't have.

Three checks keep the sides right:

- `rake rbs:parity` compares each side with what the loaded code lets a game reach (`tasks/signature_sides.rb`). Poka-Yoke Mutation reads its source for that. Lota's check loads the code, as the parity check has to, so it also sees the constants that the extension defines, and the methods.
- `rake rbs:public` has RBS load Lota as a library, as it does for a game's developer, and validate what it got. A second target in the `Steepfile` can't do this: Steep validates a signature for the first target that has it.
- `test/reference_test.rb` compares the reference with the constants that a game can reach.

## The reference

RDoc reads `lib/` and `sig/`, and gives a page to a class that `private_constant` hides. So `.rdoc_options` leaves out `sig/_internal/` and each file of `lib/` that defines only internals, and an internal class or module has a file with nothing public in it. RDoc does leave out a private constant that holds a value, so such a one can stay beside the code that reads it. It also leaves out the folders of code that isn't Lota's library, such as `tasks/`. Its `visibility` is `public`, which keeps out `Lota::Object`'s protected reader, and `lota.gemspec` passes that on too. `rake rdoc` and [RDoculous](https://github.com/setdef/RDoculous) read `.rdoc_options`, and `lota.gemspec` passes the same list to the RDoc that `gem install` runs, which doesn't. The gemspec also lists the signatures for that RDoc, which looks in the gem's `lib/` alone by itself. RDoc also gives a page to an interface of RBS, which a game can't name, so Lota's interfaces are in `sig/lota/callables.rbs`, which `.rdoc_options` leaves out too. `:nodoc:` isn't used, since RDoc ignores it in several places without a word. Alibi fails a commit that brings one back.

## What this doesn't do

- It doesn't stop a game that means to reach in. A game that opens the module `Lota` and writes `Native` gets it, as `Lota.const_get(:Native)` and `__send__` do.
- The cop that Lota gives RuboCop is in the reference, since a developer turns it on, so its doc comments are on a public signature. That one names no superclass and no type of RuboCop's, which `rake rbs:public` doesn't load. `sig/_internal/` has both.
- `sig/fiddle.rbs` is public and isn't Lota's. RBS has no signatures of Fiddle, and some of Lota's methods take and return a `Fiddle::Pointer`.
