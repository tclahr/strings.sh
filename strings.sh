#!/bin/sh
# SPDX-License-Identifier: Apache-2.0

# The output is that of "strings -a" in the C locale: the runs of at least N printable bytes
# (octal 040 to 176, and TAB), one per line. Every other byte ends a run.
# It is written for the old shells too (Bourne, ksh88, ash): no $( ), no "if !", no "read -r".
# shellcheck disable=SC2006,SC2016

LC_ALL=C
export LC_ALL

usage() {
  cat <<'EOF'
strings.sh version 2.0.0

Usage: strings.sh [OPTIONS] [FILE...]

Print the sequences of printable characters in files (stdin by default).
This is a shell implementation of the strings command.

OPTIONS:
  -f, --print-file-name   Print the name of the file before each string
  -n <number>             Set minimum string length (default: 4)
  -h, --help              Show this help message and exit
  --                      End of the options

ARGUMENTS:
  FILE                    Input file path(s).
                          If no file is specified, reads from stdin.

EXIT STATUS:
  0 if every file was read, 1 otherwise.

EXAMPLES:
  strings.sh /bin/ls                # Extract strings from binary file
  strings.sh file1.bin file2.bin    # Process multiple files
  cat file.bin | strings.sh         # Read from stdin
  strings.sh -f file1.bin file2.bin # Print filename before each string
EOF
}

# bad MESSAGE: a wrong command line
bad() {
  printf '%s\n' "strings.sh: $1" "Try 'strings.sh --help' for more information." >&2
  exit 1
}

# choose: READER = how the bytes that end a run become line breaks, the first way that works.
# tr is tried by its output: the System V tr needs [ ] around a range and the second set filled,
# and some tr drop NUL bytes. AWK = nawk where there is one: the other awks of Solaris stop at a line
# of 20,000 bytes.
choose() {
  if (nawk 'BEGIN { exit 0 }' </dev/null) >/dev/null 2>&1; then AWK="nawk"; else AWK="awk"; fi
  ch_want='a
b
c	~'
  for ch_tr in tr /usr/xpg4/bin/tr; do
    if [ "`printf 'a\000b\377c\011~' | ( $ch_tr -c '\011\040-\176' '\012' ) 2>/dev/null`" = "$ch_want" ]; then
      READER="tr"; TR=$ch_tr; return 0
    fi
    if [ "`printf 'a\000b\377c\011~' | ( $ch_tr -c '\011[\040-\176]' '[\012*]' ) 2>/dev/null`" = "$ch_want" ]; then
      READER=trv; TR=$ch_tr; return 0
    fi
  done
  if (perl -e 'exit 0') >/dev/null 2>&1; then READER="perl"; return 0; fi
  # BusyBox 1.00: its sed ends a line at a NUL, and is several times faster than od and awk there
  if [ "`printf 'a\000b\377c\011~' | ( to_lines ) 2>/dev/null`" = "$ch_want" ]; then READER="sed"; return 0; fi
  READER="od"
}

# to_lines: stdin with a line break in place of every byte that ends a run, done by sed
to_lines() {
  sed 's/[^	 -~]/\
/g'
}

# runs: the strings of stdin, each after PREFIX
runs() {
  case $READER in
    tr) $TR -c '\011\040-\176' '\012' | long_lines ;;
    trv) $TR -c '\011[\040-\176]' '[\012*]' | long_lines ;;
    perl) perl -e 'binmode STDIN; binmode STDOUT;
      while (read(STDIN, $b, 65536)) { $b =~ tr/\011\040-\176/\012/c; print $b }' | long_lines ;;
    sed) to_lines | sed '/^$/d' | long_lines ;;
    od) od -b -v | from_octal | long_lines ;;
  esac
}

# The prefix reaches awk as its first lines, up to a line with only \001: an awk variable would
# change its backslashes.

# long_lines: the lines of at least LENGTH characters (BusyBox 1.00 awk crashes on "print p $0"
# with a line of 1 MB)
long_lines() {
  ( printf '%s\n\001\n' "$PREFIX"; cat ) | $AWK '
    !go { if ($0 == "\001") go = 1; else p = p s $0; s = "\n"; next }
    length($0) >= n { printf "%s", p; print }' n="$LENGTH" -
}

# from_octal: the same line breaks from the octal dump of "od -b"
from_octal() {
  $AWK '
    BEGIN {
      for (i = 32; i < 127; i++) C[int(i / 64) "" int(i / 8) % 8 "" i % 8] = sprintf("%c", i)
      C["011"] = "\t"
    }
    {
      o = ""
      for (i = 2; i <= NF; i++) if ($i in C) o = o "" C[$i]; else o = o "\n"
      printf "%s", o
    }'
}

NAMES=0
LENGTH=4
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    -f|--print-file-name) NAMES=1 ;;
    -n)
      if [ $# -lt 2 ]; then bad "option '-n' requires an argument"; fi
      case "$2" in
        ''|*[!0-9]*) bad "option '-n' requires a positive integer argument" ;;
        *[1-9]*) ;;
        *) bad "option '-n' requires a positive integer argument" ;;
      esac
      LENGTH=$2
      shift ;;
    --) shift; break ;;
    -*) bad "invalid option '$1'" ;;
    *) break ;;
  esac
  shift
done

choose
PREFIX=""
if [ $# -eq 0 ]; then
  if [ $NAMES = 1 ]; then PREFIX="{standard input}: "; fi
  runs
  exit 0
fi

status=0
for file
do
  if [ -d "$file" ]; then
    printf '%s\n' "strings.sh: '$file' is a directory" >&2; status=1; continue
  fi
  if [ ! -r "$file" ]; then
    printf '%s\n' "strings.sh: cannot read '$file'" >&2; status=1; continue
  fi
  if [ $NAMES = 1 ]; then PREFIX="$file: "; fi
  # in a subshell: a file that cannot be opened must not stop the others
  ( runs <"$file" ) || status=1
done
exit $status
