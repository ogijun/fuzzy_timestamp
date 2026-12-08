# Changelog

## 0.2.0

### Changed

- **`parse` takes `now:` as optional.** Without `now:`, input that depends on today is unreadable and
  comes back as written, the same as any other unreadable input, so `valid?` rejects it: a date
  without a year (`9/25`, `9月25日`), the words `今日` `昨日` `一昨日` `今月` `先月` `今年` `去年`, and a time
  alone (`14:30`, `14時`). This keeps a missing `now:` from reading old material as this year.
  Calls that pass `now:` behave as before; 0.1.x required it.

### Added

- `parse` reads Japanese era years (和暦): `明治` `大正` `昭和` `平成` `令和`, `M` `T` `S` `H` `R`, and `元年`
  (`令和元年5月1日`, `H31.4.30`, `S50年3月`). Only the year is converted; storage is unchanged. A new era
  starts on the day of the change (大正 1912-07-30, 昭和 1926-12-25, 平成 1989-01-08, 令和 2019-05-01);
  a date outside its era, such as `平成31年5月1日`, is unreadable.
- `parse` reads years below 1000 and stores them with four digits (`794年` → `"0794"`). A year of one
  or two digits needs `年`.

### Fixed

- `label` drops the leading zeros of a year below 1000 (`794年`, not `0794年`).

## 0.1.1

- `parse` reads `不明` and `日付不明` as unknown (`nil`).

## 0.1.0

- First release.
