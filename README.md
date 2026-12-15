# strings.sh: A POSIX Shell Reimplementation of the 'strings' Command

[![Shellcheck](https://github.com/tclahr/strings.sh/actions/workflows/shellcheck.yaml/badge.svg)](https://github.com/tclahr/strings.sh/actions/workflows/shellcheck.yaml)
[![Tests](https://github.com/tclahr/strings.sh/actions/workflows/tests.yaml/badge.svg)](https://github.com/tclahr/strings.sh/actions/workflows/tests.yaml)
[![GitHub License](https://img.shields.io/github/license/tclahr/strings.sh?color=blue)](https://github.com/tclahr/strings.sh/blob/main/LICENSE)

A lightweight, portable, and POSIX-compliant shell script that extracts printable character sequences from any file. It serves as a simple, dependency-light alternative to the classic GNU/BSD `strings` utility, designed to run in minimal environments where `strings` may not be available.

## ✨ Key Features

- Highly Portable: Written in POSIX-compliant shell, ensuring it runs on a wide variety of Unix-like systems out of the box.

- Dependency-Light: Uses `awk`, `expr` and the first of `tr`, `perl`, `sed` or `od` that works on the system, so it also runs where `tr` is missing or broken (VMware ESXi, old BusyBox devices).

- Standard `strings` Output: The same lines as `strings -a` in the C locale: runs of printable ASCII characters and TAB.

- Reliable Exit Status: A file that cannot be read gives a message and exit status 1, after the other files are read.

- Flexible Input: Reads from multiple files or standard input (`stdin`), making it perfect for use in command-line pipelines.

- Customizable String Length: Use the `-n` flag to specify the minimum character length to print.

- File Name Prefixing: Includes a `-f` option to print the source file's name before each string, just like the original.

- GNU Command Line: The options are read as GNU `strings` reads them: grouped (`-fn8`), after the files, abbreviated (`--print`), `-n` in octal or hexadecimal (`-n 010` is 8), with the same error messages and exit status.

- No Compilation Needed: As a shell script, there's no need for a compiler or build process. Just download and run.

## 🚀 Installation

1. Save the script as a file (e.g., strings.sh).

2. Make it executable:

   ```bash
   chmod +x strings.sh
   ```

3. (Optional) Move it to a directory in your PATH for system-wide access:

   ```bash
   sudo mv strings.sh /usr/local/bin/
   ```

## Usage

The command-line interface is designed to be familiar to users of the standard strings tool.

```text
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
```

### Examples

Extract strings from a binary file:

```bash
strings.sh /bin/ls
```

Process multiple files at once:

```bash
strings.sh file1.bin file2.bin
```

Read from stdin as part of a pipeline:

```bash
cat some_data.bin | strings.sh
```

Set a minimum string length of 8 characters (the same as `-n8`, `--bytes=8`, `-8` or `-n 010`):

```bash
strings.sh -n 8 /path/to/your/file
```

Print the filename before each extracted string:

```bash
strings.sh -f /bin/bash /bin/zsh
```

_Example Output:_

```bash
/bin/bash: /lib64/ld-linux-x86-64.so.2
/bin/bash: GCC: (GNU) 11.2.0
/bin/zsh: /lib64/ld-linux-x86-64.so.2
/bin/zsh: zsh
```

## Tests

```bash
sh tests/run.sh                    # with sh
sh tests/run.sh bash               # with another shell
sh tests/run.sh 'zsh --emulate sh' # a shell with its options
```

The suite also tries the other ways of reading the bytes (`od`, `perl`, `sed`) with the better tools hidden, and compares the output with the system's `strings -a` when it is GNU strings. It runs on every pull request to `main` that changes `strings.sh` or the tests, with sh, bash, dash, ksh, zsh and BusyBox sh.

## 🤝 Contributing

Contributions are welcome! If you have ideas for improvements or find a bug, please feel free to open an issue or submit a pull request.

## 📜 License

This project is licensed under the Apache 2.0 License. See the LICENSE file for details.
