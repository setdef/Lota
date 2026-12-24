# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "gate"

# The gate, bundle exec rake, in two parts. The first, run in order in this
# process, fetches what vendor/sources lacks (rake sources:fetch, which
# downloads nothing once a checkout on this computer has fetched it),
# changes files (RuboCop's autocorrection), and builds what the checks
# load. The checks (tasks/gate.rb) then run in lanes: the checks in
# one lane share something only one can use at a time, so run one after
# another, and the lanes run at the same time.
#
# Every check reads the build and writes only its own files: each test
# process has a home and an audio file of its own (test/test_home.rb), and
# its windows stay in the background. The tests that take keyboard focus or
# move the pointer (Lövetest's mouse tests, and the game package:install
# runs in front) hold the desktop input lock (the desktop_input_lock gem), so
# they wait for each other.
# test:ruby and test:parity run as their shards (tasks/test.rake), since
# together they were the longest check. Gravity-Wars and the parity
# harness's other games have a lane each, and FLASH-BLIP's menus follow the
# native tests, whose lane ends first of those that open windows. The
# generator's and the tasks' shards, and cpp, lint, and steep, are short
# enough to share a lane, and open no window.
#
# LOTA_GATE_JOBS=1 runs the same checks one after another, in the order of
# the lanes below, for finding which check a problem belongs to.
#
# LOTA_GATE_DISPLAYS lists, separated by spaces, an X display for each lane
# in the order below that opens windows, the first four, so that on Linux
# no lane's windows open over another's (tasks/gate.rb). CI's Linux gate
# starts them; without them and a desktop, rake starts its own
# (tasks/headless.rb).
#
# LOTA_GATE_LANE_TIMEOUT is how many seconds a lane may run before the gate
# prints what it is doing and ends it, failing its check as TIMED OUT
# (Gate::LANE_TIMEOUT says why the default is 47 minutes), and
# LOTA_GATE_HEARTBEAT how many seconds pass between the lines that name the
# checks still running (60 unless set).
GATE_PREPARE = %w[sources:fetch lint:fix engine compile].freeze
GATE_LANES = [
  [Gate::Check.of("test:shard:rake_tasks"), Gate::Check.of("package:check"), Gate::Check.of("package:install")],
  [Gate::Check.of("test:shard:native"), Gate::Check.of("test:shard:flash_blip_menus")],
  [Gate::Check.of("test:shard:gravity_wars")],
  [Gate::Check.of("test:shard:parity")],
  [Gate::Check.of("test:shard:unit"), Gate::Check.of("test:shard:generator"), Gate::Check.of("test:shard:tasks")],
  [Gate::Check.of("cpp"), Gate::Check.of("lint"), Gate::Check.of("steep")],
].freeze

# The quick gate, bundle exec rake quick_gate: the gate's checks that take
# seconds, and of its slow ones a part, in lanes whose checks that open
# windows come first, as the gate's do, so each opens them on a display
# of its own (tasks/test.rake says which tests it leaves out).
# package:install and the parity games are the gate's alone, and of
# clang-tidy it runs only cpp:tidy:platform, over the sources no other
# platform's gate reads.
QUICK_LANES = [
  [Gate::Check.of("test:quick:sanitized"), Gate::Check.of("package:check")],
  [Gate::Check.of("test:quick:native")],
  [Gate::Check.of("test:quick:parity")],
  [Gate::Check.of("test:shard:unit"), Gate::Check.of("test:quick:tasks")],
  [Gate::Check.of("test:quick:generator")],
  [Gate::Check.of("cpp:format", "cpp:tidy:platform"), Gate::Check.of("lint"), Gate::Check.of("steep")],
].freeze

# The quick gate also builds the sanitized tree its first lane loads
# before the lanes start, as it builds the engine, so that a lane's budget
# times its checks and not how much ccache missed. Built in that lane, it
# took 13 to 19 minutes of the lane's 20 on CI's macOS runner, and 15 on
# Linux, once a header every binding includes had changed.
QUICK_PREPARE = [*GATE_PREPARE, "compile:sanitized"].freeze

# Runs +lanes+ after +prepared+, and then +last+, as the gate does.
def run_gate(lanes, prepared: GATE_PREPARE, last: [])
  jobs = Integer(ENV.fetch("LOTA_GATE_JOBS", lanes.size))
  displays = ENV.fetch("LOTA_GATE_DISPLAYS", "").split
  lane_timeout = Float(ENV.fetch("LOTA_GATE_LANE_TIMEOUT", Gate::LANE_TIMEOUT))
  heartbeat = Float(ENV.fetch("LOTA_GATE_HEARTBEAT", Gate::HEARTBEAT))
  Gate.new(prepared:, lanes:, last:, jobs:, displays:, lane_timeout:, heartbeat:)
    .run { |name| Rake::Task[name].invoke }
rescue Gate::Failure => e
  abort "❌ #{e.message}"
end

# The gate's lanes run every test that rake test runs, those a push waits for
# among them, so what they miss is checked against the push's floors once
# they have all ended. The quick gate leaves some of them out, so it can't
# check that.
desc "Run the gate's checks in lanes, after fixing, engine, and compile"
task(:gate) do
  record_coverage
  run_gate(GATE_LANES, last: [Gate::Check.of("coverage:check")])
end

desc "Run the quick gate: the gate's fast checks, and a part of its slow ones, in lanes, after fixing and building"
task(:quick_gate) { run_gate(QUICK_LANES, prepared: QUICK_PREPARE) }
