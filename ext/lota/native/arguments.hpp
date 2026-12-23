// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// The types of a binding's number and text parameters, and the one way to
// define a binding.
//
// Lua turns text into a number, and a number into text, where LÖVE's C++
// asks for the other (rule 43 of doc/contributors/design/translation.md),
// and Ruby doesn't. So a binding's signature says which of LÖVE's readings
// each parameter takes, and Methods, below, refuses to compile one that
// doesn't say:
//
//   NumberOrText<double>  luaL_checknumber, luaL_optnumber, and the like
//   TextOrNumber          luaL_checkstring, luaL_optstring, and the like
//   NumberOnly<double>    a number LÖVE asks lua_type for, or one that
//   TextOnly              Lota's Ruby has read already; and text likewise
//
// A binding reads a number as its value, and uses text as the std::string it
// is.

#ifndef LOTA_NATIVE_ARGUMENTS_HPP
#define LOTA_NATIVE_ARGUMENTS_HPP

#include "native/rice.hpp"

#include <any>
#include <concepts>
#include <cstddef>
#include <optional>
#include <stdexcept>
#include <string>
#include <tuple>
#include <type_traits>
#include <utility>
#include <vector>

namespace lota::native {

template <typename T>
concept Number = std::is_arithmetic_v<T> && !std::same_as<T, bool>;

// Whether a parameter takes what Lua converts, or only its own kind.
enum class Reading : bool { ONLY, CONVERTS };

template <Number T, Reading> struct NumberArgument {
  T value{};
};

template <Reading> struct TextArgument : std::string {
  using std::string::string;
  explicit TextArgument(std::string text) : std::string(std::move(text)) {}
};

template <Number T> using NumberOrText = NumberArgument<T, Reading::CONVERTS>;
template <Number T> using NumberOnly = NumberArgument<T, Reading::ONLY>;
using TextOrNumber = TextArgument<Reading::CONVERTS>;
using TextOnly = TextArgument<Reading::ONLY>;

// The number an argument was given, or +fallback+ when it was left out.
template <Number T, Reading R>
constexpr T value_or(const std::optional<NumberArgument<T, R>> &argument, Number auto fallback) {
  return argument.has_value() ? argument->value : static_cast<T>(fallback);
}

// What +argument+ holds, for code that takes an argument of any type: the
// value of a number, given or left out, and anything else as it is.
template <Number T, Reading R> constexpr T held(NumberArgument<T, R> argument) {
  return argument.value;
}
template <Number T, Reading R>
constexpr std::optional<T> held(const std::optional<NumberArgument<T, R>> &argument) {
  return argument.has_value() ? std::optional<T>(argument->value) : std::nullopt;
}
template <typename T> T held(T argument) { return argument; }

// Whether a parameter of type T says which values it takes: every type
// does but a bare number or std::string, and a std::optional of one.
template <typename T> struct SaysWhatItTakes {
  static constexpr bool value = !Number<T> && !std::same_as<T, std::string>;
};
template <typename T> struct SaysWhatItTakes<std::optional<T>> : SaysWhatItTakes<T> {};
template <typename T>
inline constexpr bool says_what_it_takes = SaysWhatItTakes<std::remove_cvref_t<T>>::value;

// Whether Rice converts a parameter of type T: it takes a Rice::Object, or
// one of its subclasses, only by value, and raises "Type is not defined with
// Rice" at the first call of a binding that takes a reference.
template <typename T>
inline constexpr bool rice_takes =
    !(std::is_reference_v<T> && std::derived_from<std::remove_cvref_t<T>, Rice::Object>);

// Whether Rice converts a Ruby value to a new T, where it finds an engine
// object, or a class of LÖVE's or Lota's, inside the Ruby object it's given.
template <typename T> struct Converted : std::false_type {};
template <Number T, Reading R> struct Converted<NumberArgument<T, R>> : std::true_type {};
template <Reading R> struct Converted<TextArgument<R>> : std::true_type {};
template <typename T> struct Converted<std::optional<T>> : std::true_type {};
template <typename T> struct Converted<std::vector<T>> : std::true_type {};

// The type Rice converts a parameter of type T to: the value, for a const
// reference to a converted one, so that each call owns its arguments.
//
// Rice makes one converter for each parameter as it defines the binding, and
// the converter of a reference keeps the value the reference is to. Every
// call of the binding, from any thread, would then read and write that one
// value, and one thread's call could take the text of another's.
template <typename T>
using OwnedByCall = std::conditional_t<std::is_lvalue_reference_v<T> &&
                                           std::is_const_v<std::remove_reference_t<T>> &&
                                           Converted<std::remove_cvref_t<T>>::value,
                                       std::remove_cvref_t<T>, T>;

// Whether +Converter+, which Rice keeps with a binding, holds nothing between
// calls but a pointer to the argument's description, which no call changes.
template <typename Converter>
inline constexpr bool keeps_nothing = sizeof(Converter) <= sizeof(Rice::Arg *);

// Whether calls of a binding share nothing through its parameter of type T.
// Rice also keeps what a function pointer calls in a static member.
template <typename T>
inline constexpr bool owned_by_call =
    !(std::is_reference_v<T> && Converted<std::remove_cvref_t<T>>::value) &&
    !std::is_function_v<std::remove_pointer_t<std::remove_cvref_t<T>>> &&
    keeps_nothing<Rice::detail::From_Ruby<Rice::detail::remove_cv_recursive_t<T>>>;

// The type of a parameter that sets a field of type T: one that converts,
// for a number or text.
template <typename T> struct ConvertingArgument {
  using Type = T;
};
template <Number T> struct ConvertingArgument<T> {
  using Type = NumberOrText<T>;
};
template <> struct ConvertingArgument<std::string> {
  using Type = TextOrNumber;
};
template <typename T> using Converting = ConvertingArgument<T>::Type;

// Lota::Lua (lib/lota/lua.rb), which holds Lua's rules, for the few values
// that need them.
inline VALUE ask_lua(const char *question, VALUE value) {
  const Rice::Object lua(Rice::detail::protect(rb_path2class, "Lota::Lua"));
  return lua.call(question, Rice::Object(value)).value();
}

// Every parameter of a binding says which values it takes, but a first one
// of type VALUE that Rice fills with the receiver, which is a number to C++.
template <typename... Parameters>
inline constexpr bool all_say_what_they_take =
    ((says_what_it_takes<Parameters> && rice_takes<Parameters>) && ...);

template <typename T>
struct Signature : Signature<decltype(&std::remove_cvref_t<T>::operator())> {};
template <typename Result, typename... Parameters> struct Signature<Result (*)(Parameters...)> {
  using Types = std::tuple<std::decay_t<Parameters>...>;
  using Function = Result (*)(Parameters...);
  static constexpr bool calls_share_nothing =
      (owned_by_call<Parameters> && ...) &&
      keeps_nothing<Rice::detail::To_Ruby<Rice::detail::remove_cv_recursive_t<Result>>>;
  static constexpr bool function = all_say_what_they_take<Parameters...>;
  static constexpr bool method = function;
};
template <typename Result, typename... Rest> struct Signature<Result (*)(VALUE, Rest...)> {
  using Types = std::tuple<VALUE, std::decay_t<Rest>...>;
  using Function = Result (*)(VALUE, Rest...);
  static constexpr bool calls_share_nothing = Signature<Result (*)(Rest...)>::calls_share_nothing;
  static constexpr bool function = false;
  static constexpr bool method = all_say_what_they_take<Rest...>;
};
template <typename Class, typename Result, typename... Parameters>
struct Signature<Result (Class::*)(Parameters...)> : Signature<Result (*)(Parameters...)> {};
template <typename Class, typename Result, typename... Parameters>
struct Signature<Result (Class::*)(Parameters...) const> : Signature<Result (*)(Parameters...)> {};

// +binding+, or a function that calls it with arguments of its own, for one
// that takes a converted value by reference (OwnedByCall).
template <typename Binding, typename Result, typename... Parameters>
auto owning_arguments(Binding binding, Result (* /*signature*/)(Parameters...)) {
  if constexpr ((std::same_as<OwnedByCall<Parameters>, Parameters> && ...)) {
    return binding;
  } else {
    return [binding = std::move(binding)](OwnedByCall<Parameters>... arguments) -> Result {
      const std::tuple<OwnedByCall<Parameters>...> owned(
          std::forward<OwnedByCall<Parameters>>(arguments)...);
      return std::apply(binding, owned);
    };
  }
}
template <typename Binding> auto owning_arguments(Binding binding) {
  if constexpr (std::is_member_function_pointer_v<Binding>) {
    return binding;
  } else {
    return owning_arguments(std::move(binding), typename Signature<Binding>::Function{});
  }
}

// The type owning_arguments makes of a Binding.
template <typename Binding> using Owning = decltype(owning_arguments(std::declval<Binding>()));

// Raises unless the default of +argument+, if it has one, is a T, the type of
// its parameter in the binding +name+. Rice keeps a default in a std::any, so
// the compiler can't tell, and Rice raises "bad any_cast" only for a call that
// leaves the argument out. Rice::Arg::defaultValue isn't const, so neither is
// +argument+.
template <typename T> void check_default(const std::string &name, Rice::Arg &argument) {
  // A std::any can't hold a type that can't be copied, such as an engine
  // object taken by reference, so its parameter can't have a default.
  if constexpr (std::is_copy_constructible_v<T>) {
    if (!argument.hasDefaultValue()) {
      return;
    }
    try {
      static_cast<void>(argument.defaultValue<T>());
    } catch (const std::bad_any_cast &) {
      throw std::logic_error("The default of " + argument.name + " in " + name +
                             " has another type than the parameter.");
    }
  }
}

inline std::tuple<Rice::Arg> only_arguments(const Rice::Arg &argument) { return {argument}; }
template <typename Other> std::tuple<> only_arguments(const Other & /*other*/) { return {}; }

// check_default of each Rice::Arg among +arguments+, whose parameters have
// the types +Types+ after the first +Skipped+.
template <typename Types, std::size_t Skipped, typename... Arguments>
void check_defaults(const std::string &name, const Arguments &...arguments) {
  auto given = std::tuple_cat(only_arguments(arguments)...);
  [&]<std::size_t... Index>(std::index_sequence<Index...>) {
    (check_default<std::tuple_element_t<Index + Skipped, Types>>(name, std::get<Index>(given)),
     ...);
  }(std::make_index_sequence<std::tuple_size_v<decltype(given)>>{});
}

// Defines bindings on +Bound+, a Rice::Module or a Rice::Data_Type, as
// Rice's define_method and define_singleton_function do.
template <typename Bound> class Methods {
public:
  explicit Methods(Bound bound) : bound_(std::move(bound)) {}

  template <typename Binding, typename... Arguments>
  Methods &method(const char *name, Binding binding, const Arguments &...arguments) {
    static_assert(Signature<Binding>::method,
                  "a number or text parameter has a type from native/arguments.hpp that says which "
                  "values it takes, and Rice takes a Rice::Object only by value");
    check_defaults<typename Signature<Binding>::Types, 1>(name, arguments...);
    static_assert(Signature<Owning<Binding>>::calls_share_nothing,
                  "Rice keeps this binding's argument or result between calls, where another "
                  "thread's call changes it: take or return it by value");
    bound_.define_method(name, owning_arguments(std::move(binding)), arguments...);
    return *this;
  }

  template <typename Binding, typename... Arguments>
  Methods &function(const char *name, Binding binding, const Arguments &...arguments) {
    static_assert(Signature<Binding>::function,
                  "a number or text parameter has a type from native/arguments.hpp that says which "
                  "values it takes, and Rice takes a Rice::Object only by value");
    check_defaults<typename Signature<Binding>::Types, 0>(name, arguments...);
    static_assert(Signature<Owning<Binding>>::calls_share_nothing,
                  "Rice keeps this binding's argument or result between calls, where another "
                  "thread's call changes it: take or return it by value");
    bound_.define_singleton_function(name, owning_arguments(std::move(binding)), arguments...);
    return *this;
  }

  template <typename Class, typename... Parameters, typename... Arguments>
  Methods &constructor(Rice::Constructor<Class, Parameters...> constructor,
                       const Arguments &...arguments) {
    static_assert(all_say_what_they_take<Parameters...>,
                  "a number or text parameter has a type from native/arguments.hpp that says which "
                  "values it takes, and Rice takes a Rice::Object only by value");
    static_assert((owned_by_call<Parameters> && ...),
                  "Rice keeps this constructor's argument between calls, where another thread's "
                  "call changes it: take it by value");
    bound_.define_constructor(constructor, arguments...);
    return *this;
  }

  // A reader and a writer of +field+, whose writer converts as LÖVE's
  // reads of a table's fields do.
  template <typename Class, typename Field>
  Methods &field(const std::string &name, Field Class::*field) {
    bound_.define_method(name, [field](const Class &self) { return self.*field; });
    bound_.define_method(
        name + "=",
        [field](Class &self, Converting<Field> value) { self.*field = held(std::move(value)); },
        Rice::Arg("value"));
    return *this;
  }

private:
  Bound bound_;
};

} // namespace lota::native

namespace Rice::detail {

template <typename T, lota::native::Reading R> struct Type<lota::native::NumberArgument<T, R>> {
  static bool verify() { return true; }
  static VALUE rubyKlass() { return rb_cNumeric; }
};

// A number, or text Lua reads as one, which costs a number one test of its
// type.
template <typename T, lota::native::Reading R> class From_Ruby<lota::native::NumberArgument<T, R>> {
public:
  From_Ruby() = default;
  explicit From_Ruby(Arg * /*arg*/) {}

  static double is_convertible(VALUE /*value*/) { return Convertible::Exact; }

  static lota::native::NumberArgument<T, R> convert(VALUE value) {
    if constexpr (R == lota::native::Reading::CONVERTS) {
      if (RB_TYPE_P(value, T_STRING)) {
        value = lota::native::ask_lua("check_number", value);
      }
    }
    return {From_Ruby<T>().convert(value)};
  }
};

template <typename T, lota::native::Reading R> class To_Ruby<lota::native::NumberArgument<T, R>> {
public:
  To_Ruby() = default;
  explicit To_Ruby(Arg * /*arg*/) {}

  static VALUE convert(const lota::native::NumberArgument<T, R> &argument) {
    return To_Ruby<T>().convert(argument.value);
  }
};

template <lota::native::Reading R> struct Type<lota::native::TextArgument<R>> {
  static bool verify() { return true; }
  static VALUE rubyKlass() { return rb_cString; }
};

// A String, or a number as the text Lua writes for it.
template <lota::native::Reading R> class From_Ruby<lota::native::TextArgument<R>> {
public:
  From_Ruby() = default;
  explicit From_Ruby(Arg * /*arg*/) {}

  static double is_convertible(VALUE /*value*/) { return Convertible::Exact; }

  static lota::native::TextArgument<R> convert(VALUE value) {
    if constexpr (R == lota::native::Reading::CONVERTS) {
      if (!RB_TYPE_P(value, T_STRING) && rb_obj_is_kind_of(value, rb_cNumeric) == Qtrue) {
        value = lota::native::ask_lua("text", value);
      }
    }
    return lota::native::TextArgument<R>(From_Ruby<std::string>().convert(value));
  }
};

template <lota::native::Reading R> class To_Ruby<lota::native::TextArgument<R>> {
public:
  To_Ruby() = default;
  explicit To_Ruby(Arg * /*arg*/) {}

  static VALUE convert(const lota::native::TextArgument<R> &text) {
    return To_Ruby<std::string>().convert(text);
  }
};

} // namespace Rice::detail

#endif // LOTA_NATIVE_ARGUMENTS_HPP
