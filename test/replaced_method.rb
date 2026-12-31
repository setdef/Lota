# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Puts another method in place of an object's, for a test of what Lota does
# with an answer that the computer running the test can't give, such as a
# battery's charge, or of a call that would take minutes.
module ReplacedMethod
  # Runs the block while +owner+, such as an engine module, answers its method +name+ with
  # +answer+. The bindings prepend modules to some of the engine's, so the
  # answer comes from one in front of those, which is empty afterward.
  def replacing(owner, name, answer)
    replacement = Module.new { define_method(name, &answer) }
    owner.singleton_class.prepend(replacement)
    yield
  ensure
    replacement.remove_method(name)
  end
end
