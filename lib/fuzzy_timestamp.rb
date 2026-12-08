# frozen_string_literal: true

require "date"
require_relative "fuzzy_timestamp/version"

# 精度が可変の日時。ISO 8601 の精度を落とした文字列1つで表す:
#
#   "2026"              年
#   "2026-03"           月
#   "2026-03-05"        日
#   "2026-03-05T14:30"  分 (時刻は分まで)
#   nil                 不明
#
# 精度は桁数そのものなので、日時と精度を別に持って食い違う、という状態がない。
# 文字列のまま並べると日時の順になり、粗い値はその期間の初めに来る ("2026" < "2026-03" < "2026-03-05")。
# タイムゾーンは持たない (その場所の時計の時刻)。
#
# 状態を持たない関数だけ。「今」は now: で受け取る (呼び出し側のタイムゾーンで決めるため)。
module FuzzyTimestamp
  FORMAT = /\A(\d{4})(?:-(\d{2})(?:-(\d{2})(?:T(\d{2}):(\d{2}))?)?)?\z/
  SEPARATOR = %r{[/.\-]}
  # 書かれた年。3〜4桁か、「年」が続く1〜2桁 (「9/5」は月日、「57」だけでは年と読まない)。4桁にそろえて保存する。
  YEAR = /(\d{3,4}|\d{1,2}(?=年))/
  # 末尾の時刻。「14:30」「14時」「14時30分」。日付とは空白か「T」で区切るか、「日」に続けて書く。
  TIME = /(?:\A|[\sT]|(?<=日))(\d{1,2})(?::(\d{2})|時(?:(\d{1,2})分)?)\z/
  WORDS = {
    "今日" => ->(today) { from_date(today) },
    "昨日" => ->(today) { from_date(today - 1) },
    "一昨日" => ->(today) { from_date(today - 2) },
    "おととい" => ->(today) { from_date(today - 2) },
    "今月" => ->(today) { today.strftime("%Y-%m") },
    "先月" => ->(today) { today.prev_month.strftime("%Y-%m") },
    "今年" => ->(today) { today.year.to_s },
    "去年" => ->(today) { today.prev_year.year.to_s },
    "昨年" => ->(today) { today.prev_year.year.to_s }
  }.freeze
  # label(nil) の「日付不明」と対になる書き方。空欄と同じく不明 (nil) として読む。
  UNKNOWN = %w[不明 日付不明].freeze
  # 元号。改元の日からが新しい元号で (改元の詔書・元号法)、前の元号はその前日までになる。
  # 明治は慶応4年1月1日に遡って改元した。明治5年までは旧暦だが、月日は書かれたまま西暦の年に付ける。
  Era = Data.define(:name, :abbreviation, :start)
  ERAS = [
    Era.new("明治", "M", Date.new(1868, 1, 1)),
    Era.new("大正", "T", Date.new(1912, 7, 30)),
    Era.new("昭和", "S", Date.new(1926, 12, 25)),
    Era.new("平成", "H", Date.new(1989, 1, 8)),
    Era.new("令和", "R", Date.new(2019, 5, 1))
  ].freeze
  ERA = /\A(#{ERAS.flat_map { |era| [ era.name, era.abbreviation ] }.join('|')})(\d{1,2}|元)(?!\d)/i

  module_function

  # 書かれた日時を読み取る。「2026/9/25」「2026年9月」「2026」「9/25」(今年)「20260925」「今日」「先月」
  # 「去年」、それに時刻を付けた「2026/9/25 14:30」「昨日 9:05」「14時」(今日) など。全角も読む。
  # 空か「不明」なら nil (不明)。読めないものは書いたまま返す (正しさは valid? で判定する)。
  # now: を省くと、今日を基準にする書き方 (「9/25」「昨日」「今年」「14:30」) は読めない扱いになる。
  def parse(text, now: nil)
    text = text.to_s.unicode_normalize(:nfkc).strip
    return if text.empty? || UNKNOWN.include?(text)

    today = now&.to_date
    time = TIME.match(text)
    date = time ? parse_date(text[0, time.begin(0)].strip, today) : parse_date(text, today)
    return date || text unless time

    date = today && from_date(today) if text[0, time.begin(0)].strip.empty?
    return text unless date && precision(date) == :day

    "#{date}T#{pad(time[1])}:#{pad(time[2] || time[3] || '0')}"
  end

  def parse_date(text, today)
    era = ERA.match(text)
    return from_era(era) if era
    return WORDS[text].call(today) if today && WORDS.key?(text)

    case text
    when /\A(\d{4})(\d{2})(\d{2})\z/ then join(Regexp.last_match(1), Regexp.last_match(2), Regexp.last_match(3))
    when /\A#{YEAR}年?\z/ then join(Regexp.last_match(1))
    when /\A#{YEAR}(?:#{SEPARATOR}|年)(\d{1,2})月?\z/ then join(Regexp.last_match(1), Regexp.last_match(2))
    when /\A#{YEAR}(?:#{SEPARATOR}|年)(\d{1,2})(?:#{SEPARATOR}|月)(\d{1,2})日?\z/
      join(Regexp.last_match(1), Regexp.last_match(2), Regexp.last_match(3))
    when /\A(\d{1,2})(?:#{SEPARATOR}|月)(\d{1,2})日?\z/
      join(today.year.to_s, Regexp.last_match(1), Regexp.last_match(2)) if today
    end
  end

  # 「令和元年5月1日」「H31.4.30」の元号と年を西暦の年に置き換えて読む。その元号の期間に掛からない日付は読めない。
  def from_era(match)
    index = ERAS.index { |era| [ era.name, era.abbreviation ].include?(match[1].upcase) }
    era, following = ERAS[index], ERAS[index + 1]
    year = era.start.year + (match[2] == "元" ? 0 : match[2].to_i - 1)
    value = parse_date("#{year}#{match.post_match}", nil)
    return unless value && valid?(value)

    year, month, day = value.split("-").map(&:to_i)
    first, last = Date.new(year, month || 1, day || 1), Date.new(year, month || -1, day || -1)
    value if last >= era.start && (following.nil? || first < following.start)
  end

  def from_date(date) = date.strftime("%Y-%m-%d")

  def from_time(time) = time.strftime("%Y-%m-%dT%H:%M")

  def valid?(value)
    return true if value.nil?

    match = FORMAT.match(value.to_s) or return false
    year, month, day, hour, minute = match.captures.map { |part| part&.to_i }
    return true unless month
    return (1..12).cover?(month) unless day
    return false unless Date.valid_date?(year, month, day)

    hour.nil? || ((0..23).cover?(hour) && (0..59).cover?(minute))
  end

  # :year / :month / :day / :minute。不明や読めない値は nil。
  def precision(value)
    match = FORMAT.match(value.to_s) or return
    return :minute if match[4]
    return :day if match[3]
    return :month if match[2]

    :year
  end

  def label(value)
    parts = parts(value)
    return "日付不明" unless parts[:year]

    date = [ "#{parts[:year].to_i}年", parts[:month] && "#{parts[:month]}月", parts[:day] && "#{parts[:day]}日" ].compact.join
    parts[:hour] ? "#{date} #{parts[:hour]}:#{format('%02d', parts[:minute].to_i)}" : date
  end

  # 入力欄に戻すときの書き方 ("2026/9/5 14:30")。読めない値は書いたまま。
  def input_value(value)
    parts = parts(value)
    return value.to_s unless parts[:year]

    date = parts.values_at(:year, :month, :day).compact.join("/")
    parts[:hour] ? "#{date} #{parts[:hour]}:#{format('%02d', parts[:minute].to_i)}" : date
  end

  # 年・月・日・時・分 (先頭の 0 は落とす。年だけは4桁のまま: 入力欄に戻して読み直せるように)。無い部分は nil。
  def parts(value)
    captures = FORMAT.match(value.to_s)&.captures || []
    year, *rest = captures
    %i[year month day hour minute].zip([ year, *rest.map { |part| part&.to_i&.to_s } ]).to_h
  end

  def join(year, *rest) = [ year.rjust(4, "0"), *rest.map { |part| pad(part) } ].join("-")

  def pad(part) = part.to_s.rjust(2, "0")
end
