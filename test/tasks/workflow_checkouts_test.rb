# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require "yaml"

# A workflow's job has only the files of Lota's that it checked out, so a
# step that runs another one stops CI. This finds such a step before a push:
# each file of the repository that a step's script or action names, or that a
# .sh file it names does, and that the job's checkouts before the step don't
# hold. A path that a script builds from a variable of its own is not seen.
class WorkflowCheckoutsTest < Minitest::Test
  include TreeHelper

  # A checkout of Lota: the folder of the workspace it fills, and the folders
  # sparse-checkout names, or none for the whole tree.
  Checkout = Data.define(:path, :folders) do
    # actions/checkout's sparse checkout is git's cone mode, which also takes
    # the files directly in the root and in each folder above a named one.
    def holds?(file)
      return false unless file.start_with?(path)
      return true if folders.empty?

      inside = file.delete_prefix(path)
      parent = File.dirname(inside)
      folders.any? { |folder| inside.start_with?("#{folder}/") || parent == "." || folder.start_with?("#{parent}/") }
    end
  end

  # What a script writes before a path to start it at the workspace.
  WORKSPACE = %r{\A(?:\$\{?GITHUB_WORKSPACE\}?|\$\{\{\s*github\.workspace\s*\}\}|\.)/}

  # The files that +steps+, a job's in order, run without having them.
  def missing(steps, checkouts = [])
    steps.flat_map do |step|
      action = step["uses"].to_s
      next check_out(step.fetch("with", {}), checkouts) if action.start_with?("actions/checkout@")
      next local_action(action.delete_prefix("./"), checkouts) if action.start_with?("./")

      absent([step["run"], step.dig("with", "script")].compact.join("\n"), checkouts)
    end.uniq
  end

  # Adds to +checkouts+ what an actions/checkout step brings, if it brings
  # Lota: ios-kit.yml, which games call, names Lota's repository itself.
  def check_out(with, checkouts)
    return [] unless ["", "${{ env.LOTA_REPOSITORY }}"].include?(with["repository"].to_s)

    path = with["path"] ? "#{with['path']}/" : ""
    checkouts << Checkout.new(path:, folders: with["sparse-checkout"].to_s.split)
    []
  end

  # A local action needs its own file, and then runs its steps in the job.
  def local_action(folder, checkouts)
    file = "#{folder}/action.yml"
    return [file] unless checkouts.any? { |checkout| checkout.holds?(file) }

    missing(yaml(file).dig("runs", "steps"), checkouts)
  end

  # The files +script+ names, or a .sh file it names does, that +checkouts+
  # don't hold.
  def absent(script, checkouts, seen = [])
    words = script.gsub(/^\s*#.*$/, "").gsub(/\$\{\{\s*github\.workspace\s*\}\}/, "$GITHUB_WORKSPACE")
      .delete(%("')).split(/[\s;&|()<>=`]+/)

    words.flat_map do |word|
      word = word.sub(WORKSPACE, "")
      file = lotas_file(word, checkouts)
      # A script may name itself, as in its usage line.
      next [] if !file || seen.include?(file)
      next [word] unless checkouts.any? { |checkout| checkout.holds?(word) }
      next [] unless file.end_with?(".sh")

      absent(File.read(File.join(root, file)), checkouts, seen << file)
    end
  end

  # The repository's file that +word+ names, from the workspace's root or
  # from a checkout's folder. ruby's -r leaves out the .rb.
  def lotas_file(word, checkouts)
    inside = checkouts.reduce(word) { |path, checkout| path.delete_prefix(checkout.path) }
    [inside, "#{inside}.rb"].find { |file| File.file?(File.join(root, file)) }
  end

  # The repository, or the tree a test builds in its place.
  def root = @root || ROOT

  def yaml(path) = YAML.safe_load_file(File.join(root, path), aliases: true)

  def test_every_job_has_the_files_of_lotas_that_it_runs
    found = Dir.glob(".github/workflows/*.yml", base: ROOT).flat_map do |path|
      yaml(path).fetch("jobs").flat_map do |name, job|
        missing(job.fetch("steps", [])).map { |file| "#{path}, job #{name}: #{file}" }
      end
    end

    assert_empty found
  end

  def checkout(with = {}) = { "uses" => "actions/checkout@v7", "with" => with }

  def run_step(script) = { "run" => script }

  def test_a_file_a_sparse_checkout_leaves_out_is_missing
    sparse = checkout("sparse-checkout" => ".github/phones")

    assert_equal ["bin/retry"], missing([sparse, run_step("bin/retry true")])
    assert_empty missing([checkout("sparse-checkout" => ".github/phones\nbin\n"), run_step("bin/retry true")])
  end

  # As git's cone mode does.
  def test_a_sparse_checkout_holds_the_files_above_its_folders
    sparse = checkout("sparse-checkout" => ".github/phones")

    assert_empty missing([sparse, run_step("cat Gemfile; ruby .github/fuse_check.rb")])
  end

  def test_a_step_before_the_checkout_has_no_file
    steps = [run_step('"$GITHUB_WORKSPACE/bin/retry" true'), checkout, run_step("bin/retry true")]

    assert_equal ["bin/retry"], missing(steps)
  end

  def test_a_checkout_into_a_folder_holds_its_files_there
    into = checkout("path" => "lota")

    assert_empty missing([into, run_step('"${{ github.workspace }}"/lota/bin/retry true')])
    assert_equal ["bin/retry"], missing([into, run_step("bin/retry true")])
  end

  def test_another_repositorys_checkout_holds_none_of_lotas_files
    other = checkout("repository" => "${{ inputs.game_repository }}")

    assert_equal ["bin/retry"], missing([other, run_step("bin/retry true")])
  end

  def test_the_files_a_shell_script_runs_are_missing_too
    in_tree do |dir|
      @root = dir
      write(dir, "phones/run.sh", "# docs/notes is a comment\necho phones/run.sh\nbin/retry adb install\n")
      write(dir, "bin/retry")
      write(dir, "docs/notes")

      assert_equal ["bin/retry"], missing([checkout("sparse-checkout" => "phones"), run_step("bash phones/run.sh")])
    end
  end

  def test_the_files_a_script_or_an_action_runs_are_missing_too
    sparse = checkout("sparse-checkout" => ".github/actions/linux-build")
    emulator = { "uses" => "someone/emulator@v1", "with" => { "script" => "bash .github/phones/android_emulator.sh" } }

    assert_equal [".github/phones/android_emulator.sh"], missing([sparse, emulator])
    assert_equal ["bin/retry", "bin/apt-packages", ".github/actions/mise/action.yml"],
      missing([sparse, { "uses" => "./.github/actions/linux-build" }])
    assert_equal [".github/actions/mise/action.yml"], missing([sparse, { "uses" => "./.github/actions/mise" }])
  end
end
