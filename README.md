# fuzzy_timestamp

Timestamps whose precision varies — a year, a month, a day, or a minute, or unknown — stored as
**one reduced-precision ISO 8601 string**.

| value | precision | label |
|---|---|---|
| `"2026"` | year | 2026年 |
| `"2026-03"` | month | 2026年3月 |
| `"2026-03-05"` | day | 2026年3月5日 |
| `"2026-03-05T14:30"` | minute | 2026年3月5日 14:30 |
| `nil` | unknown | 日付不明 |

- **The precision is the length of the string**, so a value and its precision can never disagree
  (there is no separate precision column to keep in sync).
- **Sorting the strings sorts the timestamps.** A coarser value sits at the start of its period:
  `"2026" < "2026-03" < "2026-03-05" < "2026-03-05T09:05"`. In SQL, `ORDER BY ... DESC` puts `NULL`
  (unknown) last in SQLite.
- **No time zone.** Times are wall-clock times of wherever it happened.
- Pure Ruby, stateless functions, no dependencies. Labels and parsing are Japanese.

## Usage

```ruby
require "fuzzy_timestamp"

FuzzyTimestamp.parse("2026/3/5 14:30", now: Time.now)  # => "2026-03-05T14:30"
FuzzyTimestamp.parse("2026年3月", now: Time.now)       # => "2026-03"
FuzzyTimestamp.parse("昨日 9:05", now: Time.now)        # => e.g. "2026-09-24T09:05"
FuzzyTimestamp.parse("", now: Time.now)                 # => nil (unknown; so is "不明")
FuzzyTimestamp.parse("あした", now: Time.now)           # => "あした" (unreadable; valid? rejects it)
FuzzyTimestamp.parse("令和元年5月1日")                   # => "2019-05-01"
FuzzyTimestamp.parse("昨日")                             # => "昨日" (no now:, so unreadable)

FuzzyTimestamp.valid?("2026-02-30")                     # => false
FuzzyTimestamp.precision("2026-03")                     # => :month
FuzzyTimestamp.label("2026-03-05T14:30")                # => "2026年3月5日 14:30"
FuzzyTimestamp.input_value("2026-03-05T14:30")          # => "2026/3/5 14:30"
FuzzyTimestamp.from_time(Time.now)                      # => e.g. "2026-09-25T10:00"
```

`parse` reads `2026/9/25`, `2026-9-25`, `2026.9.25`, `2026年9月25日`, `20260925`, `2026/9`, `2026年9月`,
`2026`, `9/25` (this year), full-width characters, the words `今日` `昨日` `一昨日` `今月` `先月` `今年` `去年`,
and a time after a day: `14:30`, `14時`, `14時30分` (`14:30` alone means today).

It also reads Japanese era years (和暦): `明治` `大正` `昭和` `平成` `令和`, the abbreviations `M` `T` `S` `H` `R`,
and `元年`, as in `令和元年5月1日`, `H31.4.30`, `S50年3月`. Only the year is converted; the value is stored
in the Western calendar as usual. A new era starts on the day of the change, so `平成31年4月30日` and
`令和元年5月1日` read, while `平成31年5月1日` and `令和元年4月30日` are unreadable.

Years below 1000 are stored with four digits (`794年10月22日` → `"0794-10-22"`), so the strings still
sort, and `label` drops the leading zeros (`794年10月22日`). A year of one or two digits needs `年`
(`57年` → `"0057"`): `57` alone is unreadable, and `9/5` is still a month and a day.

Pass `now:` in your application's time zone (e.g. `Time.current` in Rails).

**`now:` is optional since 0.2.0.** Without it, input that depends on today is unreadable: a date
without a year (`9/25`), the words (`今日` `昨日` `今年` …), and a time alone (`14:30`). They come back
as written, the same as any unreadable input, so `valid?` rejects them instead of silently reading
them as this year. Omit `now:` where entries are mostly about the past (archives, old documents);
pass it for forms where "昨日" is a natural thing to type. Calls that pass `now:` behave as before.

## License

MIT
