#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
# mirror.sh BARE_CLONE: rewrites a fresh bare clone of upstream for this fork's
# `master`. Upstream carries Coleco's BIOS as source files, and inside the
# built cores under releases/; FES publishes neither. Every commit is kept,
# with its author and date, and names the commit it came from. The same input
# gives the same commit ids, so a new upstream commit extends `master` as a
# fast-forward. Needs git-filter-repo.
set -eu
cd "$1"
git filter-repo --force --invert-paths --path bios.hex --path bios.mif --path rtl/bios.mif --path releases/ \
  --prune-empty never --prune-degenerate never --preserve-commit-hashes --preserve-commit-encoding \
  --commit-callback 'commit.message = commit.message.rstrip() + b"\n\nFES-Upstream-Commit: " + commit.original_id + b"\n"'
