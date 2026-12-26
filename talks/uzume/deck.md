---
title: Rubyで作ったスライドで、Rubyを動かす
globals:
  - component: picoruby-irb
    trigger: i
    lifecycle: suspend
---
--- {#opening}
# Rubyで作った<br>スライドで、<br>Rubyを動かす

--- {#question pdf=vote,map}
# 戻り値はどっち？

```ruby
a = [1, 2, 3]
a.each { |n| n * 2 }
```
{: #example}

+++ {#vote}

`[1, 2, 3]` と `[2, 4, 6]` で挙手をお願いします。

+++ replace(example) {#map}

```ruby
a = [1, 2, 3]
a.map { |n| n * 2 }
```

--- {#try}
# 手元で試す

**I** で開き、式のボタンで一行ずつ挿入して **Enter** で実行します。

```ruby
a = [1, 2, 3]
a.each { |n| n * 2 }
a.map { |n| n * 2 }
a
```
{: irb-lines="i"}

**Esc** でスライドに戻ります。

--- {#answer}
# 最後の a はどうなった？

`each` は、呼び出し元の配列を返します。

`map` は、ブロックの結果を集めた新しい配列を返します。

+++ {#original}

この例では元の配列は **どちらもそのまま** です。

--- {#source}
# 原稿のどこに仕掛けがある？

```yaml
globals:
  - component: picoruby-irb
    trigger: i
    lifecycle: suspend
```

もう一度 **I** を押して、`a` を入力してみてください。

--- {#browser}
# 公開後も実験できる理由

- ビルド時にRubyが各ステップのHTMLを生成します。
- 閲覧時にブラウザがPicoRuby.wasmを実行します。
- 変数はそれぞれのブラウザの対話画面に残ります。

+++ {#reader}

公開ページを初めて開いた人は、`a = [1, 2, 3]` から始められます。

--- {#challenge}
# 次は、何を返すでしょう？

```ruby
[1, 2, 3].map { |n| n > 1 }
```
{: irb="i"}

**I** を押して、予想を確かめてください。
