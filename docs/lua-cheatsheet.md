# Lua String Formatting & Pattern Matching

A practical reference and tutorial for Lua 5.1–5.4, with Lua 5.1-compatible examples for Iguana integration development.

## Contents

- [String formatting](#1-string-formatting)
- [Nil handling and concatenation](#2-nil-handling-and-concatenation)
- [String operations](#3-string-operations)
- [Literals and escapes](#4-literals-and-escapes)
- [Date formatting](#5-date-formatting)
- [Pattern matching cheat sheet](#6-pattern-matching-cheat-sheet)
- [Pattern matching tutorial](#7-pattern-matching-tutorial)
- [Regex comparison](#8-regex-comparison)
- [Integration recipes](#9-integration-recipes)
- [Version compatibility](#10-version-compatibility)
- [Best practices and references](#11-best-practices-and-references)

## 1. String formatting

```lua
string.format(formatString, ...)
```

| Format | Purpose | Input | Output |
|---|---|---|---|
| `%s` | String | `"hello"` | `hello` |
| `%d`, `%i` | Signed integer | `123` | `123` |
| `%u` | Unsigned integer | `123` | `123` |
| `%f` | Fixed-point | `3.14` | `3.140000` |
| `%.2f` | Two decimals | `3.14159` | `3.14` |
| `%05d` | Zero padding | `42` | `00042` |
| `%10s` | Right alignment | `"cat"` | `       cat` |
| `%-10s` | Left alignment | `"cat"` | `cat       ` |
| `%.3s` | Limit string bytes | `"hello"` | `hel` |
| `%+d` | Explicit sign | `42` | `+42` |
| `% d` | Space for positive sign | `42` | ` 42` |
| `%q` | Quoted Lua literal | `"hello"` | `"hello"` |
| `%x`, `%X` | Hexadecimal | `255` | `ff`, `FF` |
| `%#x` | Hex with prefix | `255` | `0xff` |
| `%o` | Octal | `8` | `10` |
| `%e` | Scientific notation | `1500` | `1.500000e+03` |
| `%g` | Compact number | `3.14` | `3.14` |
| `%c` | Byte to character | `65` | `A` |
| `%%` | Literal percent | — | `%` |

Width is a minimum, not a maximum. Precision for `%s` limits bytes, not Unicode characters. `%q` is for Lua literals, not JSON, SQL or shell escaping.

```lua
local orgId = 1001
local fileName = string.format("ORG-%d_Report_%s.csv", orgId, os.date("%Y-%m-%d"))
local duration = string.format("%.3f seconds", 1.23456) -- 1.235 seconds
local percent = string.format("%.2f%%", 98.567) -- 98.57%
local row = string.format("%-15s %8d %10.2f", "Records", 42, 123.45)
```

## 2. Nil handling and concatenation

| Expression | Lua 5.1 result |
|---|---|
| `"ID: " .. 123` | `ID: 123` |
| `"ID: " .. nil` | Error |
| `string.format("%s", nil)` | Error |
| `string.format("%s", tostring(nil))` | `nil` (string) |
| `string.format("%s", value or "")` | Empty if nil or false; otherwise value must be string/number |
| `string.format("%d", nil)` | Error |
| `string.format("%d", tonumber(value) or 0)` | Zero if conversion fails |

`string.format` is not inherently nil-safe. Use explicit defaults only where semantically appropriate. `or` also replaces false; zero and empty strings are truthy in Lua.

```lua
local function asString(value)
   if value == nil then return "" end
   return tostring(value)
end

local msg = string.format("ORG=%s | DS=%s", tostring(orgId), tostring(dataSourceId))
```

### Optional path components

```lua
assert(orgId ~= nil and tostring(orgId) ~= "", "orgId is required")
local parts = {"/data/reports", tostring(orgId)}
if practiceId ~= nil and tostring(practiceId) ~= "" then
   parts[#parts + 1] = tostring(practiceId)
end
if dataSourceId ~= nil and tostring(dataSourceId) ~= "" then
   parts[#parts + 1] = tostring(dataSourceId)
end
local path = table.concat(parts, "/")
```

Use a dense array for `table.concat`; do not insert nil holes. Validate path components separately if they originate from untrusted input.

## 3. String operations

| Function | Purpose |
|---|---|
| `#s`, `s:len()` | Byte length |
| `s:sub(i,j)` | Inclusive substring, 1-based |
| `s:upper()`, `s:lower()` | Case conversion |
| `s:find(p, init, plain)` | Match positions and captures |
| `s:match(p, init)` | Match or captures |
| `s:gmatch(p)` | Iterator over matches |
| `s:gsub(p, r, n)` | Substitute; returns string and count |
| `s:reverse()` | Reverse bytes |
| `s:rep(n)` | Repeat string |
| `s:byte(i,j)` | Numeric byte values |
| `string.char(...)` | Build string from bytes |

```lua
local s = "ABCDEFGHIJ"
s:sub(1, 3)  -- ABC
s:sub(4)     -- DEFGHIJ
s:sub(-3)    -- HIJ
s:sub(1,-2)  -- ABCDEFGHI
```

Strings are byte sequences. UTF-8 characters may occupy multiple bytes; slicing or reversing can corrupt them. Case conversion is not Unicode-aware.

## 4. Literals and escapes

```lua
local a = "Hello"
local b = 'It\'s OK'
local c = [[Multiple lines
No escape processing]]
local d = [=[Contains [[brackets]]]=]
```

| Escape | Meaning |
|---|---|
| `\n` | Newline |
| `\r` | Carriage return |
| `\t` | Tab |
| `\\` | Backslash |
| `\"`, `\'` | Quotes |
| `\0` | NUL byte |
| `\ddd` | Decimal byte (up to three digits) |
| `\b`, `\f`, `\v`, `\a` | Backspace, form feed, vertical tab, bell |

Lua string escapes use backslash; Lua pattern escapes use `%`. Long-bracket literals do not process backslash escapes.

## 5. Date formatting

```lua
os.date("%Y-%m-%d")
os.date("%Y-%m-%d %H:%M:%S")
os.date("!%Y-%m-%dT%H:%M:%SZ") -- UTC ISO 8601
```

| Code | Meaning | Example |
|---|---|---|
| `%Y`, `%y` | Year | 2026, 26 |
| `%m`, `%d` | Month, day | 12, 02 |
| `%H`, `%I` | 24-hour, 12-hour | 13, 01 |
| `%M`, `%S` | Minute, second | 30, 00 |
| `%p` | AM/PM | PM |
| `%A`, `%B` | Weekday, month name | Wednesday, December |
| `%j` | Day of year | 336 |
| `!` prefix | UTC | — |

Without `!`, `os.date` uses the runtime's local timezone, which may differ from your workstation.

## 6. Pattern matching cheat sheet

### Character classes

| Pattern | Matches |
|---|---|
| `.` | Any byte, including newline |
| `%a` | Letter |
| `%d` | Digit |
| `%w` | Alphanumeric (not underscore) |
| `%s` | Whitespace |
| `%p` | Punctuation |
| `%l`, `%u` | Lowercase, uppercase |
| `%x` | Hex digit |
| `%c` | Control character |
| `%z` | NUL byte |
| `%g` | Printable non-space (5.2+) |
| `%D`, `%S`, `%W` | Inverse classes |
| `[abc]` | Any listed byte |
| `[^abc]` | Any byte not listed |
| `[A-Z0-9_]` | Explicit ranges and underscore |

Character classes can depend on locale. Use explicit ASCII ranges when the data format requires them.

### Quantifiers, captures and anchors

| Pattern | Meaning |
|---|---|
| `+` | One or more, greedy |
| `*` | Zero or more, greedy |
| `-` | Zero or more, minimal |
| `?` | Zero or one |
| `^`, `$` | Start, end of string |
| `(pattern)` | Capture substring |
| `()` | Capture current byte position |
| `%1` ... `%9` | Match previously captured substring |
| `%b()` | Balanced parentheses |
| `%b[]` | Balanced square brackets |
| `%f[set]` | Frontier into a character set (documented in 5.2+, available in standard 5.1) |

Quantifiers apply to individual character classes, not parenthesized groups. Lua has no regex alternation or general lookaround.

### Magic characters

```
^ $ ( ) % . [ ] * + - ?
```

Escape with `%`: `%.` literal dot, `%[` literal opening bracket, `%%` literal percent, `%-` literal hyphen.

## 7. Pattern matching tutorial

### Lesson 1 — Find versus match

```lua
local s = "MRN:123456"
local i, j = s:find("%d+") -- 5, 10
local mrn = s:match("%d+") -- "123456"
local missing = s:match("XYZ") -- nil
```

For a literal search, bypass patterns entirely:

```lua
local found = ("report.csv"):find(".csv", 1, true) -- 7
```

### Lesson 2 — Read a pattern from left to right

Pattern: `^MRN:%s*(%d+)$`

| Piece | Meaning |
|---|---|
| `^` | Start of string |
| `MRN:` | Literal prefix |
| `%s*` | Optional whitespace |
| `(%d+)` | Capture one or more digits |
| `$` | End of string |

```lua
("MRN: 00123"):match("^MRN:%s*(%d+)$") -- "00123"
("MRN: 00123X"):match("^MRN:%s*(%d+)$") -- nil
```

Anchors turn a substring search into a full-string shape check. Preserve identifiers as strings.

### Lesson 3 — Multiple captures

```lua
local year, month, day = ("2026-12-02"):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
-- "2026", "12", "02"
local last, first = ("Doe, John"):match("^([^,]+),%s*(.+)$")
-- "Doe", "John"
```

The date pattern validates shape only, not calendar validity.

### Lesson 4 — Greedy versus minimal

```lua
local s = "[one] [two]"
s:match("%[.*%]") -- "[one] [two]"
s:match("%[.-%]") -- "[one]"
s:match("%[[^%]]*%]") -- "[one]"
```

`.*` consumes as much as possible; `.-` consumes as little as needed. A negated class is often clearer when a delimiter is known.

### Lesson 5 — Iterate through matches

```lua
for value in ("a,b,c"):gmatch("[^,]+") do
   print(value)
end

for key, value in ("org=1001;status=active"):gmatch("([%w_]+)=([^;]+)") do
   print(key, value)
end
```

The comma example skips empty fields and does not parse quoted CSV. Use a proper CSV parser for production files.

### Lesson 6 — Substitute with gsub

```lua
local result, count = ("abc123"):gsub("%d", "#") -- "abc###", 3
local name = ("Doe, John"):gsub("^(.-),%s*(.+)$", "%2 %1") -- "John Doe"
local firstOnly = ("a-a-a"):gsub("a", "b", 1) -- "b-a-a"
local doubled = ("x=2;y=5"):gsub("%d+", function(n)
   return tostring(tonumber(n) * 2)
end) -- "x=4;y=10"
local translated = ("en es fr"):gsub("%w+", {en="Hello", es="Hola"})
-- "Hello Hola fr"
```

Replacement strings use `%1` for capture 1, `%0` for the entire match, and `%%` for literal percent. A replacement function returning nil or false keeps the original match.

### Lesson 7 — Boundaries, balanced pairs and backreferences

```lua
local s = "cat scatter cat"
local out = s:gsub("%f[%w]cat%f[%W]", "dog") -- "dog scatter dog"
local nested = ("x(a(b)c)y"):match("%b()") -- "(a(b)c)"
local repeated = ("abc-abc"):match("^(%a+)%-%1$") -- "abc"
local pos = ("abc123"):match("()%d+") -- 4
```

Frontiers match a position without consuming a byte. Balanced patterns handle nested delimiters, but are not full parsers for quoted or escaped syntax.

### Lesson 8 — Dynamic literal input

```lua
local function escapePattern(s)
   return (s:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"))
end
local needle = "file[1].csv"
local found = ("prefix file[1].csv"):find(needle, 1, true)
local replaced = ("file[1].csv"):gsub(escapePattern(needle), function()
   return "100% complete"
end)
```

A replacement function avoids interpreting percent characters in replacement data.

### Quick substitution recipes

| Goal | Expression |
|---|---|
| Remove digits | `s:gsub("%d", "")` |
| Keep digits | `s:gsub("%D", "")` |
| Remove letters | `s:gsub("%a", "")` |
| Remove punctuation | `s:gsub("%p", "")` |
| Remove whitespace | `s:gsub("%s", "")` |
| Collapse whitespace | `s:gsub("%s+", " ")` |
| Remove CR/LF | `s:gsub("[\r\n]", "")` |
| Remove balanced brackets | `s:gsub("%b[]", "")` |
| Remove balanced parentheses | `s:gsub("%b()", "")` |
| Trim both ends | `s:gsub("^%s+", ""):gsub("%s+$", "")` |

## 8. Regex comparison

| Regex (PCRE-style) | Lua pattern | Note |
|---|---|---|
| `\d+` | `%d+` | Digits |
| `\s*` | `%s*` | Whitespace |
| `\w+` | `[%w_]+` | Include underscore explicitly |
| `.*?` | `.-` | Minimal repetition |
| `\.` | `%.` | Literal dot |
| `\d{4}` | `%d%d%d%d` | No counted repetition |
| `(abc)` | `(abc)` | Capture |
| `\1` | `%1` | Backreference |
| `\bcat\b` | `%f[%w_]cat%f[^%w_]` | Word boundary approximation |
| `cat\|dog` (alternation operator) | Separate matches | No alternation |
| `(ab)+` | No direct equivalent | Group repetition unsupported |
| Lookahead/lookbehind | No general equivalent | Use Lua logic or frontier patterns |

Unlike typical regex defaults, Lua `.` matches newlines. Lua anchors apply to the whole string, not individual lines.

## 9. Integration recipes

### Nil-safe trim

```lua
local function trim(value)
   if value == nil then return "" end
   return (tostring(value):gsub("^%s+", ""):gsub("%s+$", ""))
end
```

Parentheses ensure only the string is returned, not the additional replacement count.

### Provider name cleanup

```lua
local providerName = "Jane Smith [100045]"
local cleaned = trim(providerName:gsub("%b[]", "")) -- Jane Smith
```

This removes all balanced bracketed segments; narrow the rule if brackets may contain meaningful name information.

### Phone normalization and MRN preservation

```lua
local phone = ("(412) 555-1234"):gsub("%D", "") -- 4125551234
local mrn = "0012345"
assert(mrn:match("^%d+$"), "Unexpected MRN format")
local padded = string.rep("0", math.max(0, 10 - #mrn)) .. mrn
-- 0000012345
```

Only enforce numeric MRNs or fixed widths if the source system requires them. Phone cleanup does not validate phone numbers or extensions.

### HTTP status, filenames and S3 keys

```lua
local code = tonumber(responseCode)
local success = code ~= nil and code >= 200 and code < 300 and code % 1 == 0

local fileName = string.format("ORG-%s_%s_%s.csv", tostring(orgId), reportType, os.date("%Y-%m-%d"))
assert(orgId ~= nil and tostring(orgId) ~= "", "Missing orgId")
assert(dataSourceId ~= nil and tostring(dataSourceId) ~= "", "Missing dataSourceId")
local s3Key = string.format("%s/%s/%s/%s", tostring(orgId), tostring(dataSourceId), os.date("%Y-%m-%d"), fileName)
```

Validate identifiers and routing before building keys. Do not use a stringified nil as a tenant identifier.

### Logging

```lua
local logMsg = string.format("ORG=%s | DS=%s | STATUS=%s", tostring(orgId), tostring(dataSourceId), tostring(status))
iguana.logInfo(logMsg) -- Iguana-specific API
```

Avoid logging patient identifiers, PHI, credentials or access tokens unless explicitly permitted by your security policy.

### Remove UTF-8 BOM

```lua
s = s:gsub("^\239\187\191", "")
```

### Escape a CSV field

```lua
local function csvEscape(value)
   local s = value == nil and "" or tostring(value)
   if s:find('[,"\r\n]') then
      s = '"' .. s:gsub('"', '""') .. '"'
   end
   return s
end
```

This escapes one comma-delimited field, not an entire CSV file. It does not mitigate spreadsheet formula injection.

### URL encode a path segment

```lua
local function encodeSegment(s)
   return (s:gsub("([^A-Za-z0-9%-%._~])", function(c)
      return string.format("%%%02X", string.byte(c))
   end))
end
local folder = encodeSegment("HCC Report") -- HCC%20Report
```

Encode each raw segment separately, preserving path separators between segments. Avoid double encoding and check whether the HTTP/SFTP client already encodes URLs.

### Practice exercises

1. Extract the numeric ID from `Patient/00123`.
2. Validate the shape of `2026-12-02`.
3. Extract the filename from `/data/reports/report.csv`.
4. Replace consecutive whitespace with one space.
5. Capture both fields from `ORG=1001`.

Answers:

```lua
("Patient/00123"):match("^Patient/(%d+)$")
("2026-12-02"):match("^%d%d%d%d%-%d%d%-%d%d$")
("/data/reports/report.csv"):match("([^/]+)$")
("a   b"):gsub("%s+", " ")
("ORG=1001"):match("^(%a+)=(%d+)$")
```

## 10. Version compatibility

| Feature | 5.1 | 5.2 | 5.3+ |
|---|---|---|---|
| Core string functions | Yes | Yes | Yes |
| `string.rep` separator | No | Yes | Yes |
| `\xHH`, `\z` escapes | No | Yes | Yes |
| `\u{...}` escape | No | No | Yes |
| `utf8` library | No | No | Yes |
| `string.pack/unpack` | No | No | Yes |
| Integer subtype, `//` | No | No | Yes |

```lua
print(_VERSION)
```

Lua 5.3+ integer formatting requires a value representable as an integer; do not rely on implicit truncation. Use explicit rounding or truncation as required. Embedded runtimes may provide additional extensions.

## 11. Best practices and references

- Use `string.format` for structured messages and filenames; `..` for simple concatenation; `table.concat` for dynamic lists.
- Validate required fields; do not silently default missing clinical or tenant identifiers.
- Use `find(..., 1, true)` for literal searches.
- Use anchors for full-string validation, and check for nil before using captures.
- Remember `gsub` returns two values.
- Use proper JSON, CSV, XML and SQL libraries rather than patterns to parse or construct complex formats.
- Keep byte-based operations away from Unicode-sensitive text unless explicitly intended.
- Test patterns against empty input, missing fields, malformed values and unexpected delimiters.

Official references:

- [Lua 5.1 string manipulation](https://www.lua.org/manual/5.1/manual.html#5.4)
- [Lua 5.4 string manipulation](https://www.lua.org/manual/5.4/manual.html#6.4)
- [Lua 5.4 patterns](https://www.lua.org/manual/5.4/manual.html#6.4.1)

**Scope:** Examples target standard Lua 5.1 unless otherwise marked. They have not been executed against your specific Iguana runtime. The guide is a practical reference, not a complete language specification.
