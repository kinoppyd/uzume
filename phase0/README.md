# Uzume Phase 0 技術検証

2026-12-20 実施 ｜ [設計文書](../UZUME.md)

**6項目のローカル検証が通過した。Phase 1ではCRubyで原稿と表示状態を扱い、PicoRubyでブラウザを制御する構成を進められる。** ここでの合格は下表の操作を確認できたことを意味する。実際のIRBやマイク、公開用のコメントサービスはまだ実装していない。

| 項目 | 実際に確認したこと | 実装・テスト |
|---|---|---|
| 1. DOM | Chromeの実キーイベントをRubyのリスナーで受け、右・左で表示を Step 1 → 2 → 1 と変更 | [keys.rb](browser/keys.rb)・[ブラウザテスト](browser/test.mjs) |
| 2. Worker | 2つのVMでカウンターが独立。一方でRubyの無限ループを開始した後も、メインのキー操作ともう一方のカウンターが応答 | [vm.js](browser/vm.js) |
| 3. Web Components | クリック → Worker → Rubyで加算 → ボタン描画を確認。部品の取り外しでWorker数が2から1に減り、再接続で2に戻る。3回とも再生成した側だけ0に戻る | [counter.js](browser/counter.js) |
| 4. Spinel | 改ページ・累積表示・コードフェンスの小さな変換で3入力ともCRubyと出力が一致。文字列の `eval` はAOTコンパイル時に拒否 | [deck.rb](native/deck.rb)・[比較スクリプト](native/test.sh) |
| 5. RubyのAST差分 | Prism WASMで `do ... end` から波括弧に移動した式を追跡。不完全なコードと未対応言語は両方の原文を保つ行単位の差分に切り替え | [ast.mjs](ast.mjs)・[テスト](ast-test.mjs) |
| 6. Cloudflare | workerdのリクエスト処理内でPicoRubyを起動。Durable ObjectsのSQLiteでルーム別に採番し、WebSocketで投稿を配信 | [service.js](edge/service.js)・[テスト](edge/test.mjs) |

## 再実行

検証環境はmacOS arm64、CRuby 4.0.2、Apple clang 21、Node.js 24.13.1、npm 11、Google Chrome 159。Git、make、Cコンパイラ、Ruby、Node.js、Chromeが必要。プロジェクトのルートから次を実行する。

```sh
cd phase0
sh bootstrap.sh
npm test
```

初回はネットワーク接続が必要。`bootstrap.sh` はロックファイルからnpm依存を復元し、[検証したSpinelのコミット](https://github.com/matz/spinel/tree/a3b6d01144c6698473e4998a52c2ac44b343a75a)を `tmp/spinel` に取得してビルドする。システムへのインストールはしない。手元のSpinelを使う場合は、事前に `export SPINEL=/absolute/path/to/spinel` を設定する。

| 個別コマンド | 実行範囲 |
|---|---|
| `npm run test:browser` | 項目1〜3。専用のヘッドレスChromeと一時的なHTTPサーバーを使用 |
| `npm run test:native` | 項目4。コンパイルと標準出力の比較 |
| `npm run test:ast` | 項目5。Node.jsのWASIでPrismを実行 |
| `npm run test:edge` | 項目6。Miniflareがローカルでworkerdを起動 |

ブラウザとworkerdのテストには127.0.0.1での待受権限が必要。外部へのデプロイやCloudflareのアカウントは不要。実行ログはGitの管理対象外。Node.jsのWASI実験機能の警告とSpinelの `unsupported eval` は今回の想定内。依存バージョンは [package.json](package.json) と [package-lock.json](package-lock.json) に固定した。

## 判断と制約

### ブラウザの実行環境

配布版 `@picoruby/wasm-wasi@4.0.5` を変更せずに利用した。メイン画面は標準のローダーを使い、WorkerはDOMに依存しないモジュールファクトリーから起動する。各部品が専用Workerを持ち、テスト用の固定Rubyタスクを実行する。JSは要素の接続・切断、メッセージの受け渡し、VMの進行を担当する。

- 保存した実行例ではローカル画面への移動開始からDOMの準備まで94ms、2つの部品を含めて97ms。単発の計測であり、端末性能の保証値ではない。
- WorkerのWASM線形メモリは起動時に1つあたり33,554,432バイト（32 MiB）。これはVMから見える領域のサイズで、OSの実メモリ消費量ではない。非表示の部品まで起動せず、必要時に生成し、標準の `destroy` で終了させる。
- Workerの終了通知と再生成は確認した。GC後の実メモリ、マイクなどの解放、協調停止、任意コードに対する権限制御は未検証。無限ループは固定コードで、部品を外すと終了する。

### CRubyとSpinel

[入力例](native/example.md)は[期待値](native/expected.txt)とも照合した。さらにCRLF・末尾改行なしの入力と `UZUME.md` を使い、2つの処理系で出力を比較した。大きな入力での一致はパーサーの文法的な正しさまでは保証しない。PoCの対象は行頭のバッククォート3個と単独の区切り行のみ。空行の完全な保存、入れ子や長いフェンスなどはPhase 1で扱う。

最小の[負の対照](native/dynamic.rb)はCRubyで3を出力し、Spinelではコンパイルできなかった。原稿変換では動的評価を避け、静的な分岐とデータ構造で表現する。CLI、HTTPサーバー、ブラウザ起動、外部gemを含む単一バイナリ化は未検証。

### コードの差分

`@ruby/prism@2.3.0` のWASMをNode.js上で実行した。日本語コメントを含む例で、式 `n * 2` のUTF-8バイト範囲は変更前の [36, 41) から変更後の [18, 23) に移った。DOMの文字位置へ渡す際にはUTF-16への変換が必要になる。

試作では両方に一度だけ登場する同一ソースのCallNodeを対応付け、親と子の二重採用を避ける。重複、コメント化、定数値の変更もテストした。意味的な同値性、任意のリネーム、実際のアニメーション描画は対象外。構文エラー時には行の共通の先頭・末尾を除いた変更範囲と原文を返す。Node.jsは検証用であり、製品版の必須依存とする判断は保留する。

### エッジ実行

Miniflare 4.20260730.0とworkerd 1.20260730.1を使用。PicoRubyのWASMをCompiledWasmとして渡し、配布ローダーに `WebAssembly.Instance` を注入する。WorkerのJSがRequest、Response、ルームへの転送を担当し、RubyがSQLiteの採番結果を受け取って加算する。投稿本文はRubyコードに埋め込まない。

ルームA、A、Bの順でPOSTし、SQLiteのIDが1、2、1、PicoRubyの返す値が2、3、2になることを確認。AのWebSocketで受け取ったのはAの2件だった。実配信でのCPU時間、コールドスタート、同時書き込み、切断後の再送、永続性、プロバイダー側の制限は未確認。実サービスでは投稿ごとのVM生成コストを測定し、難しければバックエンド境界を保ったまま通信処理をJS側に残す。

## Phase 1への引き継ぎ

1. 原稿のASTと、文字列・数値・配列を中心としたページ／ステップの完成状態をCRubyで定義する。構文処理には原稿位置を残し、フェンス内の区切り文字を保護する。
2. ブラウザにはIDと表示状態を受け渡す。メインVMが進行を管理し、個別の部品には必要なメッセージだけを渡す。Workerの終了確認を回帰テストに残す。
3. コード差分、Chrome操作、コメント通信はコアから分離する。最初の受け入れ条件は、単一原稿から複数ページを表示し、前後移動で同じ完成状態に戻れることとする。
