#!/bin/sh
# Tests of strings.sh. Usage: sh tests/run.sh [shell]
# The shell is split on spaces ("zsh --emulate sh"). It needs only sh and the tools strings.sh uses.
# LONG_KB is the length in KB of the long string (default 3072; 1024 on a device with 10 MB free).
# shellcheck disable=SC2006,SC2046,SC2086,SC2003,SC2012,SC2015,SC2030,SC2031,SC2115,SC2268
SH="${1:-sh}"
D=`dirname "$0"`
D=`cd "$D/.." && pwd`
S="$D/strings.sh"
W="${TMPDIR:-/tmp}/strings-test.$$"
rm -rf "$W"; mkdir -p "$W" || exit 1
trap 'cd /; rm -rf "$W"' 0
LC_ALL=C; export LC_ALL
cd "$W" || exit 1
LONG_KB=${LONG_KB:-3072}
TAB=`printf '\t'`
pass=0; fail=0
# eq NAME WANT GOT
eq() {
  if [ "x$2" = "x$3" ]; then pass=`expr $pass + 1`; echo "OK   $1"
  else fail=`expr $fail + 1`; echo "FAIL $1"; echo "  want: $2"; echo "  got:  $3" | cut -c1-300; fi
}

# the bytes: NUL, high bytes, DEL and CR end a string, TAB does not (checked against GNU strings)
printf 'abc\000abcd\000a\tbcd\000\351\351xyzw\377ab cd\n1234\r\n~!@#\177last' >good
want="abcd
a${TAB}bcd
xyzw
ab cd
1234
~!@#
last"
# LONG_KB of x with no line break, then a string
awk 'BEGIN { s = "xxxxxxxxxxxxxxxx"; while (length(s) < 4096) s = s s; for (i = 0; i < '"$LONG_KB"' / 4; i++) printf "%s", s; printf "\nend.\n" }' >long
: >empty

# suite LABEL: the cases that every way of reading the bytes must pass
suite() {
  eq "$1: printable runs" "$want" "`$SH "$S" good`"
  eq "$1: -n 3" "abc
$want" "`$SH "$S" -n 3 good`"
  eq "$1: -n 5" "a${TAB}bcd
ab cd" "`$SH "$S" -n 5 good`"
  eq "$1: stdin" "$want" "`$SH "$S" <good`"
  eq "$1: empty file" "0:" "`$SH "$S" empty >o; echo $?:; cat o`"
  $SH "$S" long >o
  eq "$1: long string" "`expr "$LONG_KB" \* 1024 + 6`" "`wc -c <o | awk '{ print $1 }'`"
  eq "$1: the string after it" "end." "`tail -1 o`"
  odd='a&b|c\d'
  cp good "$odd"
  eq "$1: -f" "$odd: abcd
$odd: a${TAB}bcd" "`$SH "$S" -f "$odd" | sed -n 1,2p`"
  eq "$1: -f on stdin" "{standard input}: abcd" "`$SH "$S" -f <good | sed -n 1p`"
}
suite default

# the other ways, with the better tools hidden: a directory holding only the tools named
# only TOOL...: $W/bin with links to those tools, $P = the PATH to use
REAL=$PATH
only() {
  rm -rf "$W/bin"; mkdir -p "$W/bin"
  for t in "$@"; do
    for d in `echo "$REAL" | tr ':' ' ' 2>/dev/null`; do
      if [ -x "$d/$t" ]; then ln -s "$d/$t" "$W/bin/$t"; break; fi
    done
  done
}
if (tr a b </dev/null) >/dev/null 2>&1; then
  SHBIN=`echo "$SH" | sed 's/ .*//'`
  for way in "od" "perl" "sed"; do
    case $way in sed) set -- sed od ;; *) set -- $way ;; esac
    only "$SHBIN" sh awk nawk cat printf expr ls "$@"
    if [ -h "$W/bin/$way" ] && { [ $way != sed ] || [ -h "$W/bin/od" ]; }; then :; else echo "SKIP $way (not here)"; continue; fi
    real_sh=$SH
    cat >"$W/with" <<EOT
#!/bin/sh
PATH="$W/bin"; export PATH
exec $SH "\$@"
EOT
    SH="sh $W/with"
    suite "$way"
    SH=$real_sh
  done
fi

# errors
out=`$SH "$S" good nope good 2>e`; rc=$?
eq "missing file: status" 1 "$rc"
eq "missing file: the others are read" "$want
$want" "$out"
eq "missing file: message" 1 "`grep -c nope e`"
$SH "$S" "$W" >o 2>e; eq "directory: status" 1 "$?"
eq "directory: no output" "" "`cat o`"
for n in 0 x -1 ''; do $SH "$S" -n "$n" good >o 2>e; eq "-n '$n': status" 1 "$?"; done
$SH "$S" -n >o 2>e; eq "-n alone: status" 1 "$?"
$SH "$S" --bogus good >o 2>e; eq "unknown option: status" 1 "$?"
eq "unknown option: message" 1 "`grep -c bogus e`"
cp good ./-x; eq "-- ends the options" "$want" "`$SH "$S" -- -x`"
eq "-h" "0:1" "`$SH "$S" -h >o; echo $?:\`grep -c '^Usage' o\``"

# the command line of GNU strings (checked against GNU strings 2.44)
# no digit after \000: old printf read \0001 as one octal escape
printf 'abc\000abcd\000abcde\000abcdefghi\000' >l3
# arg EXPECTED ARGS...: the strings of l3 joined by commas, or the message, with "P:" for the name
arg() {
  a_want=$1; shift
  a_got=`$SH "$S" "$@" 2>&1 | sed -e 's#^[^ ]*strings\.sh: #P: #' -e '/^strings.sh version/,$d' | awk '{ printf "%s%s", s, $0; s = "," }'`
  eq "args $*" "$a_want" "$a_got"
}
arg "abc,abcd,abcde,abcdefghi" -n3 l3
arg "l3: abcde,l3: abcdefghi" -fn5 l3
arg "abcde,abcdefghi" --bytes=5 l3
arg "abcde,abcdefghi" --b 5 l3
arg "abcde,abcdefghi" -5 l3
arg "abcdefghi" -011 l3
arg "abcde,abcdefghi" -n 0x5 l3
arg "abc,abcd,abcde,abcdefghi" -n 0b11 l3
arg "abcde,abcdefghi" -n ' +5' l3
arg "abcde,abcdefghi" l3 -n 5
arg "abcde,abcdefghi" -5 -n 3 l3
arg "P: minimum string length is too small: 0" -4 -n 0 l3
arg "P: minimum string length is too small: 0" -n 5 -0 l3
arg "P: invalid integer argument 08" -n 08 l3
arg "P: invalid integer argument 3 " -n '3 ' l3
arg "P: invalid integer argument f3" -f3 l3
arg "P: minimum string length is too big: -5" -n -5 l3
arg "P: minimum string length 0xffffffff is too big" -n 0xffffffff l3
arg "P: minimum string length is too big: 4294967296" -n 4294967296 l3
arg "P: minimum string length is too small: " --bytes= l3
arg "l3: abcd,l3: abcde,l3: abcdefghi" --p -a --a l3
arg "P: option '--print-file-name' doesn't allow an argument" --p=x l3
arg "P: option '--bytes' requires an argument" --b
arg "P: option requires an argument -- 'n'" -fn
arg "P: unrecognized option '--bogus=x'" --bogus=x l3
arg "P: invalid option -- 'x'" -ax l3
arg "abcd,abcde,abcdefghi" - l3 -
arg "P: '-n': No such file,abcd,abcde,abcdefghi" -- -n l3
arg "P: 'nope': No such file" nope
arg "P: Warning: could not locate 'l3/x'.  reason: Not a directory" l3/x
arg "P: Warning: '.' is a directory" .
eq "args: only -" "1:1" "`$SH "$S" - <l3 2>e; echo $?:\`grep -c '^Usage' e\``"
eq "POSIXLY_CORRECT" "1" "`POSIXLY_CORRECT=1; export POSIXLY_CORRECT; $SH "$S" l3 -n 3 2>&1 | grep -c \"'-n': No such file\"`"

# against the system's strings
if (strings -a good) >/dev/null 2>&1 && [ "`strings -a good`" = "$want" ]; then
  for f in /bin/sh /bin/ls; do
    strings -a $f >r 2>/dev/null; $SH "$S" $f >o
    if cmp r o >/dev/null 2>&1; then d=0; else d=1; fi
    eq "strings -a $f" 0 "$d"
  done
else
  echo "SKIP comparison with strings (none here, or another format)"
fi

echo "strings.sh: $pass passed, $fail failed"
[ $fail -eq 0 ]
