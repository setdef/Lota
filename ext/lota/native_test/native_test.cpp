// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// LotaNativeTest: test-only bindings (native_test/CMakeLists.txt).

#include "native/binding.hpp"
#include "native/errors.hpp"
#include "native/global_position.hpp"
#include "native/luajit.hpp"
#include "native/ruby.hpp"
#include "native_test/crash_reports.hpp"
#include "native_test/dialogs.hpp"

#include "filesystem/FileData.h"
#include "graphics/Font.h"
#include "graphics/Mesh.h"
#include "graphics/TextBatch.h"
#include "graphics/Texture.h"
#include "image/ImageData.h"
#include "math/RandomGenerator.h"

#include <algorithm>
#include <array>
#include <atomic>
#include <barrier>
#include <bit>
#include <chrono>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <initializer_list>
#include <iterator>
#include <map>
#include <memory>
#include <optional>
#include <span>
#include <stdexcept>
#include <string>
#include <system_error>
#include <thread>
#include <type_traits>
#include <utility>
#include <vector>

#include <SDL3/SDL_error.h>
#include <SDL3/SDL_events.h>
#include <SDL3/SDL_init.h>
#include <SDL3/SDL_joystick.h>
#include <SDL3/SDL_keyboard.h>
#include <SDL3/SDL_keycode.h>
#include <SDL3/SDL_mouse.h>
#include <SDL3/SDL_rect.h>
#include <SDL3/SDL_scancode.h>
#include <SDL3/SDL_stdinc.h>
#include <SDL3/SDL_timer.h>
#include <SDL3/SDL_touch.h>
#include <SDL3/SDL_video.h>

#include <ruby/debug.h>

#ifndef _WIN32
#include <spawn.h>
#include <unistd.h>
#endif
// O_RDONLY, which macOS's SDK declares in sys/fcntl.h and glibc in fcntl.h.
#ifdef __APPLE__
#include <CoreFoundation/CFBase.h>
#include <sys/fcntl.h>
#elif !defined(_WIN32)
#include <fcntl.h>
#endif

// The parity harness's audio device (loopback.cpp), which the harness
// loads with DYLD_INSERT_LIBRARIES on macOS and LD_PRELOAD on Linux. A Ruby
// extension leaves undefined what it does not link (on macOS with
// -undefined dynamic_lookup), so this bundle finds it in whichever image
// has it, and the weak reference makes it nullptr in a process the harness
// did not load it into.
#ifdef __APPLE__
extern "C" __attribute__((weak_import)) long lota_loopback_render(const char *path, double dt);
// The parity harness's Metal watch (metal_watch.mm), found the same way.
// Its status is an MTLCommandBufferStatus, an NSUInteger (MTLCommandBuffer.h).
extern "C" __attribute__((weak_import)) void
lota_metal_watch_check(int waited, unsigned long status, long code);
// Metal's MTLCreateSystemDefaultDevice (Metal/MTLDevice.h), which this C++
// file declares as returning the device as a Core Foundation reference, the
// caller's to release, and finds the same way, so that the watch, when
// loaded, interposes its calls.
extern "C" __attribute__((weak_import)) CFTypeRef MTLCreateSystemDefaultDevice();
#elif defined(_WIN32)
// Windows has no way to load a library into a program before it starts,
// as DYLD_INSERT_LIBRARIES and LD_PRELOAD do, so the parity harness, and
// its loopback device, run only on macOS and Linux (CMakeLists.txt).
constexpr long (*lota_loopback_render)(const char *path, double dt) = nullptr;
#else
extern "C" __attribute__((weak)) long lota_loopback_render(const char *path, double dt);
#endif

namespace {

using love::math::RandomGenerator;

// What Methods refuses to define (native/arguments.hpp): a binding with a
// bare number or std::string among its parameters, which says nothing of
// whether it takes the other as Lua would convert it.
using lota::native::Methods;
namespace ruby = lota::native::ruby;
using lota::native::NumberOnly;
using lota::native::NumberOrText;
using lota::native::Signature;
using lota::native::TextOnly;
using lota::native::TextOrNumber;
static_assert(Signature<void (*)(NumberOrText<double>, NumberOnly<int>, bool)>::function);
static_assert(Signature<void (*)(const TextOrNumber &, std::optional<TextOnly>)>::function);
static_assert(!Signature<void (*)(double)>::function);
static_assert(!Signature<void (*)(bool, std::optional<int>)>::function);
static_assert(!Signature<void (*)(const std::string &)>::function);
static_assert(!Signature<void (*)(const std::optional<std::string> &)>::function);
static_assert(!Signature<void (*)(VALUE)>::function);
static_assert(Signature<void (*)(Rice::Object)>::function);
static_assert(!Signature<void (*)(const Rice::Object &)>::function);
static_assert(Signature<void (*)(VALUE, NumberOrText<double>)>::method);
static_assert(!Signature<void (*)(VALUE, double)>::method);

// And one whose argument or result Rice would keep where another thread's
// call of the same binding changes it.
using lota::native::owned_by_call;
static_assert(owned_by_call<lota::native::OwnedByCall<const TextOrNumber &>>);
static_assert(owned_by_call<lota::native::OwnedByCall<const std::optional<TextOnly> &>>);
static_assert(owned_by_call<const RandomGenerator &>);
static_assert(owned_by_call<RandomGenerator *>);
static_assert(owned_by_call<lota::native::OwnedByCall<const std::vector<double> &>>);
static_assert(!owned_by_call<lota::native::OwnedByCall<const std::map<int, int> &>>);
static_assert(!owned_by_call<TextOrNumber &>);
static_assert(!owned_by_call<const std::optional<TextOnly> &>);
static_assert(!owned_by_call<const std::string &>);
static_assert(!owned_by_call<const int &>);
static_assert(!owned_by_call<const std::vector<double> &>);
static_assert(!owned_by_call<std::vector<double> *>);
static_assert(!owned_by_call<void (*)(int)>);

// Counted objects count per generation, so a test counts only what it
// made: an object an earlier test left for the collector, destroyed during
// this test, is not counted.
std::atomic<long> &generation() {
  static std::atomic<long> current{0};
  return current;
}

std::atomic<long> &constructions() {
  static std::atomic<long> count{0};
  return count;
}

std::atomic<long> &destructions() {
  static std::atomic<long> count{0};
  return count;
}

// How many Confined objects of this generation were destroyed off the main
// thread.
std::atomic<long> &off_main_thread_destructions() {
  static std::atomic<long> count{0};
  return count;
}

// Starts a generation: counting begins again from zero.
long begin_generation() {
  constructions() = 0;
  destructions() = 0;
  off_main_thread_destructions() = 0;
  return ++generation();
}

// An engine object that counts how many of its generation were constructed
// and destroyed.
class Counted : public love::Object {
public:
  Counted() { ++constructions(); }
  Counted(const Counted &) = delete;
  Counted(Counted &&) = delete;
  Counted &operator=(const Counted &) = delete;
  Counted &operator=(Counted &&) = delete;
  ~Counted() override {
    if (generation_ == generation()) {
      ++destructions();
    }
  }

  // Read in this bundle's own code, so ASan checks the read.
  [[nodiscard]] int marker() const { return marker_; }

  // The generation it was made in. (Not named generation(), which would
  // hide the counter that generation_ is initialized from.)
  [[nodiscard]] long made_in() const { return generation_; }

private:
  long generation_ = generation();
  int marker_ = 1;
};

// An engine object of a main-thread module, as far as the memory rule is
// concerned (ReleasedOnMainThread, below): it counts its constructions and
// destructions in the same generation as Counted, and how many of its
// destructions ran off the main thread.
class Confined : public love::Object {
public:
  Confined() { ++constructions(); }

  // The generation it was made in. (Not named generation(), which would
  // hide the counter that generation_ is initialized from.)
  [[nodiscard]] long made_in() const { return generation_; }

  Confined(const Confined &) = delete;
  Confined(Confined &&) = delete;
  Confined &operator=(const Confined &) = delete;
  Confined &operator=(Confined &&) = delete;
  ~Confined() override {
    if (generation_ == generation()) {
      ++destructions();
      if (!lota::native::on_main_thread()) {
        ++off_main_thread_destructions();
      }
    }
  }

private:
  long generation_ = generation();
};

} // namespace

// Confined is released only on the main thread, as a Texture is. This
// bundle has one translation unit, so every wrapper of Confined sees this.
template <> struct lota::native::ReleasedOnMainThread<Confined> : std::true_type {};

namespace {

// The one engine object C++ holds on its own, as LÖVE's modules hold
// objects with love::StrongRef.
love::StrongRef<love::Object> &held() {
  static love::StrongRef<love::Object> reference;
  return reference;
}

Counted *held_counted() {
  auto *counted = dynamic_cast<Counted *>(held().get());
  if (counted == nullptr) {
    throw std::runtime_error("no Counted is held");
  }
  return counted;
}

// An object of class +name+ from Lota::Native, the other bundle. That
// bundle has its own Rice registries, so this one cannot unwrap through
// them, but both are compiled from the same Rice header, so its wrapper's
// virtual get() returns the pointer here as it would there.
template <typename T> T *foreign(VALUE value, const char *name) {
  const Rice::Object object(value);
  // +name+ may name a class inside a module of Lota::Native, such as
  // Graphics::Font, which Ruby's constants are looked up in one by one.
  Rice::Object expected = Rice::define_module_under(Rice::define_module("Lota"), "Native");
  const std::string path(name);
  for (std::size_t start = 0; start <= path.size();) {
    const std::size_t end = std::min(path.find("::", start), path.size());
    expected = Rice::Module(expected.value()).const_get(path.substr(start, end - start));
    start = end + 2;
  }
  if (!object.is_a(expected)) {
    throw std::invalid_argument(std::string("expected a Lota::Native::") + name);
  }
  Rice::detail::WrapperBase *wrapper = Rice::detail::getWrapper(object.value());
  // Rice's get() takes the type it checks against as non-const, though it
  // only reads it; Ruby hands the object's own type out as const.
  // NOLINTNEXTLINE(cppcoreguidelines-pro-type-const-cast)
  auto *type = const_cast<rb_data_type_t *>(RTYPEDDATA_TYPE(object.value()));
  return static_cast<T *>(wrapper->get(type));
}

// Engine objects C++ holds on its own, many at once.
std::vector<love::StrongRef<love::Object>> &observed() {
  static std::vector<love::StrongRef<love::Object>> references;
  return references;
}

// Holds +object+, a Lota::Native object of class +name+.
template <typename T> void observe(VALUE value, const char *name) {
  observed().emplace_back(foreign<T>(value, name), love::Acquire::RETAIN);
}

// A binding that observes the object it's given, of Lota::Native's class
// +name+.
template <typename T> auto observer(const char *name) {
  return [name](Rice::Object given) {
    const Rice::Object object = std::move(given);
    observe<T>(object, name);
  };
}

// Each observed object's reference count, in the order they were observed.
std::vector<int> observed_reference_counts() {
  std::vector<int> counts;
  counts.reserve(observed().size());
  for (const auto &reference : observed()) {
    counts.push_back(reference->getReferenceCount());
  }
  return counts;
}

int held_reference_count() { return held() ? held()->getReferenceCount() : 0; }

// The address of an engine object C++ holds, as engine_address writes it.
unsigned long long address_of(const love::StrongRef<love::Object> &reference) {
  return std::bit_cast<std::uintptr_t>(reference.get());
}

// Calls +make+ and keeps what it returns in a word of this frame alone, which
// the collector reads as it reads any word on the stack, while the block runs.
// Rice passes the block as the last argument.
void keep_on_stack(Rice::Object given, Rice::Object given_block) {
  const Rice::Object make = std::move(given);
  const Rice::Object block = std::move(given_block);
  // volatile, so the word stays in this frame and not only in a register.
  const volatile VALUE word = Rice::detail::protect(rb_proc_call_with_block, make.value(), 0,
                                                    static_cast<const VALUE *>(nullptr), Qnil);
  Rice::detail::protect(rb_proc_call_with_block, block.value(), 0,
                        static_cast<const VALUE *>(nullptr), Qnil);
  static_cast<void>(word);
}

// Decodes +file_data+, a Lota::Native::FileData, as w_newImageData would,
// but with this bundle's copy of the engine, whose love.image module is
// never opened: ImageData's own constructor then raises LÖVE's error
// (vendor/love/src/modules/image/ImageData.cpp:115-116), which this
// bundle's handler translates as Lota::Native's does.
void decode_without_the_image_module(Rice::Object given) {
  const Rice::Object file_data = std::move(given);
  const love::StrongRef<love::image::ImageData> decoded(
      new love::image::ImageData(foreign<love::filesystem::FileData>(file_data, "FileData")),
      love::Acquire::NORETAIN);
}

#ifndef _WIN32
// Starting a process from rake test:native's Ruby. Ruby starts every
// process with fork (process.c, retry_fork_async_signal_safe). On macOS,
// ASan's fork handler locks every block of its stack store before the
// fork and unlocks them in the child from a pthread_atfork handler, which
// libSystem runs after its own child handlers (Libsystem init.c,
// libSystem_atfork_child). Those handlers allocate and free, and ASan
// stores the stack of each call. When a stack starts a new block, the
// child takes that block's lock, held in the name of a parent thread the
// child does not have, and libplatform kills the child before exec
// ("os_unfair_lock is corrupt"). posix_spawn runs none of this process's
// code in the child, so no fork handler runs.

// pid_t, named through getpid: macOS declares pid_t itself only in a
// private header, sys/_types/_pid_t.h.
using ProcessId = decltype(getpid());

// Throws when a posix_spawn function fails.
void check(int error, const char *call) {
  if (error != 0) {
    throw std::system_error(error, std::generic_category(), call);
  }
}

// A posix_spawn file-action list, destroyed with its scope.
class FileActions {
public:
  FileActions() {
    check(posix_spawn_file_actions_init(&actions_), "posix_spawn_file_actions_init");
  }
  FileActions(const FileActions &) = delete;
  FileActions(FileActions &&) = delete;
  FileActions &operator=(const FileActions &) = delete;
  FileActions &operator=(FileActions &&) = delete;
  ~FileActions() { posix_spawn_file_actions_destroy(&actions_); }

  posix_spawn_file_actions_t *get() { return &actions_; }

private:
  posix_spawn_file_actions_t actions_{};
};

// A posix_spawn attribute set, destroyed with its scope.
class Attributes {
public:
  Attributes() { check(posix_spawnattr_init(&attributes_), "posix_spawnattr_init"); }
  Attributes(const Attributes &) = delete;
  Attributes(Attributes &&) = delete;
  Attributes &operator=(const Attributes &) = delete;
  Attributes &operator=(Attributes &&) = delete;
  ~Attributes() { posix_spawnattr_destroy(&attributes_); }

  posix_spawnattr_t *get() { return &attributes_; }

private:
  posix_spawnattr_t attributes_{};
};

// Copies of strings and the null-terminated array of pointers to them that
// posix_spawn takes for arguments and environment.
class Words {
public:
  explicit Words(const std::vector<std::string> &words) : words_(words) {
    pointers_.reserve(words_.size() + 1);
    for (std::string &word : words_) {
      pointers_.push_back(word.data());
    }
    pointers_.push_back(nullptr);
  }
  Words(const Words &) = delete;
  Words(Words &&) = delete;
  Words &operator=(const Words &) = delete;
  Words &operator=(Words &&) = delete;
  ~Words() = default;

  char *const *get() { return pointers_.data(); }

private:
  std::vector<std::string> words_;
  std::vector<char *> pointers_;
};

// Starts command[0], found on this process's PATH, with arguments
// command[1..] and exactly +environment+ (NAME=value strings). Its
// standard input reads /dev/null, and its standard output and standard
// error both write to the descriptor +output+. Returns its process ID for
// Process.wait2.
ProcessId spawn(const std::vector<std::string> &command, NumberOnly<int> output,
                const std::vector<std::string> &environment) {
  if (command.empty()) {
    throw std::invalid_argument("spawn needs a command");
  }
  FileActions actions;
  check(posix_spawn_file_actions_addopen(actions.get(), STDIN_FILENO, "/dev/null", O_RDONLY, 0),
        "posix_spawn_file_actions_addopen");
  check(posix_spawn_file_actions_adddup2(actions.get(), output.value, STDOUT_FILENO),
        "posix_spawn_file_actions_adddup2");
  check(posix_spawn_file_actions_adddup2(actions.get(), output.value, STDERR_FILENO),
        "posix_spawn_file_actions_adddup2");
  Attributes attributes;
  // The child inherits only the three descriptors the actions above set,
  // not a pipe another thread is spawning with at the same moment: macOS
  // closes every other one with POSIX_SPAWN_CLOEXEC_DEFAULT, and glibc
  // (2.34 and newer) with a file action that closes every descriptor from
  // the first after standard error (posix_spawn_file_actions_addclosefrom_np).
#ifdef POSIX_SPAWN_CLOEXEC_DEFAULT
  check(posix_spawnattr_setflags(attributes.get(), POSIX_SPAWN_CLOEXEC_DEFAULT),
        "posix_spawnattr_setflags");
#else
  check(posix_spawn_file_actions_addclosefrom_np(actions.get(), STDERR_FILENO + 1),
        "posix_spawn_file_actions_addclosefrom_np");
#endif
  Words arguments(command);
  Words variables(environment);
  ProcessId pid = 0;
  check(posix_spawnp(&pid, command.front().c_str(), actions.get(), attributes.get(),
                     arguments.get(), variables.get()),
        command.front().c_str());
  return pid;
}
#endif

// Holds the key with SDL scancode +scancode+ down, or lets it up, in the
// keyboard state SDL keeps and love.keyboard.isDown reads
// (keyboard/sdl/Keyboard.cpp:56-72). SDL is one shared framework, so its
// state is the same for Lota::Native as for this bundle. A test cannot
// press a key, and SDL has no public way to set its state: a key event
// pushed into SDL's queue leaves the state alone, and one SDL reads from
// macOS counts only while the window has keyboard focus, which no test can
// promise. So this writes the state SDL_GetKeyboardState returns, which is
// SDL's own array (SDL 3.4.10, src/events/SDL_keyboard.c,
// SDL_GetKeyboardState), as the parity harness's Lua side does
// (test/parity/lua/conf.lua). The next key event SDL reads for that key
// sets it again.
void hold(NumberOnly<int> scancode, bool down) {
  int count = 0;
  const bool *state = SDL_GetKeyboardState(&count);
  if (scancode.value <= SDL_SCANCODE_UNKNOWN || scancode.value >= count) {
    throw std::out_of_range("no such scancode: " + std::to_string(scancode.value));
  }
  // NOLINTNEXTLINE(cppcoreguidelines-pro-type-const-cast)
  const std::span<bool> keys(const_cast<bool *>(state), static_cast<std::size_t>(count));
  *std::next(keys.begin(), scancode.value) = down;
}

// The scancode of the key that types the character +codepoint+ on this
// machine's keyboard layout, as love.keyboard.isDown finds the scancode of
// a key (keyboard/sdl/Keyboard.cpp:65).
int scancode(NumberOnly<int> codepoint) {
  return static_cast<int>(
      SDL_GetScancodeFromKey(static_cast<SDL_Keycode>(codepoint.value), nullptr));
}

// The bytes of +image_data+, a Lota::Native::ImageData, as LÖVE's
// Data:getString returns them (vendor/love/src/modules/data/wrap_Data.cpp:40-59),
// so the parity harness compares two frames in one comparison instead of
// pixel by pixel.
std::string image_data_bytes(Rice::Object given) {
  const Rice::Object image_data = std::move(given);
  const love::image::ImageData *image = foreign<love::image::ImageData>(image_data, "ImageData");
  return {static_cast<const char *>(image->getData()), image->getSize()};
}

// Events SDL reads from the system, pushed into SDL's queue instead, so
// that LÖVE's own Event::convert (vendor/love/src/modules/event/sdl/
// Event.cpp) turns each into the message a game would receive. A test
// cannot click, type into an input method, resize a window it does not
// own the screen for, or turn a display. SDL is one shared framework, so
// its queue is the same for Lota::Native as for this bundle.

// Pushes +event+, stamped with the time now, or throws SDL's error.
void push(SDL_Event &event) {
  event.common.timestamp = SDL_GetTicksNS();
  if (!SDL_PushEvent(&event)) {
    throw std::runtime_error(SDL_GetError());
  }
}

// A double click's second press of SDL mouse button +button+ (3 is the
// right button, which LÖVE numbers 2), at (10.5, 20.25) in the window.
void press_mouse(NumberOnly<int> button) {
  constexpr float x = 10.5F;
  constexpr float y = 20.25F;
  SDL_Event event{};
  event.button.type = SDL_EVENT_MOUSE_BUTTON_DOWN;
  event.button.button = static_cast<Uint8>(button.value);
  event.button.down = true;
  event.button.clicks = 2;
  event.button.x = x;
  event.button.y = y;
  push(event);
}

// SDL's event for mouse button +button+, numbered as LÖVE numbers it (1
// the left, 2 the right, 3 the middle), going down, when +down+ is true,
// or coming up, where SDL's mouse state says the pointer is, as macOS
// would report a single click to the window. LÖVE's Event::convert turns
// it into mousepressed or mousereleased, with SDL's button numbers turned
// back into LÖVE's (vendor/love/src/modules/event/sdl/Event.cpp:354-384).
// SDL keeps the buttons that are down to itself, so love.mouse.isDown does
// not see the press. The parity harness clicks with it, after moving the
// pointer with love.mouse.setPosition, which updates SDL's mouse state;
// its Lua side pushes the same event through LuaJIT's FFI
// (test/parity/lua/conf.lua).
void click_mouse(NumberOnly<int> button, bool down) {
  constexpr int right = 2;
  constexpr int middle = 3;
  Uint8 sdl_button = SDL_BUTTON_LEFT;
  if (button.value == right) {
    sdl_button = SDL_BUTTON_RIGHT;
  } else if (button.value == middle) {
    sdl_button = SDL_BUTTON_MIDDLE;
  } else {
    sdl_button = static_cast<Uint8>(button.value);
  }
  SDL_Event event{};
  event.button.type = down ? SDL_EVENT_MOUSE_BUTTON_DOWN : SDL_EVENT_MOUSE_BUTTON_UP;
  event.button.button = sdl_button;
  event.button.down = down;
  event.button.clicks = 1;
  SDL_GetMouseState(&event.button.x, &event.button.y);
  push(event);
}

// The id of the touch device the pushed finger events below name. SDL
// knows no such device, so SDL_GetTouchDeviceType answers
// SDL_TOUCH_DEVICE_INVALID for it (SDL 3.4.10, src/events/SDL_touch.c),
// which LÖVE reads as a touchscreen (touch/sdl/Touch.cpp, getDeviceType):
// the events stand for a finger on the glass of a phone or a tablet.
constexpr SDL_TouchID pushed_touch_device = 42;

// The first window, which a finger on a touchscreen lands in.
SDL_WindowID first_window_id() {
  int count = 0;
  const std::unique_ptr<SDL_Window *, void (*)(void *)> windows(SDL_GetWindows(&count), SDL_free);
  SDL_Window *window = (windows && count > 0) ? *windows : nullptr;
  return (window == nullptr) ? 0 : SDL_GetWindowID(window);
}

// The numbers in +values+, as floats, which Rice converts from Integers or
// Floats.
std::vector<float> floats(Rice::Array values) {
  const Rice::Array list = std::move(values);
  std::vector<float> numbers;
  for (const auto item : list) {
    numbers.push_back(ruby::read<NumberOnly<float>>(item));
  }
  return numbers;
}

// SDL's event for finger +finger+ on a touchscreen landing (+phase+
// "down"), moving ("motion"), lifting ("up"), or being cancelled by the
// system ("canceled"), with +values+ its x and y across the window, from 0
// to 1, how far it moved along each, and its pressure, as iOS would
// report it (SDL 3.4.10,
// src/video/uikit/SDL_uikitview.m). SDL's own touch code sends such an
// event from the system's (SDL_SendTouch, src/events/SDL_touch.c), which
// SDL does not export, so the event is pushed into SDL's queue, where
// LÖVE's Event::convert turns it into touchpressed, touchmoved, or
// touchreleased (vendor/love/src/modules/event/sdl/Event.cpp:394-441). A
// pushed event leaves out what SDL_SendTouch does beside it: the mouse
// events SDL makes of the first finger (push_touch_mouse stands for those)
// and SDL's own list of fingers, which LÖVE does not read.
void push_finger(const TextOnly &phase, NumberOnly<SDL_FingerID> finger,
                 std::vector<float> numbers) {
  const std::map<std::string, SDL_EventType> types{
      {"down", SDL_EVENT_FINGER_DOWN},
      {"motion", SDL_EVENT_FINGER_MOTION},
      {"up", SDL_EVENT_FINGER_UP},
      {"canceled", SDL_EVENT_FINGER_CANCELED},
  };
  SDL_Event event{};
  event.tfinger.type = types.at(phase);
  event.tfinger.touchID = pushed_touch_device;
  event.tfinger.fingerID = finger.value;
  event.tfinger.x = numbers.at(0);
  event.tfinger.y = numbers.at(1);
  event.tfinger.dx = numbers.at(2);
  event.tfinger.dy = numbers.at(3);
  event.tfinger.pressure = numbers.at(4);
  event.tfinger.windowID = first_window_id();
  push(event);
}

// The mouse events SDL makes of a finger landing (+down+ true) or lifting
// at +position+, its x and y in the window's coordinates, as SDL_SendTouch
// sends them
// for the first finger down while SDL_HINT_TOUCH_MOUSE_EVENTS is on, as it
// is unless a program turns it off (SDL 3.4.10, src/events/SDL_touch.c,
// SDL_SendTouch, and src/events/SDL_mouse.c, SDL_TouchMouseEventsChanged):
// the pointer moving there, then the left button, both from
// SDL_TOUCH_MOUSEID, which LÖVE passes on as istouch
// (vendor/love/src/modules/event/sdl/Event.cpp:330-384). A finger that
// lifts sends the button alone.
void push_touch_mouse(bool down, Rice::Array position) {
  const std::vector<float> point = floats(std::move(position));
  if (down) {
    SDL_Event motion{};
    motion.motion.type = SDL_EVENT_MOUSE_MOTION;
    motion.motion.which = SDL_TOUCH_MOUSEID;
    motion.motion.windowID = first_window_id();
    motion.motion.x = point.at(0);
    motion.motion.y = point.at(1);
    push(motion);
  }
  SDL_Event button{};
  button.button.type = down ? SDL_EVENT_MOUSE_BUTTON_DOWN : SDL_EVENT_MOUSE_BUTTON_UP;
  button.button.which = SDL_TOUCH_MOUSEID;
  button.button.windowID = first_window_id();
  button.button.button = SDL_BUTTON_LEFT;
  button.button.down = down;
  button.button.clicks = 1;
  button.button.x = point.at(0);
  button.button.y = point.at(1);
  push(button);
}

// SDL's event for the left mouse button going down or up at +position+,
// its x and y in the window's coordinates, from a real mouse (mouse 1), as
// macOS reports a click.
void push_mouse_click(bool down, Rice::Array position) {
  const std::vector<float> point = floats(std::move(position));
  SDL_Event button{};
  button.button.type = down ? SDL_EVENT_MOUSE_BUTTON_DOWN : SDL_EVENT_MOUSE_BUTTON_UP;
  button.button.which = 1;
  button.button.windowID = first_window_id();
  button.button.button = SDL_BUTTON_LEFT;
  button.button.down = down;
  button.button.clicks = 1;
  button.button.x = point.at(0);
  button.button.y = point.at(1);
  push(button);
}

// SDL's event for the file or folder at +path+ dropped on the window at
// (10.5, 20.25), as SDL's Cocoa delegate sends a file opened with the app
// (SDL 3.4.10, src/video/cocoa/SDL_cocoaevents.m, application:openFile:).
// SDL frees only the strings it made itself, so the path is kept until
// the next drop.
void push_drop(const TextOnly &path) {
  constexpr float drop_x = 10.5F;
  constexpr float drop_y = 20.25F;
  static std::string dropped;
  dropped = path;
  SDL_Event drop{};
  drop.drop.type = SDL_EVENT_DROP_FILE;
  drop.drop.windowID = first_window_id();
  drop.drop.x = drop_x;
  drop.drop.y = drop_y;
  drop.drop.data = dropped.c_str();
  push(drop);
}

// The ids of the touch devices SDL knows. SDL adds SDL_MOUSE_TOUCHID among
// them exactly while it turns mouse events into touches
// (SDL_HINT_MOUSE_TOUCH_EVENTS, SDL 3.4.10, src/events/SDL_mouse.c,
// SDL_MouseTouchEventsChanged), which it does by default on iOS and
// Android and not elsewhere; SDL_MOUSE_TOUCHID is (SDL_TouchID)-1, which
// Ruby receives as the largest Uint64.
Rice::Array touch_devices() {
  int count = 0;
  const std::unique_ptr<SDL_TouchID, void (*)(void *)> devices(SDL_GetTouchDevices(&count),
                                                               SDL_free);
  Rice::Array ids;
  const std::span<SDL_TouchID> listed(devices.get(), devices ? static_cast<std::size_t>(count) : 0);
  for (const SDL_TouchID id : listed) {
    ids.push(static_cast<std::uint64_t>(id), false);
  }
  return ids;
}

// The address of the first window SDL has, the one LÖVE opened, as an
// Integer, or 0 for none, for Lota::Window.pointer to be checked against.
std::uintptr_t window_address() {
  int count = 0;
  const std::unique_ptr<SDL_Window *, void (*)(void *)> windows(SDL_GetWindows(&count), SDL_free);
  SDL_Window *window = (windows && count > 0) ? *windows : nullptr;
  return std::bit_cast<std::uintptr_t>(window);
}

// The size of the first window in its own coordinates, which SDL reports
// a mouse's position in, as [width, height].
Rice::Array window_size() {
  int count = 0;
  const std::unique_ptr<SDL_Window *, void (*)(void *)> windows(SDL_GetWindows(&count), SDL_free);
  SDL_Window *window = (windows && count > 0) ? *windows : nullptr;
  int width = 0;
  int height = 0;
  if (window == nullptr || !SDL_GetWindowSize(window, &width, &height)) {
    throw std::runtime_error(SDL_GetError());
  }
  Rice::Array result;
  result.push(width, false);
  result.push(height, false);
  return result;
}

// Joysticks SDL makes in software (SDL_AttachVirtualJoystick, SDL 3.4.10,
// src/joystick/virtual/SDL_virtualjoystick.c), which SDL reports as it
// reports a device plugged in, so that LÖVE's own joystick module and
// Event::convert (vendor/love/src/modules/event/sdl/Event.cpp:618-757)
// meet them as they would a controller; no test machine has one. Each is
// opened here too, as SDL sets a virtual joystick's buttons, axes, and hats
// through an open handle, and reports the change at its next pump.
std::map<SDL_JoystickID, SDL_Joystick *> &virtual_joysticks() {
  static std::map<SDL_JoystickID, SDL_Joystick *> joysticks;
  return joysticks;
}

// Attaches a virtual joystick named +name+ and returns its instance id: a
// gamepad, with an Xbox controller's 15 buttons and 6 axes, which SDL maps
// as a gamepad (SDL_JOYSTICK_TYPE_GAMEPAD), when +gamepad+ is true, and
// otherwise a joystick SDL knows no mapping for, with 2 axes, 4 buttons,
// and a hat. Both have rumble motors that refuse every request, so that a
// test sees the answer SDL gives LÖVE (SDL_RumbleJoystick) passed on.
SDL_JoystickID attach_virtual_joystick(bool gamepad, const TextOnly &name) {
  constexpr Uint16 gamepad_buttons = 15;
  constexpr Uint16 gamepad_axes = 6;
  constexpr Uint16 joystick_buttons = 4;
  constexpr Uint16 joystick_axes = 2;
  SDL_VirtualJoystickDesc desc{};
  // SDL_INIT_INTERFACE, which zeroes the description, as desc{} has, and
  // sets its version to its size, in a do-while that clang-tidy refuses.
  desc.version = sizeof(desc);
  desc.type = gamepad ? SDL_JOYSTICK_TYPE_GAMEPAD : SDL_JOYSTICK_TYPE_UNKNOWN;
  desc.naxes = gamepad ? gamepad_axes : joystick_axes;
  desc.nbuttons = gamepad ? gamepad_buttons : joystick_buttons;
  desc.nhats = gamepad ? 0 : 1;
  desc.name = name.c_str();
  desc.Rumble = [](void * /*userdata*/, Uint16 /*low*/, Uint16 /*high*/) { return false; };
  const SDL_JoystickID id = SDL_AttachVirtualJoystick(&desc);
  if (id == 0) {
    throw std::runtime_error(SDL_GetError());
  }
  SDL_Joystick *joystick = SDL_OpenJoystick(id);
  if (joystick == nullptr) {
    throw std::runtime_error(SDL_GetError());
  }
  virtual_joysticks()[id] = joystick;
  return id;
}

// The open handle of the virtual joystick +id+, or std::out_of_range.
SDL_Joystick *virtual_joystick(SDL_JoystickID id) { return virtual_joysticks().at(id); }

// Unplugs the virtual joystick +id+.
void detach_virtual_joystick(NumberOnly<SDL_JoystickID> id) {
  SDL_CloseJoystick(virtual_joystick(id.value));
  virtual_joysticks().erase(id.value);
  if (!SDL_DetachVirtualJoystick(id.value)) {
    throw std::runtime_error(SDL_GetError());
  }
}

// Holds button +button+ of the virtual joystick +id+, counting from 0,
// down or lets it up.
void set_virtual_button(NumberOnly<SDL_JoystickID> id, NumberOnly<int> button, bool down) {
  if (!SDL_SetJoystickVirtualButton(virtual_joystick(id.value), button.value, down)) {
    throw std::runtime_error(SDL_GetError());
  }
}

// Moves axis +axis+ of the virtual joystick +id+, counting from 0, to
// +value+, from -32768 to 32767.
void set_virtual_axis(NumberOnly<SDL_JoystickID> id, NumberOnly<int> axis, NumberOnly<int> value) {
  if (!SDL_SetJoystickVirtualAxis(virtual_joystick(id.value), axis.value,
                                  static_cast<Sint16>(value.value))) {
    throw std::runtime_error(SDL_GetError());
  }
}

// Points hat +hat+ of the virtual joystick +id+, counting from 0, at
// +value+, SDL's SDL_HAT_ bits (1 is up).
void set_virtual_hat(NumberOnly<SDL_JoystickID> id, NumberOnly<int> hat, NumberOnly<int> value) {
  if (!SDL_SetJoystickVirtualHat(virtual_joystick(id.value), hat.value,
                                 static_cast<Uint8>(value.value))) {
    throw std::runtime_error(SDL_GetError());
  }
}

// An input method editing the text "lota", with the cursor after its first
// character and no selection (-1, as SDL marks a length it does not set).
// The text is a literal, which outlives the event, as SDL needs of a
// string it did not allocate.
void edit_text() {
  SDL_Event event{};
  event.edit.type = SDL_EVENT_TEXT_EDITING;
  event.edit.text = "lota";
  event.edit.start = 1;
  event.edit.length = -1;
  push(event);
}

// SDL's key event for the key with scancode +scancode+ going down, when
// +down+ is true, or coming up, as macOS would report it to a window with
// keyboard focus. LÖVE's Event::convert reads only the event's key and
// scancode (vendor/love/src/modules/event/sdl/Event.cpp:284-317); the key
// is the one SDL itself would put in the event (SDL_SendKeyboardKey calls
// SDL_GetKeyFromScancode with key_event true), so that the key name LÖVE
// gives follows this machine's layout, as a real press's would. Pushing
// the event bypasses keyboard focus, which SDL checks only for events it
// reads from the system, so the parity harness's presses reach a window
// the player is not looking at; the harness's Lua side pushes the same
// event through LuaJIT's FFI (test/parity/lua/conf.lua).
void press_key(NumberOnly<int> scancode, bool down) {
  SDL_Event event{};
  event.key.type = down ? SDL_EVENT_KEY_DOWN : SDL_EVENT_KEY_UP;
  event.key.scancode = static_cast<SDL_Scancode>(scancode.value);
  event.key.key = SDL_GetKeyFromScancode(event.key.scancode, SDL_KMOD_NONE, true);
  event.key.down = down;
  push(event);
}

#ifdef _WIN32
// Makes the program's first window the foreground one, holding keyboard
// focus (lota::native_test::activate, dialogs_windows.cpp), and says
// whether it does. This bundle's SDL is not Lota's on Windows, so it
// pumps nothing: Windows sends WM_SETFOCUS to the window's own procedure,
// Lota's SDL's, on this thread, as it gives the window focus, so Lota's
// SDL has heard by the time this returns.
bool focus_window() {
  lota::native_test::activate();
  return lota::native_test::has_focus();
}

// Undoes focus_window, and says whether the window lost focus, which
// Lota's SDL hears of as it hears of the focus (WM_KILLFOCUS).
bool unfocus_window() {
  lota::native_test::give_up_focus();
  return !lota::native_test::has_focus();
}
#else
// Makes this program active, with its first window holding keyboard
// focus (lota::native_test::activate, dialogs.mm), and pumps SDL's events,
// leaving them queued, until SDL hears that the window has focus, for up
// to a second. Each try also has SDL ask the system again whether the
// window can be seen (lota::native_test::reread_occlusion). Whether it
// has focus.
bool focus_window() {
  lota::native_test::activate();
  constexpr int tries = 100;
  constexpr Uint32 wait = 10;
  for (int i = 0; i < tries; ++i) {
    SDL_PumpEvents();
    lota::native_test::reread_occlusion();
    int count = 0;
    const std::unique_ptr<SDL_Window *, void (*)(void *)> windows(SDL_GetWindows(&count), SDL_free);
    SDL_Window *window = (windows && count > 0) ? *windows : nullptr;
    if (window != nullptr && (SDL_GetWindowFlags(window) & SDL_WINDOW_INPUT_FOCUS) != 0) {
      return true;
    }
    SDL_Delay(wait);
  }
  return false;
}

// Undoes focus_window: gives keyboard focus back to the program that had
// it (lota::native_test::give_up_focus, dialogs.mm), shows the window
// again, and pumps SDL's
// events, leaving them queued, until SDL hears that the window lost focus,
// for up to a second. SDL lets go of every key held down when its window
// loses focus (SDL 3.4.10, src/events/SDL_keyboard.c, SDL_SetKeyboardFocus
// and SDL_ResetKeyboard), so a window left with focus would let go of a
// key a later test holds whenever the person at the computer clicks
// elsewhere. Whether the window lost focus.
bool unfocus_window() {
  lota::native_test::give_up_focus();
  constexpr int tries = 100;
  constexpr Uint32 wait = 10;
  bool lost = false;
  for (int i = 0; i < tries && !lost; ++i) {
    SDL_PumpEvents();
    int count = 0;
    const std::unique_ptr<SDL_Window *, void (*)(void *)> windows(SDL_GetWindows(&count), SDL_free);
    SDL_Window *window = (windows && count > 0) ? *windows : nullptr;
    lost = window == nullptr || (SDL_GetWindowFlags(window) & SDL_WINDOW_INPUT_FOCUS) == 0;
    if (!lost) {
      SDL_Delay(wait);
    }
  }
  // A program that stops being a regular one has its windows ordered out,
  // which SDL reports as hiding the first window a moment later, so the
  // window is shown again, which SDL_WINDOW_ACTIVATE_WHEN_SHOWN
  // (test/test_helper.rb) keeps from activating the program. A window that
  // is never hidden is left as it is.
  constexpr int hide_tries = 30;
  for (int i = 0; i < hide_tries; ++i) {
    SDL_PumpEvents();
    int count = 0;
    const std::unique_ptr<SDL_Window *, void (*)(void *)> windows(SDL_GetWindows(&count), SDL_free);
    SDL_Window *window = (windows && count > 0) ? *windows : nullptr;
    if (window != nullptr && (SDL_GetWindowFlags(window) & SDL_WINDOW_HIDDEN) != 0) {
      SDL_ShowWindow(window);
      SDL_PumpEvents();
      break;
    }
    SDL_Delay(wait);
  }
  return lost;
}
#endif

// The system redrawing the window during a live resize: SDL's window
// exposed event with its first datum 1, which LÖVE's event watch
// (event/sdl/Event.cpp:100-103) answers with the event module's modal
// draw, calling the callback a game set with love.event.setModalDrawCallback,
// but only from the thread that pumps events and only while a pump is
// under way. A test cannot resize a window by hand, and SDL runs a function
// another thread asks of its main thread from inside its next pump
// (SDL_RunOnMainThread, SDL 3.4.10, src/events/SDL_events.c,
// SDL_RunMainThreadCallbacks), so a thread asks that, and the event goes
// into SDL's queue from inside Lota::Event.pump, as the system's would.
// The callback runs during that pump; its results, or its error, are the
// pump's to pass on (Event::pump, event/sdl/Event.cpp:158-182).
void push_live_resize_expose(void * /*userdata*/) {
  int count = 0;
  const std::unique_ptr<SDL_Window *, void (*)(void *)> windows(SDL_GetWindows(&count), SDL_free);
  SDL_Window *window = (windows && count > 0) ? *windows : nullptr;
  SDL_Event event{};
  event.window.type = SDL_EVENT_WINDOW_EXPOSED;
  event.window.windowID = (window == nullptr) ? 0 : SDL_GetWindowID(window);
  event.window.data1 = 1;
  push(event);
}

// Queues the live resize's redraw for the next pump, and returns once it
// is queued.
void request_modal_draw() {
  bool queued = false;
  std::thread([&queued] {
    queued = SDL_RunOnMainThread(&push_live_resize_expose, nullptr, false);
  }).join();
  if (!queued) {
    throw std::runtime_error(SDL_GetError());
  }
}

// The area SDL keeps for text input in the first window, where the system
// places its candidate window, as [x, y, w, h] in the window's
// coordinates. Keyboard::setTextInput's form with a rectangle sets it
// (keyboard/sdl/Keyboard.cpp:147-165) with SDL_SetTextInputArea, which
// stores it whether or not the system shows anything there, and nothing
// in Lota or LÖVE reads it back.
Rice::Array text_input_area() {
  int count = 0;
  const std::unique_ptr<SDL_Window *, void (*)(void *)> windows(SDL_GetWindows(&count), SDL_free);
  SDL_Window *window = (windows && count > 0) ? *windows : nullptr;
  SDL_Rect area{};
  int cursor = 0;
  if (window == nullptr || !SDL_GetTextInputArea(window, &area, &cursor)) {
    throw std::runtime_error(SDL_GetError());
  }
  Rice::Array result;
  for (const int value : {area.x, area.y, area.w, area.h}) {
    result.push(value, false);
  }
  return result;
}

// The first window's size in pixels changing to the size it already has,
// so that LÖVE's handler (Event::convertWindowEvent) reads the window's
// real size and nothing changes.
void resize_window() {
  int count = 0;
  // SDL_GetWindows allocates the list, which SDL_free releases.
  const std::unique_ptr<SDL_Window *, void (*)(void *)> windows(SDL_GetWindows(&count), SDL_free);
  SDL_Window *window = (windows && count > 0) ? *windows : nullptr;
  if (window == nullptr) {
    throw std::runtime_error("no window is open");
  }
  SDL_Event event{};
  event.window.type = SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED;
  event.window.windowID = SDL_GetWindowID(window);
  SDL_GetWindowSizeInPixels(window, &event.window.data1, &event.window.data2);
  push(event);
}

// The primary display turning to landscape.
void rotate_display() {
  SDL_Event event{};
  event.display.type = SDL_EVENT_DISPLAY_ORIENTATION;
  event.display.displayID = SDL_GetPrimaryDisplay();
  event.display.data1 = SDL_ORIENTATION_LANDSCAPE;
  push(event);
}

// SDL's message for the last request it refused on this thread, or ""
// once SDL_ClearError has run. SDL_GL_SetSwapInterval refuses on a
// driver that cannot wait for the display (SDL 3.4.10,
// src/video/x11/SDL_x11opengl.c, X11_GL_SetSwapInterval), which LÖVE's
// Window::setVSync does not check (src/modules/window/sdl/Window.cpp,
// lines 1097-1111), so the message is the one sign that the request
// reached the driver.
std::string sdl_error() { return SDL_GetError(); }

void clear_sdl_error() { SDL_ClearError(); }

// The swap interval SDL answers for the current OpenGL context, which is
// what LÖVE's Window::getVSync answers with one (Window.cpp, lines
// 1131-1138), or 0 without one, as SDL_GL_GetSwapInterval leaves it.
int swap_interval() {
  int interval = 0;
  return SDL_GL_GetSwapInterval(&interval) ? interval : 0;
}

// Mixes +dt+ seconds of game time on the parity harness's loopback device
// into the file +path+ (lota_loopback_render, loopback.cpp), as the
// harness's Lua side does through LuaJIT's FFI (test/parity/lua/conf.lua).
// How many sample frames it mixed; raises when the device is not loaded
// into this process, or has not been opened or cannot write its file.
long render_loopback(const TextOnly &path, NumberOnly<double> dt) {
  if (lota_loopback_render == nullptr) {
    throw std::runtime_error(
        "liblota_loopback is not loaded (DYLD_INSERT_LIBRARIES or LD_PRELOAD)");
  }
  const long count = lota_loopback_render(path.c_str(), dt.value);
  if (count < 0) {
    throw std::runtime_error("the loopback device is not open, or cannot write its file");
  }
  return count;
}

#ifdef __APPLE__
// Counts and reports a Metal command buffer that ended with the status
// +status+ and, unless +code+ is 0, an error of Metal's domain with that
// code, as the parity harness's Metal watch does for one it saw end
// (lota_metal_watch_check, metal_watch.mm), after a wait for it when
// +waited+. Raises when the watch is not loaded into this process.
void check_metal_command_buffer(bool waited, NumberOnly<unsigned long> status,
                                NumberOnly<long> code) {
  if (lota_metal_watch_check == nullptr) {
    throw std::runtime_error("liblota_metal_watch is not loaded (DYLD_INSERT_LIBRARIES)");
  }
  lota_metal_watch_check(waited ? 1 : 0, status.value, code.value);
}

// Makes Metal's default device, as LÖVE's Metal graphics does
// (vendor/love/src/modules/graphics/metal/Graphics.mm:311-327), and
// releases it. Raises where Metal is not loaded.
void create_metal_device() {
  if (MTLCreateSystemDefaultDevice == nullptr) {
    throw std::runtime_error("Metal is not loaded");
  }
  const CFTypeRef device = MTLCreateSystemDefaultDevice();
  if (device != nullptr) {
    CFRelease(device);
  }
}

// Has the process make Metal's default device again as it exits, from a
// handler std::atexit runs after every exit-time destructor and handler
// registered after this call, as a framework's own exit-time code may.
void create_metal_device_at_exit() {
  if (MTLCreateSystemDefaultDevice == nullptr) {
    throw std::runtime_error("Metal is not loaded");
  }
  if (std::atexit([] {
        const CFTypeRef device = MTLCreateSystemDefaultDevice();
        if (device != nullptr) {
          CFRelease(device);
        }
      }) != 0) {
    throw std::runtime_error("std::atexit could not register the handler");
  }
}
#endif

// Takes the arguments Lota::Native::Graphics.rectangle takes, converted by
// Rice the same way, and does nothing with them, so rake bench can time a
// call from Ruby into C++ apart from LÖVE's own drawing
// (tasks/bench.rb).
void noop_rectangle(const TextOnly & /*mode*/, NumberOnly<double> /*x*/, NumberOnly<double> /*y*/,
                    NumberOnly<double> /*width*/, NumberOnly<double> /*height*/) {}

// lota::native::place_on_displays (native/global_position.hpp), the
// arithmetic of Lota::Mouse.global_position, for the point at +globalx+
// and +globaly+ on displays laid out as +bounds+ says, four Integers for
// each (x, y, width, height), so a test can lay out displays the computer
// it runs on has not got. Returns the point's place and the display's
// index, counting from 0, as the arithmetic does.
Rice::Array place_on_displays(NumberOnly<float> globalx, NumberOnly<float> globaly,
                              Rice::Array bounds) {
  const Rice::Array list = std::move(bounds);
  std::vector<int> numbers;
  numbers.reserve(list.size());
  for (const auto item : list) {
    numbers.push_back(ruby::read<NumberOnly<int>>(item));
  }
  if (numbers.size() % 4 != 0) {
    throw std::invalid_argument("each display needs an x, a y, a width, and a height");
  }
  std::vector<SDL_Rect> rects;
  for (auto number = numbers.begin(); number != numbers.end(); number = std::next(number, 4)) {
    rects.push_back({
        .x = *number,
        .y = *std::next(number, 1),
        .w = *std::next(number, 2),
        .h = *std::next(number, 3),
    });
  }
  const lota::native::DisplayPlace place = lota::native::place_on_displays(
      globalx.value, globaly.value, std::span<const SDL_Rect>(rects));
  Rice::Array result;
  result.push(place.x, false);
  result.push(place.y, false);
  result.push(place.displayindex, false);
  return result;
}

// Deliberate bugs, for the sanitizer tests alone.

// Frees the held Counted, then reads it.
int use_after_free() {
  const Counted *counted = held_counted();
  held().set(nullptr);
  return counted->marker();
}

// What each type of parameter makes of a Ruby value (native/arguments.hpp).
double read_number(NumberOrText<double> number) { return number.value; }
int read_whole_number(NumberOrText<int> number) { return number.value; }
double read_only_a_number(NumberOnly<double> number) { return number.value; }
std::string read_text(const TextOrNumber &text) { return text; }
std::string read_only_text(const TextOnly &text) { return text; }

// What a binding's call was given, read once two threads' calls have both
// converted their arguments: the first to arrive waits, without its GVL, for
// the second.
std::string read_with_another_call(const TextOrNumber &text,
                                   const std::optional<TextOrNumber> &other) {
  static std::barrier<> both(2);
  auto wait = [] { both.arrive_and_wait(); };
  ruby::without_gvl(wait);
  return text + " " + other.value_or(TextOrNumber("nothing"));
}

// Defines a binding whose default is a double where its parameter is a
// NumberOrText<double>.
void define_a_wrong_default() {
  Methods(Rice::define_module("LotaNativeTest"))
      .function("wrong_default", &read_number, Rice::Arg("number") = 1.0);
}

// INT_MAX + 1 overflows.
int add_one(NumberOnly<int> number) { return number.value + 1; }

// Writes past the end of a local array of four ints, at +index+, which the
// sanitizer tests make 4. The pointer is volatile, so the compiler cannot
// see which object it points into, and leaves the write for ASan to check
// rather than UBSan's object-size check.
int stack_overflow(NumberOnly<int> index) {
  std::array<int, 4> numbers{};
  int *volatile element = numbers.data();
  *std::next(element, index.value) = 1;
  return numbers.front();
}

// Writes past the end of a heap array of four ints, at +index+.
int heap_overflow(NumberOnly<int> index) {
  std::vector<int> numbers(4);
  int *volatile element = numbers.data();
  *std::next(element, index.value) = 1;
  return numbers.front();
}

// Allocates an int and forgets it, so LeakSanitizer finds it unreachable
// at exit.
void forget_a_block() {
  static std::atomic<int *> forgotten{nullptr};
  forgotten.store(std::make_unique<int>(0).release());
  forgotten.store(nullptr);
}

// The collector's time by the wall clock, which rake bench reads
// (tasks/bench/lota/main.rb, test/parity/probe.rb). GC.total_time adds up
// the collecting thread's CPU time, or where the system has no clock for
// it, the process's, which on Windows is GetProcessTimes' user time
// (Ruby's gc/default/default.c, current_thread_time and
// current_process_time). Windows advances that only at its clock's tick,
// every 15.6 ms by default, so a collection shorter than a tick mostly
// reads as none there. This clock adds up std::chrono::steady_clock's
// nanoseconds from each RUBY_INTERNAL_EVENT_GC_ENTER to the GC_EXIT after
// it, which Ruby raises around each step of a collection, marking and
// sweeping alike (gc_enter and gc_exit). The hook runs inside the
// collector, so it allocates nothing and calls nothing of Ruby's.
struct GcClock {
  std::chrono::steady_clock::time_point entered;
  std::uint64_t nanoseconds = 0;
  VALUE tracepoint = Qnil;
};

GcClock &gc_clock() {
  static GcClock clock;
  return clock;
}

void gc_clock_event(VALUE tracepoint, void * /*data*/) {
  GcClock &clock = gc_clock();
  const auto now = std::chrono::steady_clock::now();
  if (rb_tracearg_event_flag(rb_tracearg_from_tracepoint(tracepoint)) ==
      RUBY_INTERNAL_EVENT_GC_ENTER) {
    clock.entered = now;
    return;
  }
  clock.nanoseconds += static_cast<std::uint64_t>(
      std::chrono::duration_cast<std::chrono::nanoseconds>(now - clock.entered).count());
}

// The nanoseconds the collector has run since the clock started, which
// the first call starts, and so answers 0.
std::uint64_t gc_wall_time() {
  GcClock &clock = gc_clock();
  if (NIL_P(clock.tracepoint)) {
    clock.tracepoint = rb_tracepoint_new(
        Qnil, RUBY_INTERNAL_EVENT_GC_ENTER | RUBY_INTERNAL_EVENT_GC_EXIT, gc_clock_event, nullptr);
    rb_gc_register_address(&clock.tracepoint);
    rb_tracepoint_enable(clock.tracepoint);
  }
  return clock.nanoseconds;
}

constexpr bool sanitized() {
#ifdef LOTA_SANITIZE
  return true;
#else
  return false;
#endif
}

} // namespace

extern "C" __attribute__((visibility("default"))) void Init_lota_native_test() {
  lota::native::install_error_translation();
  lota::native_test::report_crashes();
#if defined(__APPLE__) || defined(_WIN32)
  lota::native_test::refuse_dialogs();
#endif
  // A new wrapper for each object this bundle wraps, which the memory
  // tests count, and none of Rice's registry, whose entries outlive the
  // wrappers the collector found dead (lota::native::WrapperIdentities,
  // native/binding.hpp); Rice keeps the objects it adopts there by default.
  Rice::detail::Registries::instance.instances.mode = Rice::detail::InstanceRegistry::Mode::Off;
  const Rice::Module test = Rice::define_module("LotaNativeTest");

  Methods(Rice::define_class_under<Confined>(test, "Confined"))
      .constructor(Rice::Constructor<Confined>())
      .method("generation", &Confined::made_in)
      .function("off_main_thread_destructions",
                [] { return off_main_thread_destructions().load(); })
      .function("drain_release_queue",
                [] { return lota::native::ReleaseQueue::instance().drain(); })
      .function("queued_releases", [] { return lota::native::ReleaseQueue::instance().size(); });

  Methods(Rice::define_class_under<Counted>(test, "Counted"))
      .constructor(Rice::Constructor<Counted>())
      .method("reference_count", &Counted::getReferenceCount)
      .method("generation", &Counted::made_in)
      .function("constructions", [] { return constructions().load(); })
      .function("destructions", [] { return destructions().load(); })
      .function("begin_generation", &begin_generation);

  Methods(test).function("noop_rectangle", &noop_rectangle, Rice::Arg("mode"), Rice::Arg("x"),
                         Rice::Arg("y"), Rice::Arg("width"), Rice::Arg("height"));

  Methods(test)
      .function(
          "hold", [](Counted *counted) { held().set(counted); }, Rice::Arg("counted"))
      .function(
          "hold_random_generator",
          [](Rice::Object given) {
            const Rice::Object generator = std::move(given);
            held().set(foreign<RandomGenerator>(generator, "RandomGenerator"));
          },
          Rice::Arg("generator"))
      .function("observe_texture", observer<love::graphics::Texture>("Texture"),
                Rice::Arg("texture"))
      .function("observe_font", observer<love::graphics::Font>("Graphics::Font"), Rice::Arg("font"))
      .function("observe_text_batch", observer<love::graphics::TextBatch>("TextBatch"),
                Rice::Arg("text_batch"))
      .function("observe_mesh", observer<love::graphics::Mesh>("Mesh"), Rice::Arg("mesh"))
      .function("observe_image_data", observer<love::image::ImageData>("ImageData"),
                Rice::Arg("image_data"))
      .function("observe_file_data", observer<love::filesystem::FileData>("FileData"),
                Rice::Arg("file_data"))
      .function("observed_reference_counts",
                [] {
                  const std::vector<int> counts = observed_reference_counts();
                  Rice::Array array;
                  for (const int count : counts) {
                    array.push(count, false);
                  }
                  return array;
                })
      .function("decode_without_the_image_module", &decode_without_the_image_module,
                Rice::Arg("file_data"))
      .function(
          "translate_love_names",
          [](const TextOnly &message) { return lota::native::translate_love_names(message); },
          Rice::Arg("message"))
      // How LuaJIT's %p writes +address+ (lota::native::luajit::pointer).
      .function(
          "luajit_pointer",
          [](NumberOnly<unsigned long long> address) {
            return lota::native::luajit::pointer(
                std::bit_cast<const void *>(static_cast<std::uintptr_t>(address.value)));
          },
          Rice::Arg("address"))
      // The address of the engine object a Lota::Native object wraps, as
      // LÖVE's Proxy holds it, or 0 once released.
      .function(
          "engine_address",
          [](Rice::Object given) -> unsigned long long {
            const Rice::Object native = std::move(given);
            // Lota::Native's engine types are another bundle's, which
            // EngineWrapper::of does not know.
            const auto *wrapper =
                dynamic_cast<lota::native::EngineWrapper *>(Rice::detail::getWrapper(native));
            return wrapper == nullptr ? 0 : std::bit_cast<std::uintptr_t>(wrapper->object());
          },
          Rice::Arg("native"))
      // The key Lota::Native's wrapper identity map files the engine
      // object at +address+ under (lota::native::WrapperIdentities::key),
      // which reads only the address.
      .function(
          "identity_key",
          [](NumberOnly<unsigned long long> address) {
            return lota::native::WrapperIdentities::key(
                std::bit_cast<love::Object *>(static_cast<std::uintptr_t>(address.value)));
          },
          Rice::Arg("address"))
      .function("forget_observed", [] { observed().clear(); })
      .function("observed_addresses",
                [] {
                  Rice::Array addresses;
                  for (const auto &reference : observed()) {
                    addresses.push(address_of(reference), false);
                  }
                  return addresses;
                })
      .function("held_address", [] { return address_of(held()); })
      .function("keep_on_stack", &keep_on_stack, Rice::Arg("make"), Rice::Arg("block"))
      .function("drop", [] { held().set(nullptr); })
      .function("held_reference_count", &held_reference_count)
      // A pointer C++ keeps: Ruby retains it.
      .function("held", &held_counted)
      // A reference C++ keeps: Ruby retains it too.
      .function("held_reference", []() -> Counted & { return *held_counted(); })
      // A bug: claims the held Counted's reference without being given one,
      // so collecting the wrapper releases a reference C++ still counts on.
      .function("mistakenly_adopted", &held_counted, Rice::Return().takeOwnership())
      .function("use_after_free", &use_after_free)
      .function("add_one", &add_one, Rice::Arg("number"))
      .function("read_number", &read_number, Rice::Arg("number"))
      .function("read_whole_number", &read_whole_number, Rice::Arg("number"))
      .function("read_only_a_number", &read_only_a_number, Rice::Arg("number"))
      .function("read_text", &read_text, Rice::Arg("text"))
      .function("read_only_text", &read_only_text, Rice::Arg("text"))
      .function("define_a_wrong_default", &define_a_wrong_default)
      .function("forget_a_block", &forget_a_block)
      .function("sanitized?", &sanitized)
      .function("gc_wall_time", &gc_wall_time)
      .function("crash_on_a_thread", &lota::native_test::crash_on_a_thread)
      .function("hold", &hold, Rice::Arg("scancode"), Rice::Arg("down"))
      .function("scancode", &scancode, Rice::Arg("codepoint"))
      .function("press_mouse", &press_mouse, Rice::Arg("button"))
      .function("press_key", &press_key, Rice::Arg("scancode"), Rice::Arg("down"))
      .function("push_finger", &push_finger, Rice::Arg("phase"), Rice::Arg("finger"),
                Rice::Arg("values"))
      .function("push_touch_mouse", &push_touch_mouse, Rice::Arg("down"), Rice::Arg("position"))
      .function("push_mouse_click", &push_mouse_click, Rice::Arg("down"), Rice::Arg("position"))
      .function("push_drop", &push_drop, Rice::Arg("path"))
      .function("touch_devices", &touch_devices)
      .function("attach_virtual_joystick", &attach_virtual_joystick, Rice::Arg("gamepad"),
                Rice::Arg("name"))
      .function("detach_virtual_joystick", &detach_virtual_joystick, Rice::Arg("id"))
      .function("set_virtual_button", &set_virtual_button, Rice::Arg("id"), Rice::Arg("button"),
                Rice::Arg("down"))
      .function("set_virtual_axis", &set_virtual_axis, Rice::Arg("id"), Rice::Arg("axis"),
                Rice::Arg("value"))
      .function("set_virtual_hat", &set_virtual_hat, Rice::Arg("id"), Rice::Arg("hat"),
                Rice::Arg("value"))
      .function("window_size", &window_size)
      .function("window_address", &window_address)
      .function("click_mouse", &click_mouse, Rice::Arg("button"), Rice::Arg("down"))
      .function("render_loopback", &render_loopback, Rice::Arg("path"), Rice::Arg("dt"))
#ifdef __APPLE__
      .function("check_metal_command_buffer", &check_metal_command_buffer, Rice::Arg("waited"),
                Rice::Arg("status"), Rice::Arg("code"))
      .function("create_metal_device", &create_metal_device)
      .function("create_metal_device_at_exit", &create_metal_device_at_exit)
#endif
      .function("press_return_on_dialogs", &lota::native_test::press_return_on_dialogs)
      .function("dialogs_answered", &lota::native_test::dialogs_answered)
#if defined(__APPLE__) || defined(_WIN32)
      .function("refusing_dialogs?", &lota::native_test::refusing_dialogs)
#endif
      .function("focus_window", &focus_window)
      .function("unfocus_window", &unfocus_window)
      .function("stay_in_background", &lota::native_test::stay_in_background)
      .function("window_state", &lota::native_test::window_state)
      .function("ignore_mouse_events", &lota::native_test::ignore_mouse_events, Rice::Arg("ignore"))
      .function("edit_text", &edit_text)
      .function("resize_window", &resize_window)
      .function("request_modal_draw", &request_modal_draw)
      .function("rotate_display", &rotate_display)
      .function("sdl_error", &sdl_error)
      .function("clear_sdl_error", &clear_sdl_error)
      .function("swap_interval", &swap_interval)
      .function("text_input_area", &text_input_area)
      .function("image_data_bytes", &image_data_bytes, Rice::Arg("image_data"));
  // Windows has no fork, and Ruby starts a process there with
  // CreateProcess, so the tests start theirs with Process.spawn
  // (NativeHelper.spawn).
#ifndef _WIN32
  Methods(test).function("spawn", &spawn, Rice::Arg("command"), Rice::Arg("output"),
                         Rice::Arg("environment"));
#endif
  Methods(test).function("place_on_displays", &place_on_displays, Rice::Arg("globalx"),
                         Rice::Arg("globaly"), Rice::Arg("bounds"));

  // These run in a Ractor other than the main one too, so they are defined
  // safe for every Ractor, and last, so that only they are: the overflows,
  // since the sanitized Ruby runs such a Ractor's threads 1:1
  // (tasks/sanitized_build.rb, ONE_TO_ONE), and a call that waits for
  // another.
  {
    const lota::native::RactorSafety safety(true);
    Methods(test)
        .function("stack_overflow", &stack_overflow, Rice::Arg("index"))
        .function("heap_overflow", &heap_overflow, Rice::Arg("index"))
        .function("read_with_another_call", &read_with_another_call, Rice::Arg("text"),
                  Rice::Arg("other") = std::optional<TextOrNumber>());
  }

  // Its functions stay found after a test compacts the heap, as
  // Lota::Native's do (Init_native).
  lota::native::pin_singleton_classes(test);
}
