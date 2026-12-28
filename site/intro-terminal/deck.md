---
theme: ruby-terminal
---
--- {#stairs layout=columns}
# Rubyで星の階段を描く

```ruby
5.times do |i|
  n = i + 1
  puts "★" * n
end
```
{: #stars filename="stars.rb" highlight="2"}

- ★
- ★★
- ★★★
- ★★★★
- ★★★★★
{: #output}

::: timeline
200ms output fade-up 320ms unit=item stagger=150ms
:::

+++ replace(stars) {transition=morph duration=850}

```ruby
5.times do |i|
  puts "★" * (i + 1)
end
```
{: filename="stars.rb" highlight="2"}

--- {#down layout=columns transition=wipe}
# 逆向きにするには？

```ruby
5.times do |i|
  puts "★" * (5 - i)
end
```
{: filename="stars.rb" highlight="2"}

- ★★★★★
- ★★★★
- ★★★
- ★★
- ★
{: #output}

::: timeline
200ms output fade-up 320ms unit=item stagger=150ms
:::

--- {#try transition=slide}
# PicoRubyで試そう

右のIRBに入力して<br>**Enter** で実行。

`"★" * 3`

::: irb
id: stars
:::
