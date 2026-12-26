---
title: 小さな変換をつなぐ
description: Ruby と JavaScript で、同じデータを整える
animation:
  duration: 1100
  backward: reverse
ogp: {slide: ruby, step: after}
---
--- {#cover step=title}
# 小さな変換をつなぐ

--- {#story step=idea}
# 名前の表記をそろえる {#title}

**前後の空白**を取り、英字を**大文字**にします。
{: #goal}

- 入力は `"  Ruby  "`
- 空白を取ると `"Ruby"`
- 大文字に変えると `"RUBY"`
{: #steps}

::: timeline
0ms title wipe 550ms
350ms goal fade-in 220ms unit=char stagger=45ms
1500ms steps fade-up 480ms unit=item stagger=480ms
:::

--- {#ruby step=before}
# Ruby {#language}

まず、二つの処理を別々に書きます。
{: #caption}

```ruby
name = "  Ruby  "
clean = name.strip
puts clean.upcase
```
{: #source}

::: timeline
0ms language focus-in 500ms
150ms caption fade-in 300ms unit=word stagger=70ms
600ms source reveal 450ms unit=line stagger=280ms
:::

+++ replace(source) {#after}

```ruby
name = "  Ruby  "
puts name.strip.upcase
```

+++ replace(caption) {#explain}

`name.strip` の結果に続けて `upcase` を呼びます。

--- {#js step=before}
# JavaScript {#language}

途中の変数を省いてみましょう。
{: #caption}

```js
const name = "  Ruby  ";
const clean = name.trim();
console.log(clean.toUpperCase());
```
{: #source}

+++ replace(source) {#after}

```js
const name = "  Ruby  ";
console.log(
  name.trim().toUpperCase()
);
```

--- {#out step=answer}
# RUBY {#result}

::: timeline
0ms result zoom 500ms
650ms result pulse 800ms
:::
