# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"

# Alibi reads the files on disk that a glob in .config/alibi/ matches,
# whatever git knows of them. So a glob for files anywhere in Lota lists
# Lota's folders, since **/ would also reach what else a checkout may have
# in it, such as another worktree of Lota, whose files have no alibis.
class AlibiGlobsTest < Minitest::Test
  include TreeHelper

  GLOBS = Dir.glob(File.join(ROOT, ".config/alibi/*.kdl")).to_h do |path|
    [File.basename(path), File.read(path, encoding: Encoding::UTF_8)[/^files "(.+)"$/, 1]]
  end.freeze

  # The top of the project and each folder in a list, at any depth.
  LISTED = %r{\{,\{[^{}]+\}/\*\*/\}}

  ANYWHERE = /(?:\A|[{,])\*\*\//

  def matches?(glob, path) = File.fnmatch?(glob, path, File::FNM_PATHNAME | File::FNM_EXTGLOB | File::FNM_DOTMATCH)

  def test_no_glob_reaches_past_lotas_folders
    assert_empty GLOBS.select { |_name, glob| glob.match?(ANYWHERE) }.keys
  end

  def test_each_file_git_knows_is_in_a_folder_that_the_globs_list
    known = run!(ROOT, "git", "ls-files", "-z").split("\0")
    listing = GLOBS.select { |_name, glob| glob.match?(LISTED) }

    refute_empty listing
    listing.each do |name, glob|
      everywhere = glob.gsub(LISTED, "**/")

      assert_empty known.select { |path| matches?(everywhere, path) && !matches?(glob, path) }, name
    end
  end
end
