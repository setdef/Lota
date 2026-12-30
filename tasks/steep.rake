# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

namespace :steep do
  desc "Run Steep type checker"
  task :check do
    sh "bundle exec steep check"
  end
end

namespace :rbs do
  desc "Check every signature has an implementation and every public method a signature"
  task parity: %w[compile rbs:parity:built]

  # The same, for rake push_check, which has built the extension.
  task "parity:built" do
    # sig/fiddle.rbs declares what Lota uses of Fiddle, which lib/ requires
    # only where a game asks for a pointer, so it is required here.
    ruby "-rfiddle", File.expand_path("rbs_parity.rb", __dir__), *%w[--sig sig --lib lib --native Lota::Native]
  end
end

desc "Run Steep type checker"
task steep: %w[steep:check]

desc "Run RBS linting (signature and implementation parity)"
task "lint:rbs" => "rbs:parity"
