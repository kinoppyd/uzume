---
title: Ruby のブロック
description: 同じ処理を、二つの書き方で。
ogp: {slide: loop, step: braces}
animation:
  duration: 620
---
--- {#cover}
# Ruby のブロック

--- {#loop step=first}
# 一つずつ、取り出す {#title}

配列の要素を順番に表示します。
{: #intro}

```ruby
xs = %w[red blue]
xs.each do |x|
  puts x.upcase
end
```
{: #sample}

::: timeline
0ms title fade 300ms
180ms intro fade-up 400ms
480ms sample zoom 420ms
:::

+++ replace(sample) {#braces}

```ruby
xs = %w[red blue]
xs.each { |x| puts x.upcase }
```

+++ {#result}

**RED** と **BLUE** が表示されます。
{: enter="fade-up"}

--- {#end transition=fade}
# 書き方が変わっても、結果は同じ。

短い処理なら、波括弧で一行に。
{: #tip}

::: timeline
300ms tip chars 800ms
:::
