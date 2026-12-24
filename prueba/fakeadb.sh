#!/bin/bash
cmd="${@: -1}"
ping() {
  local c=1 dst="${@: -1}"
  [ "$dst" = "10.0.0.1" ] && return 1
  while [ $# -gt 0 ]; do [ "$1" = "-c" ] && c=$2; shift; done
  echo "PING $dst ($dst) 56(84) bytes of data."
  for i in $(seq 1 $c); do [ "$i" = "4" ] && continue; echo "64 bytes from $dst: icmp_seq=$i ttl=52 time=$((40+i)).$i ms"; done
  return 0
}
export -f ping
bash -c "$cmd"
