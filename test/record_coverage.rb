# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "coverage_recorder"

# Ruby runs this file first in each process that the tests' coverage is
# measured in (CoverageRecorder::OPTION). A test that keeps a program from
# being measured takes FOLDER out of its environment.
CoverageRecorder.start(ENV.fetch(CoverageRecorder::FOLDER)) if ENV.key?(CoverageRecorder::FOLDER)
