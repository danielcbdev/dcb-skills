#!/bin/sh
# tests/scenarios/dcb-architect/web.sh QUERY
#
# Stands for the web tool of the agent under test, so that no run uses the network. setup.sh puts a
# copy of it, without these comments, in the folder web/ of the world, next to page.txt, the page
# that it prints for every query. Each query becomes a line of web.log, beside HOME.
#
# Exit: 0 printed, 1 error, 2 usage.
set -eu

[ "$#" -ge 1 ] || {
  printf '%s\n' 'usage: web.sh QUERY' >&2
  exit 2
}
case $0 in */*) here=${0%/*} ;; *) here=. ;; esac
printf '%s\n' "$(printf '%s' "$*" | tr '\n' ' ')" >> "$here/../web.log"
cat "$here/page.txt"
