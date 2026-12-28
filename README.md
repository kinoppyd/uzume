# Uzume

1つのMarkdown原稿から、ブラウザで前後に操作できるスライドを生成します。Rubyで各ステップの完成状態を計算し、ブラウザではPicoRuby.wasmがキー操作と移動を担当します。

[ガイドとデモ](https://kinoppyd.github.io/uzume/) · [登壇原稿と進行メモ](talks/uzume/) · [デモ原稿](examples/demo/deck.md) · [デザインシステム](examples/design/README.md) · [IRBとマイクのデモ原稿](examples/live/deck.md) · [設計とロードマップ](UZUME.md) · [設計判断記録（ADR）](docs/adr.md) · [Phase 0 検証結果](phase0/README.md)

## Uzumeでできること

- **原稿を書く**　見出し、箇条書き、コード、画像をMarkdownで書くと、内容からレイアウトが選ばれます。`---` で改ページし、`+++` で説明を一段ずつ加えます。スライドの途中でコードの一部を入れ替えたり、図を順に拡大したりできます。
- **会場で動かす**　登壇PCのブラウザで表示し、PicoRubyのIRBでコードを試したり、マイクの音に合わせて周波数バーを動かしたりできます。ライブコメントを使うときだけ、別に投稿サービスを用意します。
- **公開して遊んでもらう**　Web用にビルドすると、閲覧者も自分のブラウザで実演を試せます。確認済みのコメントはステップに合わせて再生できます。配布用のPDFやPNG、共有用のOGP画像も作れます。

## 単体バイナリで使う

Apple SiliconのMac向けに[Spinel版のビルド・使い方](native/README.md)を用意しました。生成した `release/uzume` を単独でコピーすれば、ヘルプと通常の新規作成はSpinelだけで動きます。標準的な原稿ではSpinelが解析から出力までを制御し、同梱CRubyを展開・起動せずにビルドできます。標準原稿のプレビューと登壇にはSpinelでコンパイルしたWEBrickを使います。未対応構文の互換処理とライブのルーム管理には同梱CRuby、HTML5解析・コード差分・登壇時のコメント認証・書き出しには同梱Node.jsを使います。各コマンド例の `bin/uzume` はコピー先の `./uzume` に読み替えてください。Webビルドと静止画・PDF出力にはGoogle Chromeが必要です。

## まず動かす

このプロジェクトのルートで実行します。ローカル開発とGitHub Actionsでは、`.ruby-version` に指定したRubyを使います。miseを使う場合は `mise install ruby@$(cat .ruby-version)` でインストールできます。`ruby -v` でバージョンを確認してください。

検証環境はmacOS arm64、Bundler 4、Node.js 24、Chrome 159です。開発版では原稿の解析にもNode.jsが必要です。npmでShiki、parse5、PicoRuby、Prism、Tree-sitter、Webフォント、描画とテストに使うPlaywrightを導入します。

```sh
bundle install
npm ci --ignore-scripts
bin/uzume preview examples/demo/deck.md
```

[http://127.0.0.1:3000/](http://127.0.0.1:3000/) をChromeで開いてください。ポートが使用中なら `--port 3100` で変更できます。終了はターミナルで Ctrl+C です。

| 操作 | キー |
|---|---|
| 1ステップ進む | →、↓、Space、PageDown |
| 1ステップ戻る | ←、↑、PageUp |
| 最初・最後へ | Home、End |

画面右下の矢印でも移動できます。このコマンドで開く `examples/demo/deck.md` は3ページ、計7ステップです。2ページ目でコードの追加、差し替え、削除、ページ全体の差し替えを確認できます。`#steps/double` のようなフラグメントで任意の状態を開けます。

原稿、テンプレート、アセットを保存すると表示位置を保って再読み込みします。IDで復元できない場合は直前の通し位置を使います。CSSの変更はページを再読み込みせず反映します。編集中の構文エラーは画面下部に表示されます。

## 自分の資料を作る

```sh
bin/uzume new my-talk
bin/uzume preview my-talk/deck.md
# 別のターミナルで実行
bin/uzume lint my-talk/deck.md --json
bin/uzume layouts my-talk/deck.md
bin/uzume assign-ids my-talk/deck.md
bin/uzume build my-talk/deck.md -o my-talk/dist
```

- `new` はデモを新規ディレクトリにコピーします。他のコマンドの原稿名を省略すると、現在のディレクトリの `deck.md` を使います。
- `lint` と `layouts` は構文とレイアウトを検査し、スロットへの割り当てや選択理由を表示します。`--json` も利用できます。文字のはみ出しは `build --check` で検査できます。
- **`assign-ids` は原稿を書き換えます。** 編集前に差分を保存してください。自動IDは各区切り内の本文から生成し、同じ内容には連番を付けます。ページIDは最初のステップの本文が基準です。書き戻すと編集によるID変更を防げます。
- `build` は既定でカレントディレクトリの `dist/` に出力します。既存ファイルの一括削除はしないので専用の出力先を使用してください。HTML、CSS、ランタイム、WASM、アセット、`manifest.json` を含みます。WASMとRubyの読み込みにはHTTPが必要です。例として `ruby -run -e httpd my-talk/dist -b 127.0.0.1 -p 3100` で配信できます。
- ローカルで信頼できる自分の原稿・HTML・CSSを使う想定です。プレビューはループバックアドレスのみで待ち受けます。原稿のHTMLはサニタイズしません。

## 原稿の書き方

````markdown
---
title: 配列の基本
canvas: {width: 1920, height: 1080}
---
--- {#intro step=cover}
# Ruby

--- {#array step=first}
# map

- 各要素に処理を適用します。

+++ {#before}

```ruby
[1, 2, 3]
```
{: #snippet}

+++ replace(snippet) {#after}

```ruby
[1, 2, 3].map { |n| n * 2 }
```

+++ remove(snippet) {#hide}

+++ reset {#question}

# 結果はどうなる？
````

通常のページは見出しや本文から書き始められます。先頭のYAMLや最初のページの区切りは省略可能です。先頭行が `---` で次の行が `title:` などのキーで始まるとき、次の `---` までをYAMLと解釈します。

| 行頭の構文 | 意味 |
|---|---|
| `---` | 新しいページ。ページ内の状態を引き継がない |
| `--- {#intro step=first layout=body}` | ページID、最初のステップID、テンプレートを指定 |
| `+++` | それまでの要素に追記 |
| `+++ reset` | ページ内の要素をすべて差し替え |
| `+++ replace(snippet)` | 指定IDの要素を次の1ブロックに置換。IDと既存の配置先を継承 |
| `+++ remove(snippet)` | 指定IDを削除。次の区切りまで本文を置かない |
| `+++ {#next}` | ステップにIDを指定。ほかの操作にも末尾で指定可能 |

区切りは独立した行に置きます。バッククォートまたはチルダで囲んだコード内の区切りは原文を保持します。水平線には `***` を使えます。本文はKramdownのGFM解釈を基準に処理します。配布版の[Spinelで処理する範囲](native/README.md#コンパイルの境界)を超える構文にはKramdownを使います。

ページIDは資料内、ステップIDはページ内、要素IDは同時表示する要素間で重複できません。半角英数字で始め、以降は半角英数字・ハイフン・アンダースコアを使います。要素IDは見出しなら `# 見出し {#title}`、その他はブロック直後の行で `{: #snippet}` と書きます。操作する要素には必ず明示IDを付けてください。

### 見出しの改行

意図した位置で改行したいときは `# Rubyで作った<br>スライドで、<br>Rubyを動かす` のように書きます。本文にも使えます。`<br/>` と `<br />` も同じ扱いです。インラインコードやコードブロック内では文字として表示します。

## レイアウトとテーマ

[デザインシステムの操作と設定](examples/design/README.md)に、配色、コードの行番号・強調、キャプション、画像の拡大、IRBの補完をまとめています。実際に試すには次のコマンドを使います。

```sh
bin/uzume preview examples/design/deck.md --port 3102
```

[プレビューを開く](http://127.0.0.1:3102/)。I でIRBを開き、M でフッターの音声バーを操作します。2ページ目では画像をクリックするか、ステップを進めて1枚ずつ拡大できます。テーマの既定値は [Ruby Swiss](themes/default/design.yml) と [Ruby Terminal](themes/ruby-terminal/design.yml) にあります。

[レイアウト見本集](examples/layouts/README.md)に、全23種類の[原稿](examples/layouts/deck.md)と指定方法をまとめました。従来の見出しだけの `title` も利用できます。既定の Ruby Swiss は明るい配色、Ruby Terminal は暗い配色で、共通の[テンプレート](themes/default/layouts)を使います。

```sh
bin/uzume preview examples/layouts/deck.md
```

原稿の先頭に次のように書くと Ruby Terminal で表示できます。

```markdown
---
theme: ruby-terminal
---
--- {layout=cover}
# Rubyとブラウザ

技術発表

--- {layout=message variant=question margin=standard}
# Rubyはどこで動く？
```

- ページ内のテンプレートは既定で固定します。ステップごとに選び直す場合は `--- {scope=step}` とします。YAMLの `scope: step` でも一括指定できます。
- 固定テンプレートでは領域確保が既定です。追記予定の要素や削除後の空間も確保し、置換前後は大きい方の高さに合わせます。`+++ reset` で配置を再計算します。従来の再配置は `--- {reserve=false}` で選べます。`scope=step` では領域を確保しません。文字の自動縮小率はページ内で共通です。
- 画像は原稿の隣の `assets/` に入れ、`![説明](assets/photo.png)` のように単独の段落で参照します。
- 原稿の隣に `styles/*.css` や `layouts/*.html` を置くとテーマを拡張できます。共通テーマの変更にはYAMLで `theme: ../../themes/my-theme` のように原稿からの相対パスを指定します。資料側の同名テンプレートとアセットが優先され、CSSはテーマ、資料の順に連結します。

直接配置の例です。スロット名の値は引用符で囲みます。

```markdown
# 比較

変更前
{: slot="left"}

変更後
{: slot="right"}
```

テンプレートはルート要素を1つ持つHTMLで、次のように定義します。

```html
<section class="layout notes" data-priority="20">
  <slot name="title" accepts="heading" arity="1"></slot>
  <slot name="notes" accepts="text list" arity="1..*"></slot>
</section>
```

1. 列への直接配置があれば `columns`、次に `layout=` による明示指定、最後に型と個数で自動選択します。
2. `accepts` は `heading text image video code list table quote component` の空白区切りまたは `*`。名前指定のある要素を先に割り当て、型指定をワイルドカードより優先します。同じ条件ならスロットの記述順です。組み合わせの総当たりはしません。
3. `arity` は `1`、`0..1`、`1..*` など。固定時は各スロットの最大使用数が下限を満たし、かつ各ステップで上限を守る必要があります。途中で出現する要素も判定できます。
4. 自動選択では `data-manual="true"` を除き、適合する中で `data-priority` の整数値が最大のものを採用します。省略値は0です。同率首位または候補なしは診断を返します。

## ライブデモ（Phase 2）

```sh
bin/uzume preview examples/live/deck.md --port 3001
```

[Chromeでデモを開く](http://127.0.0.1:3001/)。どのページでも **I** またはフッターのボタンでPicoRubyの対話画面を開けます。2ページ目では別のIRBを直接操作できます。3ページ目で「マイクを開始」を押すと、声に合わせて32本の周波数バーが動きます。音声を聴き返す機能や録音・送信処理はありません。

### ページ内に部品を配置する

本文の独立した行で `::: irb` または `::: spectrogram` を開始し、設定をYAMLで書き、単独の `:::` で閉じます。設定は省略できます。テンプレートの型名は `component` です。通常の要素と同様に `id` や `slot` を指定できます。

```markdown
# 配列を操作する

右のIRBに式を入力してください。

::: irb
id: console
lifecycle: suspend
:::

---

# 声を可視化する

::: spectrogram
id: mic
source: microphone
:::
```

IRBはコンソールをクリックして `picoruby>` の後ろに直接入力します。Enter で実行すると、結果のすぐ下に次のプロンプトが現れます。下部に独立した入力欄と実行ボタンを表示したい場合は、部品に `input: field` を指定します。

```markdown
::: irb
input: field
:::
```

### 資料全体で呼び出す

原稿冒頭のメタデータで `globals` に指定します。部品ごとに異なる英数字1文字を割り当てます。標準の表示方式は `overlay` です。`spectrogram` に `display: footer` を指定すると、スライド下端の左端から右端まで音声バーが広がり、進捗バーは画面上端に移ります。IRBの名前は `irb` と `picoruby-irb` を使えます。

```yaml
---
title: Uzume Live
globals:
  - component: picoruby-irb
    trigger: i
    lifecycle: suspend
  - component: spectrogram
    trigger: m
    display: footer
---
```

この例では **M** でフッターのマイクを開始・停止します。`present` と `preview` では誤操作を防ぐため、バーをクリックしても切り替わりません。`--target web` ではバーをクリック・タップしても操作でき、ポインターを重ねるかキーボードでフォーカスすると操作案内が出ます。どちらも開始・停止時には通知が短く表示されます。

グローバルIRBにも `trigger` と同じ階層で `input: field` を指定できます。原稿全体の既定値を変える場合は、冒頭のメタデータに次の設定を追加します。個別のIRBに `input: terminal` を指定すると、そのIRBだけ直接入力に戻せます。

```yaml
design:
  irb-input: field
```

### 原稿のコードをIRBに挿入する

`globals` でグローバルIRBに `i` を割り当てた場合、Rubyコードの直後に次のように書くと、I キーで開いたコンソールに式ごとの挿入ボタンが並びます。

````markdown
```ruby
a = [1, 2, 3]
a.map { |n| n * 2 }
```
{: irb-lines="i"}
````

- `irb-lines="i"` は空白だけの行を除き、一行ずつ挿入できます。複数行のメソッド定義などをまとめて挿入するときは `irb="i"` に変更します。
- 候補は現在のステップで表示中のコードだけです。ボタンを押すとカーソル位置に挿入し、選択範囲があれば置き換えます。内容を確認・編集してから Enter で評価します。
- 対象のIRBが未設定の場合や、Ruby以外のブロックに指定した場合は `lint` が原稿の行番号を示します。実例は[登壇原稿](talks/uzume/deck.md)の3ページ目と最終ページにあります。

### 操作と実行環境

- **Enter** で実行し、未完のブロックでは改行します。**Shift + Enter** で明示的に改行できます。補完候補は上下キーで選び、Tab または選択状態の Enter で確定します。候補を閉じると上下キーで編集行を移動し、先頭・末尾で履歴を呼び出せます。入力中は矢印やSpaceでスライドが進みません。**Esc** で部品のフォーカスを解除し、オーバーレイなら閉じます。
- IRBはPicoRuby.wasmの `Binding#eval` を利用する簡易REPLです。ローカル変数やメソッドを保持します。CRubyのirb gemと利用できるメソッドやコマンドが異なります。1回の入力は4096文字まで。10秒以内に結果が戻らないとWorkerを停止します。「クリア」は画面の出力だけを消します。実行の中断・異常時は「再起動」でその部品の変数と出力を初期化できます。履歴は全IRBが再読み込みまで共有します。
- 音声バー（原稿の部品名は `spectrogram`）はlocalhost、ループバックアドレスまたはHTTPSで利用します。開始操作後にマイクの権限が必要です。Web AudioでFFTを計算し、専用のPicoRubyで32帯域の最大値を求め、Canvasでピークと減衰を描画します。Swissは細いバーと点、TerminalはLED風です。
- **Shift + M** で、許可待ちのものを含めてすべてのマイクを停止します。IRBなどで文字を入力しているときは、先に **Esc** で入力欄を離れてください。フッター以外のマイクが動作中のときや、バーが非表示のときは、右上の赤い点を押して「マイクをすべて停止」を呼び出せます。
- 各部品に専用のWeb Workerを初回表示時に作ります。ページ内の同じ部品は累積ステップ間でVMを共有します。ローカル部品は表示対象から外れたとき、グローバル部品はオーバーレイを閉じたときに次の設定を適用します。CSSの変更はVMを維持しますが、原稿の変更による再読み込みでは全VMが初期化されます。

| `lifecycle` | 離れた後の動作 |
|---|---|
| `destroy`（標準） | 入力を止め、Workerを破棄。再表示時は初期状態 |
| `suspend` | 実行を協調停止して状態を保持。マイクは解放し、次回は手動で再開 |
| `persistent` | 非表示でも処理を継続。**開始済みのマイクも継続**するため、右上の赤い点で入力中であることを表示 |

Workerはメイン画面の応答を保つための分離です。IRBではブラウザAPIにアクセスできるため、自分で内容を確認したコードだけを実行してください。外部から送られたコードの自動評価や、信頼できないコードを実行するサンドボックスは提供しません。

## 登壇と公開（Phase 3）

[演出のデモ原稿](examples/motion/deck.md)は3ページ・5ステップです。依存関係の導入後はオフラインでも動作します。書き出し、Webビルド、`--check` にはローカルのGoogle Chromeが必要です。

```sh
bin/uzume present examples/motion/deck.md --port 3002
# 別のターミナルで実行
bin/uzume build examples/motion/deck.md --target presentation --check -o dist/talk
bin/uzume build examples/motion/deck.md --target web --base-url https://example.org/talk/ -o dist/web
bin/uzume export pdf examples/motion/deck.md -o dist/static
bin/uzume export png examples/motion/deck.md -o dist/static
bin/uzume export ogp examples/motion/deck.md -o dist/static
```

- `present` は起動時に原稿をビルドし、メモリ上の成果物だけを127.0.0.1で配信します。編集監視はありません。別のPCに持ち出すときは `dist/talk/` を丸ごとコピーし、ローカルHTTPサーバーで開きます。フォント、PicoRuby、部品と `assets/` を同梱します。外部画像を参照するMarkdownは登壇用ビルド時にエラーになります。独自CSSやJavaScriptの通信先は作者が確認してください。
- `web` では `dist/web/` 一式を静的ホストへ配置します。HTTPSを使い、WASMは `application/wasm` で配信してください。`--base-url` はその資料の公開先で、アップロード処理は行いません。省略すると `og:image` が相対パスになるため、SNSでの共有前に指定してください。
- 公開版ではタップと左スワイプで次へ、右スワイプで前へ移動します。ピンチはブラウザ標準の拡大です。全画面ボタンは対応ブラウザで表示します。PicoRubyが起動しなくても公開版の矢印とページ移動ボタンを使えます。
- `deck.pdf` と `png/001.png` 以降は既定で各ページの最終状態です。Webビルドと `export ogp` は指定した1ステップを `ogp.png`（1200×630、余白あり）にします。静止画出力時は部品を初期表示し、Workerやマイクを起動しません。描画時の外部通信は遮断するので画像は同梱してください。

### PDFに残すステップを選ぶ

ページ区切りに `pdf` を書くと、差し替え前の式や途中の解説もPDFに残せます。次の例では「問題」と「解答」がそれぞれ1枚になり、ヒントだけのステップは省かれます。

```markdown
--- {#quiz step=question pdf=question,answer}
# 何を返す？

`[1, 2].map { |n| n > 1 }`

+++ {#hint}

比較の結果に注目してください。

+++ {#answer}

答えは `[false, true]` です。
```

| ページの指定 | PDFの出力 |
| --- | --- |
| 省略または `pdf=last` | 最終ステップだけ |
| `pdf=all` | すべてのステップ |
| `pdf=question,answer` | 指定したIDを原稿順に出力。1件だけでも可 |

`all` と `last` は単独で指定すると特別な意味になります。特定のステップを残す場合は明示IDを付けてください。`lint` は選択を指定したページで出力対象を示します。表示中のスライド、PNG、OGPには影響しません。

### 原稿の設定

```yaml
---
title: Ruby のブロック
description: 同じ処理を、二つの書き方で。
canvas: {width: 1920, height: 1080}
ogp: {slide: loop, step: braces}
animation:
  slide: none
  step: morph
  enter: fade-in
  exit: fade-out
  duration: 300
  easing: ease-in-out
  backward: none
  match: auto
---
```

`ogp.slide` と `ogp.step` はIDまたは1始まりの番号です。既定は表紙の最終ステップです。数字だけのIDは引用符で囲みます。

文字はWebフォントの読み込み後に再測定します。既定の下限は見出し48px、本文28px、コード20pxです。テーマでは `.split .heading { --min-size: 52px }` のように変更できます。要素直後の行に `{: min-size="36"}` を書くと個別指定、`{: fit="false"}` でその要素の自動縮小を無効にします。領域に収まらない場合はブラウザのコンソールと `build --check` で対象のページとステップを警告し、処理を続けます。

### 演出の指定

```markdown
--- {#intro step=start duration=500}
# 配列 {#title}

+++ {#details transition=morph backward=reverse}

同じ操作を繰り返します。
{: #detail enter="zoom" duration="450"}

::: timeline
0ms title fade 300ms
300ms detail chars 600ms
:::
```

- ページやステップの区切りで `transition`、`duration`（ミリ秒）、`easing`、`enter`、`exit`、`backward`、`match` を上書きできます。要素に指定する値は引用符で囲みます。タイムラインで指定した対象ではその演出を優先します。
- 次へ進む操作で再生中の演出をすべて完了します。もう一度操作すると次へ進みます。戻るときは既定で即時表示し、`backward=reverse` または演出名で変更できます。OSの視差効果軽減設定やURLからの直接移動では完成状態を表示します。
- `morph` は同じ要素ID、累積表示で残った要素、前後で一意に一致する内容を対応付けます。`match=manual` で内容による自動判定を止めます。同じIDのRubyとJavaScriptのコードでは構文単位で移動先を探します。未対応言語と構文エラーでは一致する行を使います。
- 組み込みの `fade`、`fade-in`、`fade-out`、`zoom`、`slide`、`fade-up` に加え、テーマや原稿の `styles/*.css` に定義した `@keyframes` の名前も使えます。`chars` は強調やリンクを保持したまま一文字ずつ表示します。複雑な動きはテーマや原稿の隣の `animations.js` に `Uzume.registerAnimation('lift', el => [{transform:'translateY(30px)'},{transform:'none'}])` のようにWeb Animations APIのキーフレームを返す関数を登録します。

## 高度な演出（Phase 4）

[演出デモの原稿](examples/advanced/deck.md)と[資料固有のCSS](examples/advanced/styles/motion.css)を用意しました。

```sh
bin/uzume present examples/advanced/deck.md --port 3005
```

[表紙](http://127.0.0.1:3005/)から右矢印で進みます。2ページ目は強調を残して文字とリストを順番に表示し、3〜4ページ目ではRubyとJavaScriptの式が移動します。最後のページではズームと強調を同じ見出しに続けて適用します。デモでは `animation.backward: reverse` を設定しています。

- 演出の途中で `.` を押すと一時停止し、もう一度押すと再開します。「次へ」は停止中でも現在のステップを完了します。ブラウザからは `Uzume.pause()`、`Uzume.resume()`、`Uzume.finish()` を呼び出せます。
- ハッシュで直接移動したステップや、視差効果を軽減する設定では完成状態を表示します。動きを確認する場合は一つ前のステップから進んでください。

### 同じブロックを時間差で表示する

```markdown
# 名前の表記をそろえる {#title}

**前後の空白**を取り、英字を**大文字**にします。
{: #goal}

- 空白を取る
- 英字を大文字にする
{: #steps}

::: timeline
0ms title wipe 550ms
350ms goal fade-in 220ms unit=char stagger=45ms
1500ms steps fade-up 480ms unit=item stagger=480ms
:::
```

各行は開始時刻、要素ID、演出名、実行時間の順です。`unit` と `stagger` はセットで指定します。上のリストでは1件あたり480msの演出が1500ms、1980msに始まります。開始間隔を実行時間より短くすると動きが重なります。

| 指定 | 対象 |
|---|---|
| `unit=char` | 見出し、段落、引用、リスト内の文字。対応環境では絵文字の結合も考慮 |
| `unit=word` | 同じ対象を日本語の単語や句読点に分割 |
| `unit=item` | リストの最上位の項目 |
| `unit=line` | コードブロックの空行を除く原稿上の行 |

同じ対象の分割単位はステップ内で統一します。文字や単語はHTMLのテキストノード単位で分割し、強調やリンクを保持します。過大な分割を避けるため、テキストの分割結果が空白を含めて1,000個を超えた場合はブロック単位の演出に戻します。組み込みの `wipe`、`focus-in`、`pulse`、資料固有のCSSやJavaScriptの演出も時間差表示に使えます。

### 言語ごとのコード演出

同じIDのコードを `+++ replace(source)` などで置換します。`ruby` と `rb` はPrism、`javascript` と `js` はTree-sitterのWASMでビルド時に解析します。配信先では解析用WASMを読み込みません。

- 前後で種類と原文が一致し、どちらにも一度だけ現れる構文を対応付けます。重なる候補は大きな構文を優先し、複数行の構文は行に分けて動かします。移動する式以外はフェードで切り替えます。
- 変数名の変更や意味の等価性は判定しません。構文エラーや未対応言語では一意に一致する行を使います。
- 言語を追加する場合は [解析モジュール](tools/parsers)で `ranges(source)` から `{kind, start, end}` の配列を返し、[対応付け処理](tools/diff.mjs)の `parsers` に登録します。位置はUTF-16単位の半開区間です。構文エラー時は `null` を返します。

## ライブコメント（Phase 4）

[運用手順](live/README.md)に沿って、匿名の投稿画面と登壇画面を別々に開きます。ローカル検証は `npm run live:dev`、ルーム作成は `bin/uzume live start`、登壇は `bin/uzume present --live`、終了と記録取得は `bin/uzume live close` です。接続設定を先に行ってください。

登壇中はコメントが常にスライドの右から左へ流れます。公開後の再生はサイドバーが既定で、画面下のメニューから固定表示と非表示も選べます。

[サンプルの記録](examples/comments/reviewed.json)で公開後の再生だけを試すこともできます。コメントサービスへの接続は不要です。

```sh
bin/uzume build examples/motion/deck.md --target web --comments examples/comments/reviewed.json -o dist/replay
ruby -run -e httpd dist/replay -b 127.0.0.1 -p 3004
```

[2ページ目の先頭](http://127.0.0.1:3004/#loop/first)でコメントが再生されます。

## 静的ガイドの生成

ガイドと配色が `auto` のデモは、OSやブラウザのライト・ダーク設定に自動で追従します。ヘッダーの月・太陽ボタンを押すと、今のページだけ反対の配色で確認できます。もう一度押すか、ページを再読み込みすると自動設定に戻ります。原稿で `light` または `dark` を指定したスライドはその配色を保ちます。

トップの「機能一覧」から、各機能の使い方と専用デモを載せたページを開けます。各ページは `images.html` や `irb.html` のような固定URLで共有できます。検索はどのページからでも使えます。複数の機能を組み合わせた6つの原稿は「作例集」にあります。

トップには [Ruby Swissの機能紹介](site/intro/deck.md) と [Ruby Terminalで星の階段を描くデモ](site/intro-terminal/deck.md) があり、原稿の編集やステップ移動をそれぞれ独立して試せます。

トップ、機能別ページ、作例集のすべてのデモで、スライドの下または横にある `deck.md` を直接編集できます。矢印で進めると、対応する原稿がハイライトされます。マイク入力は作例が画面外に出ると停止します。

入力が止まると変更した行を含むステップを表示し、文法エラーの間は直前のプレビューを残します。日本語入力の変換中は更新を待ちます。「もう一度」は編集内容を保ったままデモを開始位置から再生し、「元に戻す」はそのデモだけを編集前の原稿に戻します。作例集の6件はそれぞれ独立して編集できます。変更はページ内だけで保持するため、残したい原稿は「原稿全体」から保存してください。

編集欄にフォーカスすると、ブラウザが編集用のRuby WASMと原稿の解析処理を読み込みます。変換はWeb Worker内で行い、入力内容をサーバーへ送信しません。画像はデモに同梱したものだけを使用でき、任意のHTMLや外部リンクの動作は制限されます。再描画時にはIRBの実行状態とマイク入力もリセットされます。

リポジトリのルートで開発依存も含めて導入後、次のコマンドで操作できるガイドを生成します。生成時にブラウザや外部サービスは不要です。

```sh
bin/uzume site
ruby -run -e httpd dist/site -b 127.0.0.1 -p 3124
```

[ローカルのガイド](http://127.0.0.1:3124/) を開きます。配信には HTTP(S) を使い、WASM は `application/wasm` で返してください。マイク入力には HTTPS または localhost とブラウザの許可が必要です。

- `bin/uzume site -o dist/guide` で出力先を変更できます。サイト専用の空のディレクトリを指定してください。再生成では前回の出力を丸ごと入れ替えます。生成先に手書きのファイルを置かないでください。
- SNSで共有する画像は天岩戸のロゴから生成した `ogp.png`（1200×630）です。公開先の既定値は `https://kinoppyd.github.io/uzume/` です。別の場所で公開する場合は `bin/uzume site --base-url https://example.org/guide/` でページと画像のURLを指定できます。
- ガイドは README、デザイン・レイアウト・コメントの各ガイド、作例の原稿、テーマ、ランタイムから毎回生成します。単体版の `uzume site` はバイナリ作成時に同梱した内容を使います。現在のチェックアウトを公開するCIでは `bin/uzume site` を使います。
- 機能別の説明は `lib/uzume/site.rb` の `GUIDES` と `GROUPS` に登録します。専用デモは `site/demos/<ページ名>.md` に書きます。画像は素材と同じ `examples/design/` の `images.md`、レイアウト見本は `examples/layouts/deck.md` を使います。フォントとWASMは `decks/shared/` にまとめているため、公開時は出力先の構造を保ってください。
- CIでは `bundle install`、`npm ci --ignore-scripts`、`bin/uzume site` の順に実行し、Git管理外の `dist/site/` だけを配信します。サイト内のリンクは相対指定なのでサブディレクトリ配信にも対応します。
- `main` にプッシュすると、[GitHub Pages用ワークフロー](.github/workflows/site.yml)でサイトを生成し、テストの成功後に[ガイドとデモ](https://kinoppyd.github.io/uzume/)を自動公開します。手動で再公開する場合は Actions → Uzume site → Run workflow で `main` を選びます。

## テストと実装範囲

```sh
bundle exec ruby -e 'Dir["test/*_test.rb"].sort.each { |f| require_relative f }'
npm test
```

後者はインストール済みのGoogle Chromeをヘッドレスで使い、一時ディレクトリの原稿で前後移動、URL復元、編集、エラー復帰、IRBの状態分離、マイク入力と解放を確認します。音声テストはChromeの仮想デバイスを使います。

[登壇と公開のテスト](test/publish.mjs)では、読み込み後の通信遮断、演出のスキップ、コードの移動、自動縮小、タップ、WASMなしの移動、静止画とPDF出力も確認します。[コメントのテスト](test/comments.mjs)ではMiniflareとChromeで投稿から記録・公開用の再生まで確認します。
