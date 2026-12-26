---
title: Uzume  /  Layouts
theme: ruby-swiss
---
--- {#cover layout=cover}
# スライドの中で<br>Rubyを動かす

Uzume　／　レイアウト見本集

kinoppyd

--- {#section layout=section}
# ブラウザとRuby

01　／　実行のしくみ

--- {#body}
# ひとつの原稿、ふたつの使い方

- 登壇中は手元のブラウザで操作する
- 公開後は読者のブラウザで動かせる
- どちらも同じMarkdownから作る

--- {#message layout=message variant=question}
# 値を変えたら、<br>どうなる？

--- {#ending layout=ending}
# 次は、手元で。

Ruby公式サイト

ruby-lang.org

![Ruby公式サイトのQRコード](assets/ruby-qr.svg)

--- {#split}
# 配列の要素を変換する

**map** はブロックの戻り値を集めて新しい配列を作ります。

```ruby
a = [1, 2, 3]
a.map { |n| n * 2 }
# => [2, 4, 6]
```

--- {#columns layout=columns}
# 発表の流れ

**01**　書く

**02**　動かす

**03**　届ける

--- {#code}
# 二乗の一覧を作る

```ruby
def squares(numbers)
  numbers.map { |n| n * n }
end

squares([2, 3, 5, 7])
# => [4, 9, 25, 49]
```

--- {#compare layout=compare}
# 戻り値を直接使う

```ruby
result = []
a.each do |n|
  result << n * 2
end
```

```ruby
result = a.map { |n| n * 2 }
```

--- {#terminal layout=terminal}
# ターミナルで試す

```sh
$ ruby -e 'p [1, 2, 3].map { |n| n * 2 }'
```

```
[2, 4, 6]
```

--- {#demo variant=demo}
# PicoRubyで試してみよう

::: irb
id: playground
lifecycle: suspend
:::

--- {#image}
# 要素をひとつずつ変換する

![入力と出力](assets/map.svg)

--- {#fullscreen layout=fullscreen}
![赤と黒のグリッド](assets/grid.svg)

--- {#gallery}
# 同じ規則、違う並べ方

![斜線](assets/grid.svg)

![円](assets/circles.svg)

![階段](assets/steps.svg)

--- {#background layout=background}
# コードで描く。

繰り返しが模様になる。

![円のパターン](assets/circles.svg)

--- {#diagram layout=diagram}
# 実行までの経路

![MarkdownからHTMLを経てブラウザへ](assets/flow.svg)

ビルドは手元で。式の評価は閲覧者のブラウザで。

--- {#profile layout=profile}
# kinoppyd

![プロフィール用の図形](assets/steps.svg)

Rubyist

今日のテーマは Ruby と WebAssembly です。

--- {#agenda layout=agenda}
# 今日の話

- Markdownで原稿を書く
- **ブラウザでRubyを動かす**
- 公開後の体験を設計する

--- {#quote}
> 発表後も、スライドで遊べるようにしたい。

Uzume の設計目標

--- {#number layout=number}
# 23

選べる標準レイアウト

--- {#timeline layout=timeline}
# Uzumeの歩み

- **01**　Markdownの解析とプレビュー
- **02**　PicoRubyの組み込み
- **03**　Web公開とPDF出力
- **04**　ライブコメントと単体配布

--- {#table}
# 形式ごとの違い

| 出力 | 目的 | 操作 |
|---|---|---|
| HTML | 登壇・公開 | ステップ移動と実演 |
| PDF | 配布 | ページ移動 |
| PNG | 引用 | 静止画 |

--- {#cards layout=cards}
# 自分で試すための三つの操作

- **開く** I で対話画面を開く
- **動かす** 式を入力し Enter
- **戻る** Esc で閉じる
