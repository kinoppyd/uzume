# Spinel版Uzume

Apple SiliconのMac向けに、CLIを `release/uzume` 1ファイルで持ち運べます。検証環境はmacOS 26.6.2 arm64です。使うMacにRuby、Bundler、gem、Node.js、npm、Spinelをインストールする必要はありません。

## 使う

実行ファイルだけを任意の作業用フォルダへコピーし、そこで実行します。

```sh
./uzume new my-talk
./uzume preview my-talk/deck.md --port 3100
```

`./uzume site` で同梱版の記法ガイドと操作できる作例を `dist/site/` に生成できます。ガイド生成は同梱CRubyを使うコマンドです。リポジトリの最新の原稿と説明を反映するには、ソース版の `bin/uzume site` を使うか、バイナリを再ビルドします。

[プレビュー](http://127.0.0.1:3100/)で原稿を確認します。別のターミナルで同じフォルダに移動すると、次の操作もできます。

```sh
./uzume lint my-talk/deck.md --json
./uzume build my-talk/deck.md --target presentation -o dist/talk
./uzume present my-talk/deck.md --port 3101
./uzume build my-talk/deck.md --target web --base-url https://example.org/talk/ -o dist/web
./uzume export pdf my-talk/deck.md -o dist/static
```

- コマンドは[開発版](../README.md)の `bin/uzume` と同じです。スライドの配信物は従来どおりHTMLとアセットです。実行ファイルを配信先へ置く必要はありません。
- `build --target web`、`build --check`、`export` は別途Google Chromeを使用します。ライブコメントは[Worker](../live/README.md)が必要です。ローカル検証用のMiniflareはCLIに含めていません。
- ビルド時はmacOS標準の `/usr/bin/tar` でアセットとNode.jsなどをプロセス専用の一時ディレクトリに展開します。CRuby本体、標準ライブラリ、gemと互換CLIは必要になった時点で追加展開します。引数なしの起動、ヘルプ、通常の新規作成、対応構文でのID固定は展開を省きます。通常終了とサーバー停止時に削除します。強制終了時や展開中に中断した場合は一時ファイルが残る可能性があります。
- 今回の成果物はローカル検証用のアドホック署名です。Developer ID署名・公証・他のMacでの検証は未実施です。別環境への再配布にあたっては、依存物のライセンスやビルド環境のパス情報も確認してください。

## コンパイルの境界

| 担当 | 処理 |
|---|---|
| [Spinelエントリーポイント](main.rb) | コマンドの振り分け、ヘルプ、標準の新規作成 |
| [Spinelのビルド制御](controller.rb) | CLI引数の解析、原稿・テーマの読み込み、演出設定、アセット検証、Node.js呼び出し、成果物の書き出し、互換処理への切り替え |
| [共通スキャナー](../lib/uzume/boundaries.rb) | コードフェンス、部品、タイムライン、ページとステップの区切り判定 |
| [Spinelでコンパイルする計算処理](../lib/uzume/planner.rb) | ステップ状態、置換時のIDと配置先の継承、テンプレート選択、スロット割り当て、タイムラインの対象と分割単位の検証 |
| [共通の原稿解析](../lib/uzume/source.rb) | MarkdownからHTML断片を生成、フロントマターと部品のYAMLを解析 |
| [Spinelのレイアウト組み立て](../lib/uzume/dom.rb) | テンプレートの構造とスロットの抽出、ブロックの挿入、予約表示、画像参照の収集 |
| [libprism連携](prism.c)と[コード差分](../lib/uzume/code_diff.rb) | Rubyの式の位置を取得し、ブラウザで使うUTF-16の位置に変換 |
| [QRコード生成](../lib/uzume/qr.rb) | ライブ参加URLから端末表示とPNGを生成 |
| [SpinelのHTML生成](assets.rb) | タイトルとOGP、全フレームと演出データ、操作ボタン、コメント欄、プレビュー用スクリプトを含む最終HTML |
| [Spinel版WEBrick](webrick.rb)と[開発サーバー](../lib/uzume/preview.rb) | ループバック配信、原稿・CSS・アセットの更新検知、診断、登壇時の固定表示、ライブ接続情報の提供 |
| [macOS用アダプター](launcher.c) | 埋め込みアーカイブの展開、引数を維持した同梱Rubyへの移行 |
| [同梱CRuby](boot.rb) | 未対応の原稿やオプションの互換処理、編集中の互換描画、ライブのルーム管理 |
| 同梱Node.js | Shikiによるコードの色分け、parse5によるHTML5解析、Tree-sitterによるJavaScript解析、Playwright、登壇用のコメント認証リクエスト |

引数なし、`help`、`--help`、`-h`、`new DIR` はSpinelで処理します。ヘルプは開発版CLIからビルド時に生成し、原稿はSpinelの `--embed-file` で実行ファイルに格納します。既存のディレクトリには上書きしません。オプション付きの新規作成には従来のCLIを使います。

### ビルドの実行経路

`build`、`export`、`lint`、`layouts`、`assign-ids` は[開発版と共通の処理](../lib/uzume/commands.rb)をSpinelで実行します。対応範囲内では各処理をプロセス内で直接呼び出し、CRubyの展開・起動も内部コマンドへのJSON転送も行いません。JavaScriptのコード差分やブラウザ操作には同梱Node.jsを使います。

未対応のMarkdown・YAMLが見つかると、出力の書き込み前に元の引数を保持したまま互換CLIでコマンドを最初から実行します。原稿の検証エラーはそのまま報告します。`live start/export/close` は引き続き同梱CRubyを使います。

検証時は次のようにCRubyの起動を禁止できます。互換処理が必要な場合は終了コード78を返します。通常は設定不要です。

```sh
UZUME_REQUIRE_AOT=1 release/uzume build examples/advanced/deck.md -o tmp/aot-talk
```

### 開発サーバーと登壇

`preview`、`present`、`present --live` は対応原稿で同梱CRubyを展開せずに起動します。WEBrick 1.9.2の[ビルド用コピー](webrick.rb)から未使用のファイル配信、CGI、ERBとユーザー切り替え機能を外し、リクエストの読み込みを `gets` と `read` に限定します。インストール済みのgemと互換用アーカイブは変更しません。HTTPServerとProcHandler、リクエスト解析、レスポンス送信、終了処理はWEBrickをコンパイルして使います。

- 配信先は `127.0.0.1` のみで、`--port 0` で空きポートを選べます。`present` では起動時の生成物を固定し、更新用エンドポイントを公開しません。
- `preview` の起動時に原稿が未対応なら互換CLIに移行します。起動後に未対応の構文が追加された場合は、サーバーを維持したまま[子プロセス](boot.rb)でその更新を描画します。次の変更では再びSpinelを試します。厳格モードで編集中に互換処理が必要になった場合は、直前の表示を残して診断を返します。
- `present --live` の認証には[Node.jsのHTTPクライアント](../tools/auth.mjs)を使用します。管理キーをコマンド引数に載せず、リダイレクトを拒否します。接続情報は従来と同じくローカルの `/_live` で、ホストと専用ヘッダーを確認して返します。

### 互換CLIからの呼び出し

互換CLIは[ブリッジ](bridge.rb)を通して同じ実行ファイルの内部コマンドを呼び出します。共通のスキャナー、原稿解析、計算処理のRubyファイルは互換CLIのライブラリから除いています。ブラウザ内で動くガイドのエディターには共通の原稿解析も収録します。

1. `--internal-boundaries` はフロントマターを除いた原稿を標準入力で受け取り、各行の種類を返します。
2. `--internal-plan` は[変換処理](../lib/uzume/planning.rb)がまとめた資料全体の構造とテンプレート定義をJSONで受け取ります。原稿本文やHTMLは送りません。状態ごとの要素番号、ID、スロット、テンプレートと選択理由を返します。エラー時は行番号と理由を返します。`assign-ids` は状態計算と検証だけを使います。
3. `--internal-source` はフロントマターを1回、本文と部品設定をまとめて1回処理します。同じ本文の解析結果を再利用し、行番号は元の原稿での位置に補正します。
4. `--internal-templates` は全レイアウトを一括で読み取り、ルート属性・スロット定義と、静的なHTMLとスロット名を交互に並べた配列を返します。
5. `--internal-assemble` はテンプレート、重複を除いたブロック、各スロットの参照番号と表示状態をまとめて受け取ります。フレームごとのHTMLと画像の参照先を返します。
6. `--internal-html` は全フレームのHTML断片と表示設定から `index.html` を生成します。[共通テンプレート](../runtime/index.html.erb)をパッケージ作成時に `ERB#src` でRubyメソッドの本体に変換します。配布版の実行時はERBと `binding` を使いません。
7. `--internal-nodes` はRubyのソースを受け取り、libprismで取得したノード情報をJSONで返します。
8. `--internal-qr` は参加URLを受け取り、端末表示とPNGをNUL区切りで返します。

これらの内部コマンドは再展開を行いません。入出力はCLIの公開仕様には含めません。

### 解析の切り替え

- 開発版・単体版・ガイドのエディターでMarkdown解析を共有します。ATX見出し、複数行の段落、ハイフンリスト、バッククォート3個のコードフェンス、画像、ID、演出・配置属性の組み合わせに対応します。通常の改行を保ち、行末の空白2個、バックスラッシュ、`<br>` は明示的な改行にします。
- 各行が `> ` で始まる一段の引用、ヘッダーと本文の列数がそろった表を扱います。表では配置指定、空セル、`\|` を使えます。本文とセル内ではインラインコード、強調、単純なリンク、`<kbd>` などの属性なしのタグを扱います。
- 参照リンク、入れ子のリスト、取り消し線、列数の異なる表などは、ステップを部品やタイムラインで分けた本文のまとまりごとKramdownに渡します。参照やリストが途中で分断されることを防ぎます。
- YAMLはSpinelの `YAML.safe_load` を使います。文字列キーのマッピング、配列、文字列、範囲内の整数、真偽値、nullを転送します。明示タグ、浮動小数点数、大きな整数、読み込みエラーなどはCRubyの `YAML.safe_load` で処理し、型や診断を維持します。
- [解析の比較テスト](source_test.rb)は[基準の41原稿](corpus.rb)と追加原稿を別々に集計し、登壇用・公開用のHTMLとマニフェストを比較します。比較元では共通パーサーを無効にしてKramdownを直接使います。未対応の本文、YAMLの型、安全な読み込み、診断位置も確認します。
- [単体CLIの一括テスト](corpus_test.rb)は各原稿で `UZUME_REQUIRE_AOT=1` を設定して `lint --json` と `build --target presentation` を実行し、開発版と出力を比較します。毎回アセットを展開するため、全件の実行には数分かかります。

### レイアウトとDOM

[標準の23レイアウト](../examples/layouts/README.md)、互換用の `title` と、同じ書式の独自レイアウトをSpinelで処理します。コンテナは `section`、`article`、`div`、`aside`、`header`、`footer`、`main` に対応し、空の `<slot ...></slot>` にブロックを挿入します。タグの対応、二重引用符で囲った属性などを[解析処理](../lib/uzume/dom.rb)で確認します。コメント、固定テキスト、複雑な属性、HTML5による補正を要する構造には同梱Node.jsの[parse5](../tools/html.mjs)を使います。本文に未対応の要素がある場合も対象のフレームをまとめて渡します。HTML5の解析だけでCRubyを起動することはありません。

演出の対象には表示中の要素だけを渡し、コード差分には原文と指定言語を使います。画像の存在確認には予約表示で隠した画像も含めます。開発版と互換CLIもKramdownの出力を同じHTML5処理に渡します。Nokogiriは配布物にも含めていません。

[DOM比較テスト](dom_test.rb)では、標準・独自テンプレート、置換、予約表示、画像、属性の診断、HTML5への切り替え、120ページ・1,320ステップのビルド結果を開発版と比較します。

CLI全体のAOT化は未完了です。[Spinelの制約と再現手順](spinel-notes/README.md)に調査結果を記録しています。

## ビルドする

開発環境にはリポジトリの `.ruby-version` で指定したRubyと標準ライブラリのriドキュメント、Node.js 24.13.1、Xcode Command Line Tools、Spinelが必要です。Phase 0の検証済みリビジョンは `a3b6d01144c6698473e4998a52c2ac44b343a75a` です。以下はリポジトリのルートで実行します。

```sh
bundle install
npm ci --ignore-scripts
# Phase 0でSpinelを用意していない場合に実行
(cd phase0 && sh bootstrap.sh --spinel-only)
bundle exec ruby native/build.rb
```

`SPINEL` で別のビルドツリーの `bin/spinel` を指定できます。[パッケージ作成処理](build.rb)は一時領域で実行時依存を集め、複製したライブラリの参照先を相対化し、ローカル署名します。元のRubyやHomebrew環境は変更しません。ライブラリ読み込みの検査後にアーカイブをMach-Oへリンクします。初期設定の出力先は `release/uzume` です。

### ガイドの編集にSpinel WASMを使う

単体CLIのビルドではSpinelの `vendor/prism` と `build/libprism.a` を使います。ガイドの編集にもSpinelを使う場合は、さらにWASI SDK 35を展開し、`WASI_SDK` にそのディレクトリの絶対パスを設定します。上記の依存を用意したら、リポジトリのルートで次を実行します。

```sh
make -C phase0/tmp/spinel -j4 wasm-rt
bundle exec ruby native/build_editor.rb
UZUME_REQUIRE_EDITOR_WASM=1 bin/uzume site
node --experimental-wasm-exnref test/editor_compiler.mjs
UZUME_REQUIRE_EDITOR_WASM=1 node test/site.mjs
# 単体CLIにも同梱する場合（macOS arm64）
UZUME_REQUIRE_EDITOR_WASM=1 bundle exec ruby native/build.rb
```

[ビルドスクリプト](build_editor.rb)が `tmp/editor/compiler.wasm` と入力ファイルのハッシュを生成します。ソースを変更したら再生成してください。未生成時やハッシュが一致しないときは、通常のローカルビルドではCRuby WASM版を使い、[Pagesのビルド](../.github/workflows/site.yml)と同じ `UZUME_REQUIRE_EDITOR_WASM=1` を指定するとエラーにします。

Spinel版では通常の編集に共通の解析・レイアウト処理を使います。未対応のGFMやYAML、WASMの例外処理が使えないブラウザのために、[互換処理](../site/editor/compatibility.mjs)とCRuby WASMも配布し、必要時に読み込みます。[検証結果](../TODO.md)に転送量と互換処理の範囲を記録しています。

## 検証する

```sh
bundle exec ruby native/planner_test.rb
bundle exec ruby native/source_test.rb
bundle exec ruby native/corpus_test.rb
bundle exec ruby native/dom_test.rb
ruby native/test.rb
ruby native/server_test.rb
UZUME_REQUIRE_AOT=1 UZUME_EXE=release/uzume node test/browser.mjs
UZUME_REQUIRE_AOT=1 UZUME_EXE=release/uzume node test/live.mjs
UZUME_EXE=release/uzume node test/comments.mjs
```

[AOT比較テスト](planner_test.rb)は、全サンプル、エラー診断、120ページ・1,320ステップの資料についてCRubyとSpinelの出力を比較します。使用できない展開先でもヘルプと新規作成が動作するかを検査します。

[単体配布テスト](test.rb)は一時領域に日本語と空白を含む名前で実行ファイルだけをコピーし、環境変数とPATHを分離して実行します。CRubyの起動を禁止して2万行のスキャン結果と全サンプルの生成物を開発版と比較し、新規作成、ID固定、診断、Webビルド、画像・PDF生成、HTTP配信、終了後の一時領域を検査します。未対応原稿では終了コード78と出力先が未作成のままであること、通常モードでは同じ引数で互換処理が完了することも確認します。`NO_BROWSER=1` でChromeとHTTPの検査を省略できます。[コメントのテスト](../test/comments.mjs)はローカルで実行し、外部へのデプロイは行いません。

## 配布前の検証

今回の実行ファイルはApple Silicon向けです。Mach-Oの最小OSはmacOS 26.0で、動作確認はmacOS 26.6.2の開発機で行いました。ローカル検証版のDMGにはCLI、[別のMac向けの検証スクリプト](verify-mac.sh)、両ファイルのSHA-256一覧が入っています。普段使うときはCLIだけコピーできます。

### ローカル版

署名IDを指定していない状態で以下を実行します。Appleへのアップロードは行いません。

```sh
bundle exec ruby native/build.rb
ruby native/test.rb
ruby native/distribute.rb
cd release
shasum -a 256 -c Uzume-arm64-local.dmg.sha256
```

DMGを開き、マウント先で `sh verify-mac.sh` を実行します。標準のmacOSコマンドでチェックサムと署名を確認し、一時フォルダで日本語と空白を含む資料を作成・検査・ビルドします。Google ChromeがあればPDF出力も確認します。実行時のmacOSバージョン、CPU、PASSとSKIPを記録してください。ローカル版はアドホック署名なので、別のMacのGatekeeperで拒否される場合があります。配布判定には公証を済ませた版を使います。

### Developer ID版

以下は有効なDeveloper ID Application証明書と秘密鍵をビルド機のキーチェーンで使える場合の手順です。今回の環境では証明書がなく、実署名から先の工程は未検証です。証明書の秘密鍵やAppleアカウントのパスワードはリポジトリに置かないでください。

```sh
security find-identity -v -p codesigning
export UZUME_SIGN_IDENTITY='Developer ID Application: 証明書の表示名 (TEAMID)'
bundle exec ruby native/build.rb
bundle exec ruby native/planner_test.rb
bundle exec ruby native/source_test.rb
bundle exec ruby native/corpus_test.rb
bundle exec ruby native/dom_test.rb
ruby native/test.rb
ruby native/server_test.rb
UZUME_REQUIRE_AOT=1 UZUME_EXE=release/uzume node test/browser.mjs
UZUME_REQUIRE_AOT=1 UZUME_EXE=release/uzume node test/live.mjs
UZUME_EXE=release/uzume node test/comments.mjs
ruby native/distribute.rb
```

[署名処理](signing.rb)は指定された名前かSHA-1指紋が有効なDeveloper ID Application証明書1件と一致するときだけ進みます。内包するRuby、Node.js、ネイティブ拡張と共有ライブラリを署名してから、Spinelの実行ファイルを作成・署名します。Developer ID版ではHardened Runtimeとタイムスタンプを確認します。Node.jsにはWASM用に `allow-jit` を指定します。ローカル版のRuby実行ファイルだけは、アドホック署名の共有ライブラリにチームIDがないためHardened Runtimeを指定していません。

### 公証と配布

[Appleの公証手順](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow)に従い、単体のCLIをDMGに収めて公証チケットを添付する構成です。Developer ID署名済みの `release/Uzume-arm64.dmg` を確認し、Appleへ提出する場合だけ次の操作を実行します。上の署名IDと、事前に `notarytool store-credentials` で保存したプロファイル名を使います。

```sh
export UZUME_NOTARY_PROFILE='登録済みプロファイル名'
ruby native/distribute.rb --notarize
```

[配布処理](distribute.rb)は署名とDMGのチェックサムを検査し、確認したファイルをそのまま提出します。応答を `release/Uzume-arm64-notary.json` に保存し、Acceptedの場合にだけチケットを添付します。最後にチケットとGatekeeperの評価を確認し、添付後のDMGのチェックサムを再生成します。提出後に検査が失敗した場合は記録済みの提出IDと `xcrun notarytool log` で原因を調べてください。
