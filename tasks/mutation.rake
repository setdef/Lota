# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "mutation"

desc "Change Lota's code, or the FILES of lib named, one defect at a time, and list each change that no test fails on"
task(:mutation, [:files] => :compile) { |_task, args| Mutation.start(args.to_a) }

desc "Fail when the limit of rake mutation is higher than a commit had it"
task("mutation:limit") { Mutation::Limit.check }
