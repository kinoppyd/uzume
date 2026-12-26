---
title: Uzume Live
globals:
  - component: picoruby-irb
    trigger: i
    lifecycle: suspend
---
--- {#start step=cover}
# Ruby Live

--- {#console step=first}
# 配列を動かす

配列を作り、各要素を2倍にしてみましょう。

- `a = [1, 2, 3]`
- `a.map { |n| n * 2 }`

::: irb
id: ruby
lifecycle: suspend
:::

+++ {#next}

**Esc** でスライド操作に戻ります。

--- {#sound step=listen}
# 声を可視化する

::: spectrogram
id: mic
source: microphone
:::

--- {#end step=finish}
# もう一度、試そう

**I** でどのページからでも IRB を呼び出せます。
