---
title: Uzume
---
--- {#start step=cover}
# Uzume

--- {#steps step=first}
# Rubyの配列

- 数値を3つ並べます。

+++ {#code}

```ruby
numbers = [1, 2, 3]
```
{: #example}

+++ replace(example) {#double}

```ruby
numbers = [1, 2, 3]
numbers.map { |n| n * 2 }
# => [2, 4, 6]
```

+++ remove(example) {#hide}

+++ reset {#result}

# 元の配列はどうなる？

`map` は新しい配列を返します。

--- {#summary step=end}
# まとめ

- `map` は各要素に同じ処理を適用する
- 元の配列は変わらない
