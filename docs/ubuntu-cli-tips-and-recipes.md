# Ubuntu and Linux CLI Tips and Recipes

Copy-ready Bash commands for file handling, data inspection, transfers, and service troubleshooting. Run the examples from the relevant working directory. Replace example filenames, usernames, hosts, ports, and service names before running them.

- [Shell basics](#shell-basics)
- [Find files and check disk usage](#find-files-and-check-disk-usage)
- [Copy, move, and rename files](#copy-move-and-rename-files)
- [Search and sample data](#search-and-sample-data)
- [Archive and extract files](#archive-and-extract-files)
- [SSH, SCP, SFTP, and rsync](#ssh-scp-sftp-and-rsync)
- [Permissions and ownership](#permissions-and-ownership)
- [Services, logs, ports, and jobs](#services-logs-ports-and-jobs)

## Shell basics

| Task | Command |
| --- | --- |
| Show the current directory | `pwd` |
| List entries with details, including hidden entries | `ls -lah` |
| Return to the previous directory | `cd -` |
| Locate a command on your path | `command -v rsync` |
| Read command help | `find --help` or `man find` |
| Page through a file | `less -- app.log` |
| Show the last 100 lines and follow log rotation | `tail -n 100 -F -- app.log` |

Quote paths that contain spaces, as in `ls -ld -- './Daily Exports'`. Quote a glob passed to `find -name` so that `find` receives the pattern. Use `--` where supported to mark the end of options and safely handle names starting with a dash.

Examples using `rg`, `zip`, `unzip`, `rsync`, or `lftp` may need extra packages. On Ubuntu, install the ones you need with APT.

```bash
sudo apt install ripgrep zip unzip rsync lftp
```

## Find files and check disk usage

```bash
# Find CSV files recursively, ignoring extension case
find ./incoming -type f -iname '*.csv' -print

# List files modified on a calendar day in the server's time zone
find ./incoming -type f \
  -newermt '2026-01-14 23:59:59.999999999' \
  ! -newermt '2026-01-15 23:59:59.999999999' -print

# Count CSV files at the top level, even if names contain newlines
find ./incoming -maxdepth 1 -type f -name '*.csv' -printf '.' | wc -c

# Show free space and inode usage on the filesystem containing this directory
df -h .
df -i .

# Rank space used by immediate subdirectories and files on the same filesystem
du -ahx --max-depth=1 . | sort -hr | head -n 20

# Show the 20 largest files by logical size in bytes
find ./incoming -type f -printf '%s\t%p\0' |
  sort -z -nr | head -z -n 20 | tr '\0' '\n'
```

`-newermt` uses a strict “newer than” comparison. The two boundaries include files modified at any time on January 15, including exactly at midnight. Linux creation time depends on filesystem support. Run `stat -- ./incoming/report.csv` to see whether a `Birth` timestamp is available.

## Copy, move, and rename files

Run the preview first, check the matches, then run the copy or move you intend.

```bash
# Preview top-level CSV files
find ./incoming -maxdepth 1 -type f -name '*.csv' -print

# Copy matching files, prompting before overwrites
mkdir -p -- ./review
find ./incoming -maxdepth 1 -type f -name '*.csv' \
  -exec cp -iv -t ./review -- {} +

# Move files matching a date in the filename
mkdir -p -- ./archive/2026-01-15
find ./incoming -maxdepth 1 -type f -name '*20260115*' \
  -exec mv -iv -t ./archive/2026-01-15 -- {} +

# Rename a directory, prompting if the new name already exists
mv -iT -- './Daily Exports' ./daily-exports
```

To move everything in the current directory into a new subdirectory, preview the top-level entries first. This includes dotfiles and skips the destination itself.

```bash
mkdir -- ./archive &&
  find . -mindepth 1 -maxdepth 1 ! -name archive -print

# After checking the list
find . -mindepth 1 -maxdepth 1 ! -name archive \
  -exec mv -iv -t ./archive -- {} +
```

## Search and sample data

```bash
# Search logs recursively for errors, with line numbers
rg -in --glob '*.log' 'error|timeout' ./logs

# Search for a literal string
rg -n -F -- 'status=failed' ./logs

# List text files where none of the patterns match
# patterns.txt contains one regex per line. An empty line matches every line.
rg --files-without-match --glob '*.txt' -f patterns.txt ./exports

# Inspect the first 20 lines or the last 50 lines
head -n 20 -- app.log
tail -n 50 -- app.log
```

By default, `rg` skips hidden and ignored files. Add `--hidden --no-ignore` when you need to include both, and keep the search rooted in the directory you intend to inspect.

For CSV exports, this Python recipe keeps the header and up to 30 data records. It handles quoted commas and quoted line breaks and reads only as much of the source as it needs. Change `delimiter` to `'|'` for pipe-delimited files. The output is created only if the filename is available.

```bash
python3 - <<'PY'
import csv
from itertools import islice

delimiter = ','
with open('input.csv', encoding='utf-8-sig', newline='') as source:
    rows = csv.reader(source, delimiter=delimiter)
    with open('sample.csv', 'x', encoding='utf-8', newline='') as output:
        writer = csv.writer(output, delimiter=delimiter)
        writer.writerows(islice(rows, 31))
PY
```

## Archive and extract files

```bash
# Create and list a compressed tar archive
tar -czf exports.tar.gz -- ./exports
tar -tzf exports.tar.gz

# Extract into a new directory
mkdir -- ./restored && tar -xzf exports.tar.gz -C ./restored

# Create and inspect a ZIP archive
zip -r exports.zip ./exports
unzip -l exports.zip
unzip -t exports.zip

# Extract without replacing existing files
unzip -n exports.zip -d ./restored-zip
```

Use a fresh archive filename when packaging a snapshot. Running `zip -r` against an existing archive can leave old entries in the archive.

## SSH, SCP, SFTP, and rsync

Run the SCP and rsync commands from the machine where `./downloads` or `./uploads` lives. The remote hostname and user below are examples.

```bash
ssh operator@files.example.com

# Pull one remote file, then pull a directory recursively
mkdir -p -- ./downloads
scp operator@files.example.com:/srv/exports/report.csv ./downloads/
scp -r operator@files.example.com:/srv/exports ./downloads/

# Push a local file
scp ./uploads/report.csv operator@files.example.com:/srv/incoming/
```

Run `sftp operator@files.example.com` to open an interactive session, then enter these commands at the SFTP prompt.

```text
pwd
lpwd
lcd ./downloads
cd /srv/exports
ls
get *.csv
get -R batch
bye
```

`pwd` shows the remote directory and `lpwd` shows the local directory. For a recurring pull where only missing local files should be copied, use rsync when the server supports SSH and has rsync installed. The dry run lists planned changes. Remove `--dry-run` to transfer. `--ignore-existing` also skips local files left incomplete by another tool.

```bash
rsync -avih --dry-run --ignore-existing \
  operator@files.example.com:/srv/exports/ ./downloads/
```

The trailing slash on `exports/` copies the contents into `downloads/`. Omitting the slash adds an `exports` directory under the existing `downloads/` directory. For an SFTP-only server, use interactive `sftp` or a client such as `lftp` with an `sftp://` URL.

## Permissions and ownership

```bash
# Inspect permissions on the file and every directory in its path
namei -l /srv/incoming/report.csv

# Give an existing group read access to one file
sudo chgrp -- app-team /srv/incoming/report.csv
sudo chmod g+r -- /srv/incoming/report.csv

# Let members of an existing group collaborate in an upload directory
sudo chgrp -- app-team /srv/incoming
sudo chmod 2770 -- /srv/incoming
```

`2770` gives the owner and group full directory access and sets the setgid bit. New entries created in the directory inherit its group. Group read or write access on files depends on the creating program, its umask, or default ACLs. A file renamed into the directory on the same filesystem keeps its original group and mode. To open a file, a user also needs execute permission on every parent directory.

## Services, logs, ports, and jobs

```bash
# List running services and inspect one service
systemctl list-units --type=service --state=running
systemctl status example-app.service --no-pager

# Read the last hour of journal entries for the service
sudo journalctl -u example-app.service --since '1 hour ago' --no-pager

# Show warning and higher-priority entries from the current boot
sudo journalctl -b -u example-app.service -p warning --no-pager

# Follow new log entries for the service
sudo journalctl -u example-app.service -f

# List listening TCP and UDP sockets with process details
sudo ss -lntup

# Identify the process listening on TCP port 8080
sudo ss -lntp 'sport = :8080'

# Show a live view of process activity
top
```

Use `Ctrl+C` to stop following logs. Use `q` to leave `top`. When troubleshooting a service, check its status, read its recent logs, then confirm whether it is listening on the expected port.

```bash
# List jobs in this shell and bring job 1 to the foreground
jobs -l
fg %1
```

A job suspended with `Ctrl+Z` appears in `jobs -l`. Use `bg %1` to resume it in the background, or use `fg %1` followed by `Ctrl+C` to interrupt a foreground command. Replace `1` with the job number shown by your shell.
