#!/bin/bash
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Makes apps with the fuser on a Linux that has neither Git nor a compiler,
# in a container of Debian's slim image, as its root
# (.github/workflows/fuse.yml):
#
#   bash .github/bare_fuser.sh FUSER_PROGRAM PLAIN.lota NATIVE.lota WORK
#
# PLAIN.lota is a game with no gem, a .gitignore, and a file that it ignores.
# The fuser must make its app, which must run, and print what that file has.
# NATIVE.lota is test/games/fuse_native, one of whose gems compiles. The fuser
# must make nothing of it, and say which gem it was and what to install. WORK
# is an empty folder.
set -euo pipefail

fuser=$1
plain=$2
native=$3
work=$4

# What a desktop has: the OpenGL libraries that SDL opens, and the
# certificates of the web's authorities.
bin/retry bash -c 'apt-get update && apt-get install --assume-yes --no-install-recommends ca-certificates libgl1 libegl1'
for tool in git cc gcc clang make; do
  if command -v "$tool"; then
    echo "::error::the container has $tool"
    exit 1
  fi
done

"$fuser" --build "$plain" "$work/plain"
app=$(ls -d "$work"/plain/*-linux)
status=0
printed=$(ALSOFT_DRIVERS=null "$app/$(basename "${app%-*-linux}")") || status=$?
echo "exit status: $status, printed: $printed"
[ "$status" = 3 ]
[ "$printed" = "ignored by git, and shipped" ]

status=0
"$fuser" --build "$native" "$work/native" > "$work/native.out" 2> "$work/native.err" || status=$?
echo "exit status: $status"
cat "$work/native.out" "$work/native.err"
[ "$status" = 1 ]
[ ! -s "$work/native.out" ]
[ -z "$(ls -A "$work/native" 2> /dev/null)" ]
grep -F "This computer has no C compiler" "$work/native.err"
grep -F "The game uses gems (fast_blank). When one of them didn't compile, this computer needs a C compiler" "$work/native.err"
echo "✅ with no Git and no compiler, the fuser made an app of a game with no gem, and said what one with a gem to compile needs"
