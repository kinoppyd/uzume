# デザインシステムを試す

プロジェクトのルートで `npm ci` 済みなら、次のコマンドで[デモ原稿](deck.md)を開けます。

```sh
bin/uzume preview examples/design/deck.md --port 3102
```

[プレビュー](http://127.0.0.1:3102/)の最初のページで **I** を押し、挿入ボタンで原稿のコードを取り込んでください。実行すると `[8, 16, 24]` が返ります。`"ruby".up` と入力すると補完候補とシグネチャが現れます。**Esc** で候補を閉じ、もう一度押すとスライドに戻ります。

2ページ目では好きな画像をクリックして拡大できます。**→** で進むと、原稿の指定順に1枚ずつ拡大し、最後に一覧に戻ります。3ページ目ではERBと配色の切り替えを、4ページ目では埋め込みIRBを確認できます。履歴は共有されますが、最初のページで定義したメソッドは埋め込みIRBでは未定義です。

**M** でフッターのマイクを開始・停止できます。公開版では音声バーのクリック・タップでも操作できます。音声入力は開始操作とブラウザの許可があった場合だけ有効になります。別のページへ進んでも入力が続きます。発表が終わったら **Shift + M** ですべてのマイクを停止してください。

## テーマと設定の優先順位

`themes/default/design.yml` → `themes/ruby-terminal/design.yml`（Terminal利用時）→ 原稿と同じディレクトリの `design.yml` → フロントマターの `design` の順に上書きします。`tokens` はキーごとに引き継ぎ、CSSカスタムプロパティに変換します。レイアウトの追加と個別のCSSは従来どおり `layouts/` と `styles/` で管理します。

```yaml
---
theme: ruby-terminal
design:
  scheme: dark
  header: auto
  numbers: true
  wrap: true
  copy: true
  decoration: none
  zoom: true
  prompt: "picoruby>"
  continuation: "|"
  tokens:
    color-accent: "#ff726b"
    zoom-duration: 240ms
    zoom-ease: cubic-bezier(.2,.75,.25,1)
    irb-radius: 12px
---
```

配色は `light`、`dark`、OS連動の `auto` から選びます。Ruby Swiss はライト、Ruby Terminal はダークが標準です。`--- {scheme=dark}` や `+++ {scheme=light}` でも変更できます。ステップ固有の指定はそのステップだけに適用します。

## コード

コードフェンスの直後に属性行を書きます。ファイル名、言語、行番号などの装飾はコピーやIRBへの挿入に含めません。

````markdown
```erb
<%= current_user.name %>
```
{: filename="app/views/users/show.html.erb" start="15" highlight="15"}
````

| 属性 | 指定方法 |
|---|---|
| `filename` / `file` | ファイル名。言語指定がない場合は拡張子や Gemfile、Rakefile などから推定 |
| `header` | `auto` はタイトル・ファイル名を優先し、両方なければ言語を表示。`none`、`file`、`language`、`both` も指定可能 |
| `title` / `caption` | 見出しのテキスト |
| `numbers` / `start` | 行番号の表示と先頭番号。既定は `true` と `1` |
| `highlight` / `focus` | 表示行番号で `2,5-7` のように指定。`focus` は範囲外を薄く表示 |
| `wrap` / `fit` | 折り返し・自動縮小。意図的にはみ出させるときは両方を `false` にする |
| `copy` | コピーボタンの表示。クリップボードAPIの利用にはブラウザの許可等が必要 |

Shikiをビルド時だけ使用し、GitHub Light / Dark の両方を埋め込みます。未対応言語はテキスト表示になります。Ruby、ERB、Haml、JavaScript、YAML等の他、`rails`、`rake`、`jbuilder` 等の別名も利用できます。

## 画像

```markdown
![処理の流れ](assets/flow.svg)
{: #flow caption="リクエストの経路" decorate="frame" width="80%" crop="contain"}

+++ {zoom=flow}
+++ {zoom=none}
```

- 装飾は `none` が標準です。`frame` で枠を付けます。キャプションは `caption`、なければMarkdownの画像タイトルを使います。
- `width` は整数の % または px、`crop` は `auto`、`contain`、`cover`、`position` は `left`、`center`、`right`、`top`、`bottom` です。通常はレイアウトの寸法に合わせます。
- 手動拡大は画像をクリック、またはフォーカスして Enter / Space。クリックか Esc で戻ります。個別に `zoom="false"` で無効にできます。
- ステップ拡大は画像のIDを指定します。前後移動や直接URLでも同じ画像が表示されます。拡大を維持するステップでは同じIDを再指定します。動きを抑えるOS設定では即時に切り替えます。

## IRBの操作

埋め込みIRBはコンソールをクリックして入力します。I キーで呼び出すIRBは、開いたらすぐに入力できます。標準の `terminal` では、実行結果と次のプロンプトが同じ画面を流れます。出力をドラッグして選択・コピーできます。

独立した入力欄と実行ボタンを使う場合は、`::: irb` の中か `globals` の該当する部品に `input: field` を追加します。原稿全体では冒頭の `design` に `irb-input: field` を設定できます。各部品の `input` が優先されます。

| 操作 | 動作 |
|---|---|
| Enter | 選択中の候補を確定。未選択なら入力途中のブロックでは改行、完成時は実行 |
| Shift + Enter | 明示的に改行 |
| Ctrl + Enter / ⌘ + Enter | 入力途中でも評価。`field` では実行ボタンでも同じ操作が可能 |
| Tab | 候補を確定 |
| ↑ / ↓ | 候補の選択、複数行の編集、履歴移動の順に優先 |
| Esc | 補完を閉じる。候補がなければ発表に戻る |
| クリア / Ctrl + L | 表示のみ消去。ブラウザがキーを予約している場合はボタンを使用 |

補完は最大8件を表示し、下部に選択中のシグネチャを表示します。文字列・配列などのリテラル、既知の定数とローカル変数が対象です。任意の式を補完のために評価しません。上にスクロールすると出力の自動追従が止まり、最下部へ戻るか新しい式を実行すると再開します。

入力履歴は同一ドキュメントのメモリ上だけで全IRBが共有します。ブラウザを再読み込みすると消えます。登壇時のツールバーはマウスを重ねたときやボタンにフォーカスしたときに表示します。公開・プレビュー時とホバー操作ができない端末では常時表示です。

## 実装と検証

- 実行は通常版PicoRuby 4.0.5のBindingで行います。初回起動時に同じWorker内の別VMで `picoruby-prism` を起動します。解析には4.1.0-debugのローダーのWorker環境判定をビルド時に調整し、Prism 2.1.0のRubyファイルだけを取り出して使用します。デッキの配信物にはIRB gemとRelineを含めません。配布版更新時にはWorkerテストを再実行してください。
- [ハイライター](../../runtime/highlighter.rb)はPrismの字句、構文木、セッションの変数名を使います。解析・補完・整形はUzume用の実装で、IRBのコマンドや構文の全ケースを再現するものではありません。解析失敗時もコード実行を継続できます。
- シグネチャは[生成スクリプト](../../tools/signatures.rb)でPicoRubyのJS連携RBSと標準RBSの一部から事前生成します。再生成はRBS 4.1.2のある開発用Rubyで `ruby tools/signatures.rb PATH/TO/picoruby/mrbgems/picoruby-wasm/sig/js.rbs` を実行します。実行時に列挙できたメソッドのみを表示し、RBSのない場合は引数情報、取得できなければ名前だけを表示します。
- `ruby test/irb_reference.rb` は開発環境のCRuby IRBで色の付く範囲を比較します。`node test/design.mjs` はChromeで操作・表示・補助機能障害時の復帰を検査します。
