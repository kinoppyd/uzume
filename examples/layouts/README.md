# 23種類のレイアウト見本

[deck.md](deck.md) は、候補A〜Wを順番に1ページずつ試せる原稿です。リポジトリのルートで起動してください。

```sh
bin/uzume preview examples/layouts/deck.md
bin/uzume layouts examples/layouts/deck.md
bin/uzume export pdf examples/layouts/deck.md -o dist/layouts-pdf
```

初期表示は Ruby Swiss です。冒頭の `theme: ruby-swiss` を `theme: ruby-terminal` に変更すると、同じ内容を暗い配色で確認できます。どちらも M PLUS 1 と JetBrains Mono を同梱します。

## ページと原稿の対応

ページ区切りで `--- {layout=cover}` のように指定します。「自動」の行では、条件が一致すれば指定を省略できます。既存の `title` は見出しだけのページで従来どおり選ばれます。

| ページ | 名前 | 主な内容 | 選択 |
|---|---|---|---|
| A · 01 | `cover` | 見出しと、任意の登壇者名・イベント名・日付の段落 | 明示 |
| B · 02 | `section` | 章名の見出しと任意の章番号や副題 | 明示 |
| C · 03 | `body` | 通常の説明、ほかの型に当てはまらない内容 | 自動 |
| D · 04 | `message` | 短い見出しや段落を1〜2個 | 明示 |
| E · 05 | `ending` | 見出し、連絡先などの段落、任意の画像1枚。見本のQRコードはRuby公式サイトへのリンク | 明示 |
| F · 06 | `split` | 見出し、説明、コード・画像・部品のいずれか1つ | 自動 |
| G · 07 | `columns` | 見出し以外の各ブロックを横に並べる。複数のブロックを同じ列に置くときは各ブロックに `slot="left"`、`right`、`third`、`fourth` を指定 | 明示・直接配置 |
| H · 08 | `code` | コードブロック1つ | 自動 |
| I · 09 | `compare` | 変更前と変更後の2ブロック。順に `before`、`after` に配置 | 明示 |
| J · 10 | `terminal` | コマンドと出力を別々のコードブロックに記述。実行はしない | 明示 |
| K · 11 | `demo` | IRBまたはスペクトログラム1つ | 自動 |
| L · 12 | `image` | 単独の画像1枚を余白内に収める | 自動 |
| M · 13 | `fullscreen` | 単独の画像または動画を全面表示。縦横比に応じて端を切り取る | 明示 |
| N · 14 | `gallery` | 2枚以上の画像を空行で区切る | 自動 |
| O · 15 | `background` | 見出し、任意の本文と背景画像1枚 | 明示 |
| P · 16 | `diagram` | SVGやPNGの図1枚と任意の説明文 | 明示 |
| Q · 17 | `profile` | 名前の見出し、アイコン1枚、略歴 | 明示 |
| R · 18 | `agenda` | 目次のリスト。現在の章を `**強調**` する | 明示 |
| S · 19 | `quote` | `>` で始まる引用と任意の出典段落 | 自動 |
| T · 20 | `number` | 見出しに数値、本文にその意味 | 明示 |
| U · 21 | `timeline` | 時系列のリスト。各項目の先頭で日付を太字にする。演出の `::: timeline` とは別の機能 | 明示 |
| V · 22 | `table` | GFMの表を1つ | 自動 |
| W · 23 | `cards` | 箇条書きの各項目または個別の段落。太字はカードの見出し | 明示 |

## 配置の調整

````markdown
--- {layout=split ratio=4:8 margin=standard align=left variant=default}
# 変換を試す

値を2倍にします。

```ruby
[1, 2, 3].map { |n| n * 2 }
```
````

- 1920×1080で左右64px・上下48pxが既定の `narrow`、左右120px・上下80pxが `standard`。フッター用に下部に追加の領域を確保します。
- 2列の `split`、`compare`、`columns` で `ratio=3:9` から `9:3` まで合計12列で指定できます。ガターは32px。`split` の自動設定は本文とコード・画像で5対7、本文と部品で4対8です。
- `align=left`、`center`、`right` をページ単位で指定できます。コード内は常に左揃えです。
- `variant` は資料、ページ、ステップに指定できます。ステップでの変更は次のページまで継続します。選択肢は `default`、`emphasis`、`question`、`answer`、`warning`、`success`、`failure`、`aside`、`punchline`、`demo`、`summary` です。
- 動画には `layout=fullscreen` の本文に `<video controls src="assets/demo.mp4" poster="assets/poster.png"></video>` と記述します。動画とポスターは用意したファイルを指定してください。ページを離れると再生を停止します。静止画出力にはポスターを推奨します。
