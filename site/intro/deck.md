---
theme: ruby-swiss
---
# Uzumeの機能

**Markdown** で原稿を書くと、
自動でレイアウトします。

+++

この行は `+++` で追加しました。
{: enter="chars" duration="750"}

--- {#dots layout=columns transition=slide duration=550}
# ひと文字ずつ動かす

**7個** ずつ、**6行**。<br>ドットは全部でいくつ？
{: #question}

- ●●●●●●●
- ●●●●●●●
- ●●●●●●●
- ●●●●●●●
- ●●●●●●●
- ●●●●●●●
{: #dots}

::: timeline
350ms dots zoom 280ms unit=char stagger=24ms
1150ms question fade-up 480ms
:::

--- {#code transition=wipe duration=500}
# Rubyで数える

**3行目** に注目。<br>計算結果を変数に入れるか、<br>そのまま表示するか。

```ruby
rows = 6
cols = 7
dot_count = rows * cols
puts dot_count
```
{: #calc filename="dots.rb" highlight="3"}

::: timeline
350ms calc fade-up 360ms unit=line stagger=120ms
:::

+++ replace(calc) {transition=morph duration=900}

```ruby
rows = 6
cols = 7
puts rows * cols
```
{: filename="dots.rb" focus="3"}

--- {#ruby transition=zoom duration=520}
# その場で実行する

右のIRBで `6 * 7` と入力して
**Enter** を押してください。

::: irb
id: try
:::

--- {#web transition=fade duration=550}
# Webで公開する

読者も同じコードを試せます。

+++ {transition=morph}

発表中の**コメント**も再生できます。
{: enter="fade-up"}
