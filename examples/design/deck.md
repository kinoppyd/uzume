---
title: Ruby in Motion
theme: ruby-swiss
globals:
  - component: irb
    trigger: i
    lifecycle: suspend
  - component: spectrogram
    trigger: m
    display: footer
---
--- {#source step=code layout=code}
# ブロックで模様を描く

```ruby
def tiles(count)
  Array.new(count) { |i| (i + 1) * 8 }
end

tiles(3)
```
{: filename="app/models/pattern.rb" highlight="2" irb="i"}

--- {#patterns step=all layout=gallery}
# 3つのパターン

![ストライプ](assets/grid.svg)
{: #stripe caption="01   斜線" decorate="frame"}

![同心円](assets/circles.svg)
{: #circle caption="02   同心円"}

![階段](assets/steps.svg)
{: #steps caption="03   階段"}

+++ {#first zoom=stripe}
+++ {#second zoom=circle}
+++ {#third zoom=steps}
+++ {#back zoom=none}

--- {#erb layout=code scheme=dark}
# Railsのビューで繰り返す

```erb
<% tiles(3).each do |size| %>
  <%= tag.div class: "tile-#{size}" %>
<% end %>
```
{: filename="app/views/patterns/show.html.erb" start="12" focus="13"}

--- {#console layout=demo}
# 配列を試す

::: irb
id: session
lifecycle: suspend
:::
