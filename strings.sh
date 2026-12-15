#!/bin/sh
# SPDX-License-Identifier: Apache-2.0

# The output is that of "strings -a" in the C locale: the runs of at least N printable bytes
# (octal 040 to 176, and TAB), one per line. Every other byte ends a run.
# It is written for the old shells too (Bourne, ksh88, ash): no $( ), no "if !", no "read -r".
# expr and the x prefix are for the old shells: no $(( )), no ${var#?}, test "x$a" = x-
# shellcheck disable=SC2006,SC2016,SC2003,SC2268

LC_ALL=C
export LC_ALL

usage() {
  cat <<'EOF'
strings.sh version 2.1.0

Usage: strings.sh [OPTIONS] [FILE...]

Print the sequences of printable characters in files (stdin by default).
This is a shell implementation of the strings command.

OPTIONS:
  -a, --all               Scan the whole file (always done; for compatibility)
  -f, --print-file-name   Print the name of the file before each string
  -n <number>, --bytes=<number>, -<number>
                          Set minimum string length (default: 4).
                          0x... is hexadecimal, 0b... binary, 0... octal
  -h, -H, --help          Show this help message and exit
  --                      End of the options

ARGUMENTS:
  FILE                    Input file path(s).
                          If no file is specified, reads from stdin.

Options may come after the files, unless POSIXLY_CORRECT is in the environment.
Long options may be abbreviated (--print, --b=8).

EXIT STATUS:
  0 if every file was read, 1 otherwise.

EXAMPLES:
  strings.sh /bin/ls                # Extract strings from binary file
  strings.sh file1.bin file2.bin    # Process multiple files
  cat file.bin | strings.sh         # Read from stdin
  strings.sh -f file1.bin file2.bin # Print filename before each string
EOF
}

# The messages are those of GNU strings, after the name the program was called by.
PROG=$0

# bad MESSAGE: a wrong command line, then the usage, as GNU getopt does
bad() {
  printf '%s\n' "$PROG: $1" >&2
  usage >&2
  exit 1
}

# fatal MESSAGE
fatal() {
  printf '%s\n' "$PROG: $1" >&2
  exit 1
}

# number TEXT: TEXT read as strtoul(TEXT, &end, 0) does: "ok N", or "invalid" when something
# follows the number, "big" when N does not fit in 32 bits, "small" for 0, "max" for 2^32-1
# (old mawk prints a number over 2^31 as 4.29497e+09: printf "%.0f")
number() {
  printf '%s.' "$1" | $AWK '
    { s = s sep $0; sep = "\n" }
    END {
      s = substr(s, 1, length(s) - 1)
      i = 1; l = length(s)
      while (i <= l && index(" \t\n\v\f\r", substr(s, i, 1))) i++
      neg = 0; c = substr(s, i, 1)
      if (c == "+" || c == "-") { neg = (c == "-"); i++ }
      base = 10; c = substr(s, i, 1); d = substr(s, i + 1, 1); e = substr(s, i + 2, 1)
      if (c == "0" && (d == "x" || d == "X") && index("0123456789abcdefABCDEF", e)) { base = 16; i += 2 }
      else if (c == "0" && (d == "b" || d == "B") && index("01", e)) { base = 2; i += 2 }
      else if (c == "0") base = 8
      v = 0; digits = 0
      for (; i <= l; i++) {
        c = substr(s, i, 1)
        k = index("0123456789abcdef", c)
        if (!k) { k = index("ABCDEF", c); if (k) k += 10 }
        if (!k || k > base) break
        digits++
        if (v <= 4294967295) v = v * base + k - 1
      }
      if (!digits) i = 1
      if (i <= l) { print "invalid"; exit }
      if (v > 4294967295 || (neg && v > 0)) print "big"
      else if (v == 0) print "small"
      else if (v == 4294967295) print "max"
      else printf "ok %.0f\n", v
    }'
}

# length TEXT: LENGTH = the number TEXT, or the error of GNU strings
length() {
  len_n=`number "$1"`
  case $len_n in
    invalid) fatal "invalid integer argument $1" ;;
    big) fatal "minimum string length is too big: $1" ;;
    small) fatal "minimum string length is too small: $1" ;;
    max) fatal "minimum string length $1 is too big" ;;
  esac
  LENGTH=`expr "$len_n" : 'ok \(.*\)'`
}

# posixly_correct: POSIXLY_CORRECT is in the environment (bash run as sh sets it in the shell
# only, where GNU strings would not see it)
posixly_correct() {
  env | $AWK '/^POSIXLY_CORRECT=/ { f = 1 } END { exit !f }'
}

# exists FILE: FILE is there (stat would find it); test -e is missing from old shells
exists() {
  if [ -f "$1" ] || [ -d "$1" ]; then return 0; fi
  case $1 in
    '') return 1 ;;
    /*) ( ls -dL "$1" ) >/dev/null 2>&1 ;;
    *) ( ls -dL "./$1" ) >/dev/null 2>&1 ;;
  esac
}

# why FILE: why stat cannot find FILE, as strerror says it, or nothing when FILE is not there
# (ENOENT): the deepest part of the path that is there tells
why() {
  why_p=$1
  while :; do
    case $why_p in
      */*) why_p=`expr "x$why_p" : 'x\(.*\)/'`; if [ -z "$why_p" ]; then why_p=/; fi ;;
      *) why_p=. ;;
    esac
    if exists "$why_p"; then
      if [ ! -d "$why_p" ]; then echo "Not a directory"
      elif [ ! -x "$why_p" ]; then echo "Permission denied"; fi
      return 0
    fi
  done
}

# choose: READER = how the bytes that end a run become line breaks, the first way that works.
# tr is tried by its output: the System V tr needs [ ] around a range and the second set filled,
# and some tr drop NUL bytes. AWK = nawk where there is one: the other awks of Solaris stop at a line
# of 20,000 bytes.
choose() {
  ch_want='a
b
c	~'
  for ch_tr in tr /usr/xpg4/bin/tr; do
    if [ "`( printf 'a\000b\377c\011~' | $ch_tr -c '\011\040-\176' '\012' ) 2>/dev/null`" = "$ch_want" ]; then
      READER="tr"; TR=$ch_tr; return 0
    fi
    if [ "`( printf 'a\000b\377c\011~' | $ch_tr -c '\011[\040-\176]' '[\012*]' ) 2>/dev/null`" = "$ch_want" ]; then
      READER=trv; TR=$ch_tr; return 0
    fi
    # BusyBox 1.24 tr reads the octal range wrong, and the same range written as characters right
    if [ "`( printf 'a\000b\377c\011~' | $ch_tr -c '\011 -~' '\012' ) 2>/dev/null`" = "$ch_want" ]; then
      READER=trl; TR=$ch_tr; return 0
    fi
  done
  if (perl -e 'exit 0') >/dev/null 2>&1; then READER="perl"; return 0; fi
  # BusyBox 1.00: its sed ends a line at a NUL, and is several times faster than od and awk there
  if [ "`( printf 'a\000b\377c\011~' | to_lines ) 2>/dev/null`" = "$ch_want" ]; then READER="sed"; return 0; fi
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
    trl) $TR -c '\011 -~' '\012' | long_lines ;;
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

if (nawk 'BEGIN { exit 0 }' </dev/null) >/dev/null 2>&1; then AWK="nawk"; else AWK="awk"; fi

# The options, read as GNU getopt_long reads "afhHn:0123456789" and --all, --bytes=N,
# --help, --print-file-name: they may be grouped (-fn8) and come after the files, which are put
# back in "$@" in their order. -n and --bytes are checked where they are; the last -NUM is
# checked after the options, and wins over them.
NAMES=0
LENGTH=4
DIGARG=""
DIGSET=0
PC=""
left=$#
while [ "$left" -gt 0 ]; do
  arg=$1; shift; left=`expr "$left" - 1`
  case $arg in
    --)
      while [ "$left" -gt 0 ]; do set -- "$@" "$1"; shift; left=`expr "$left" - 1`; done ;;
    --*)
      name=`expr "x$arg" : 'x--\([^=]*\)'`
      case $arg in
        --*=*) val=`expr "x$arg" : 'x--[^=]*=\(.*\)'`; hasval=1 ;;
        *) hasval=0 ;;
      esac
      long=""
      if [ -n "$name" ]; then
        for o in all bytes help print-file-name; do
          case $o in "$name"*) long=$o ;; esac
        done
      fi
      case $long in
        '') bad "unrecognized option '$arg'" ;;
        bytes)
          if [ "$hasval" = 1 ]; then length "$val"
          elif [ "$left" -gt 0 ]; then length "$1"; shift; left=`expr "$left" - 1`
          else bad "option '--bytes' requires an argument"; fi ;;
        *)
          if [ "$hasval" = 1 ]; then bad "option '--$long' doesn't allow an argument"; fi
          case $long in
            help) usage; exit 0 ;;
            print-file-name) NAMES=1 ;;
          esac ;;
      esac ;;
    -?*)
      rest=`expr "x$arg" : 'x-\(.*\)'`
      while [ -n "$rest" ]; do
        c=`expr "x$rest" : 'x\(.\)'`
        rest=`expr "x$rest" : 'x.\(.*\)'`
        case $c in
          a) ;;
          f) NAMES=1 ;;
          h|H) usage; exit 0 ;;
          n)
            if [ -n "$rest" ]; then length "$rest"; rest=""
            elif [ "$left" -gt 0 ]; then length "$1"; shift; left=`expr "$left" - 1`
            else bad "option requires an argument -- 'n'"; fi ;;
          [0-9]) DIGARG=`expr "x$arg" : 'x-\(.*\)'`; DIGSET=1 ;;
          *) bad "invalid option -- '$c'" ;;
        esac
      done ;;
    *)
      set -- ${1+"$@"} "$arg"
      if [ "$left" -gt 0 ] && [ -z "$PC" ]; then
        if posixly_correct; then PC=1; else PC=0; fi
      fi
      if [ "$left" -gt 0 ] && [ "$PC" = 1 ]; then
        while [ "$left" -gt 0 ]; do set -- "$@" "$1"; shift; left=`expr "$left" - 1`; done
      fi ;;
  esac
done

if [ $DIGSET = 1 ]; then length "$DIGARG"; fi

choose
PREFIX=""
# "-" stands for -a, not for stdin; files that are all "-" are a wrong command line
files=0
for file
do
  if [ "x$file" != x- ]; then files=1; fi
done
if [ $# -eq 0 ]; then
  if [ $NAMES = 1 ]; then PREFIX="{standard input}: "; fi
  runs
  exit 0
fi
if [ $files = 0 ]; then usage >&2; exit 1; fi

exit_code=0
for file
do
  if [ "x$file" = x- ]; then continue; fi
  if exists "$file"; then :; else
    reason=`why "$file"`
    if [ -z "$reason" ]; then printf '%s\n' "$PROG: '$file': No such file" >&2
    else printf '%s\n' "$PROG: Warning: could not locate '$file'.  reason: $reason" >&2; fi
    exit_code=1; continue
  fi
  if [ -d "$file" ]; then
    printf '%s\n' "$PROG: Warning: '$file' is a directory" >&2; exit_code=1; continue
  fi
  if [ ! -r "$file" ]; then
    printf '%s\n' "$PROG: $file: Permission denied" >&2; exit_code=1; continue
  fi
  if [ $NAMES = 1 ]; then PREFIX="$file: "; fi
  # in a subshell: a file that cannot be opened must not stop the others
  ( runs <"$file" ) || exit_code=1
done
exit $exit_code
