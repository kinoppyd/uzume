# Spinel 調査メモ

## 1. インスタンスメソッド中の binding に対して main の NameError を報告する

**分類**　診断の改善候補。言語機能の未対応は仕様どおり。誤ったコードを出力する不具合や実行時クラッシュは確認していない。Issue、PRは未送信。

| 項目 | 検証環境 |
|---|---|
| Spinel | [a3b6d01144c6698473e4998a52c2ac44b343a75a](https://github.com/matz/spinel/tree/a3b6d01144c6698473e4998a52c2ac44b343a75a) |
| OS | macOS 26.6.2 (25G83) / arm64 |
| Compiler | apple clang 21.0.0 (cc) |
| 比較対象 | CRuby 4.0.2 |

### 最小再現

Uzumeのルートから実行。依存gem、Bundler、ERB、Uzumeのライブラリは不要。[binding.rb](binding.rb)だけをSpinelの作業ツリーへ移しても試せる。

```sh
mkdir -p tmp
ruby native/spinel-notes/binding.rb
phase0/tmp/spinel/bin/spinel native/spinel-notes/binding.rb -o tmp/binding-probe
echo $?
```

CRubyの標準出力は `Binding`、終了コードは0。Spinelはコンパイル時に次の標準エラーを出し、終了コード1で停止した。

```text
spinel: native/spinel-notes/binding.rb:3: undefined local variable or method 'binding' for main (NameError)
```

### 切り分け

- [制約表のbinding項目](https://github.com/matz/spinel/blob/a3b6d01144c6698473e4998a52c2ac44b343a75a/docs/limitations.md#L65)は、ローカル変数の実体化を必要とするBindingオブジェクトを非対応としている。リテラル名による一部のアクセスは別扱い。
- 該当行は `Render#value` にある。表示された `main` を調べても原因にたどり着きにくい。期待する改善は、対象行を維持して未対応のBindingオブジェクト利用だと明示すること。
- Uzumeでは[HTML生成](../../lib/uzume/build.rb)の `ERB#result(binding)` で検出した。[ERBに関する制約](https://github.com/matz/spinel/blob/a3b6d01144c6698473e4998a52c2ac44b343a75a/docs/limitations.md#L123)もあるため、現在は[パッケージ作成時](../assets.rb)に `ERB#src` でRubyコードを生成し、これをSpinelでコンパイルしている。
- `--strict-require` で元のCLI全体をコンパイルした場合は、先に `bundler/setup` の解決で停止する。gemの解決と最小再現の診断は別件。

### Upstream report draft

**Title** Improve the diagnostic for a bare binding inside an instance method

When compiling the attached six-line example, Spinel reports an undefined method for main even though the call occurs inside Render#value. I understand materializing a Binding object is unsupported. Could the compiler report this as an unsupported binding expression at the call site? The existing file and line number are correct.

PR作成時は最新リビジョンでも再現するか確認し、未対応形式のエラーと行番号を検査する回帰テストを追加する。ユーザー定義の同名メソッド、対応済みの `binding.local_variable_get(:x)` には影響させない。診断を出す正確な分岐は未調査。

## 差分が出なかったケース

[テスト](../test.rb)で2万行の改ページ・ステップ区切り、コードフェンス、部品、CRLFの混在を比較した。SpinelとCRubyの判定は一致した。パッケージ作成時に発生したホスト標準ライブラリ参照とgemの配置の問題はUzume側のパッケージ処理で修正した。

### ステップ・レイアウト計算のAOT化

同じリビジョンで [比較テスト](../planner_test.rb) を実施。全サンプルと120ページ・1,320ステップの資料で、追加、置換、削除、リセット、スロット優先指定、空の状態、負の優先順位を比較した。存在しないID、重複、レイアウト競合、型・個数の不一致、タイムラインの不正指定も、行番号を含めて一致した。JSONを介した構造データの受け渡しと `--embed-file` による日本語原稿の取り出しにも新たな不具合は確認されなかった。再検証はビルド後、ルートから `bundle exec ruby native/planner_test.rb` で実行できる。

## Markdown・YAML・HTMLのAOT化で確認した制約

上記と同じSpinelリビジョン、macOS arm64、CRuby 4.0.2で確認した。以下の2件は既知の仕様であり、現時点で本体への不具合報告は不要と判断した。再確認用に入力とコマンドを残す。

### Kramdownから読み込まれるREXMLのRefinements

[再現ファイル](gfm.rb)をUzumeのルートからコンパイルする。

```sh
mkdir -p tmp
printf '# Hi\n' | bundle exec ruby native/spinel-notes/gfm.rb
phase0/tmp/spinel/bin/spinel native/spinel-notes/gfm.rb --strict-require \
  -I "$(bundle show kramdown)/lib" -I "$(bundle show kramdown-parser-gfm)/lib" \
  -I "$(bundle show rexml)/lib" -o tmp/gfm
```

CRubyでは見出しを生成する。SpinelではREXML 3.4.4の `lib/rexml/parsers/baseparser.rb:13` で `Refinements are not supported by AOT compilation` と診断し、コンパイルを停止する。依存gemの書き換えは行わず、[基本構文](../../lib/uzume/source.rb)を直接処理する。対象外の場合はKramdownに渡す。入れ子の `- 1. x` を単純なリストとして扱った差分はUzume側の判定を修正し、回帰テストに追加した。

### YAMLの大きな整数

[再現ファイル](integer.rb)は区切り文字を含む整数を読み込む。

```sh
ruby native/spinel-notes/integer.rb
phase0/tmp/spinel/bin/spinel native/spinel-notes/integer.rb -o tmp/integer
tmp/integer
phase0/tmp/spinel/bin/spinel native/spinel-notes/integer.rb --int-overflow=promote -o tmp/promote
tmp/promote
```

CRubyと `promote` では `1000000000000000000000` を出力して終了コード0。既定のSpinelでは実行時に `integer overflow parsing "1000000000000000000000" (RangeError)` で終了コード1。[オーバーフローの仕様](https://github.com/matz/spinel/blob/a3b6d01144c6698473e4998a52c2ac44b343a75a/docs/int-overflow.md)に沿った挙動。Uzumeではこの例外を文書単位で捕捉し、同梱CRubyで再解析する。明示タグの `!!binary /w==` もJSONのUTF-8文字列に変換できないためCRuby側に渡す。

[比較テスト](../source_test.rb)は `bundle exec ruby native/source_test.rb release/uzume` で実行する。HTMLのエスケープ、Unicode、プレビュー、コメント欄、拡張スクリプト、OGPを含む出力の比較で新たなSpinelの不具合は確認していない。

### S1のMarkdown拡張で切り分けた差分

2027年1月2日、macOS arm64、Spinel `a3b6d011`、CRuby 4.1.0。隣接する斜体 `*hi**hi*` と、本文が区切り行に見える表は、共通パーサーをCRubyで実行してもSpinelと同じ結果になった。Kramdownとの差はUzume側の構文判定に起因する。両方とも互換処理に戻し、上記の比較テストに追加した。現時点でSpinelへの報告対象はない。

```sh
bundle exec ruby -r./lib/uzume -e 'p Uzume::Markdown.fallback(["*hi**hi*", "|a|b|\n|---|---|\n|-|-|"])'
printf '%s' '[["markdown","*hi**hi*"],["markdown","|a|b|\n|---|---|\n|-|-|"]]' | release/uzume --internal-source
```

Kramdownは1件目を `<em>hi**hi</em>` の単一の強調、2件目を段落として扱う。修正後の内部コマンドの期待値は `[null,null]`。

## DOM操作とレイアウト組み立て

同じリビジョンで[テンプレートの解析とフレーム生成](../../lib/uzume/dom.rb)をコンパイルした。今回、Spinel本体の不具合を示す差分は確認していない。

- Markdownの本文用エスケープを変更して `require "cgi/escape"` を外した際、`--strict-require` が生成済みの `uzume_assets.rb` 内の `CGI` を未解決としてコンパイルを停止した。最終HTMLの属性値に使う `CGI.escapeHTML` は引き続き必要なので、エントリーポイントで明示的に読み込むようにした。Uzume側の依存の問題。
- [比較テスト](../dom_test.rb)はルートから `bundle exec ruby native/dom_test.rb release/uzume` で実行できる。予約表示の `inert=""`、スロットの順序、複数属性、コード中のタグや文字参照、画像の欠落、重複スロットなどを比較する。標準レイアウトとHTML5処理を併用する場合を含め、開発版と一致した。120ページ・1,320ステップについても生成ファイルを比較した。

## ビルド制御のAOT化

同リビジョンで[共通コア](../../lib/uzume/core.rb)を[Spinelのエントリーポイント](../controller.rb)から直接呼び出した。新たなSpinel本体の不具合は確認していない。

- 試作時に `UzumeDOM.assemble` で `no implicit conversion of nil into String (TypeError)` が発生した。`--debug` で呼び出し元を特定したところ、従来のプロセス間通信で `JSON.generate` と `JSON.parse` を通す際に文字列に変わっていたキーが、直接呼び出しではシンボルのままだった。CRubyでも `{html: "A"}["html"]` は `nil` になる。[レイアウト組み立て](../../lib/uzume/layout.rb)の入力を文字列キーに統一した。Uzumeのインターフェースの問題であり、上流への報告対象とはしていない。
- 再検証は `ruby native/test.rb release/uzume` で行う。テストは `UZUME_REQUIRE_AOT=1` でCRuby起動前に停止するようにし、全サンプルの生成ファイル、コード差分、コメント付きWeb出力、PDF生成、行番号付きエラーを確認する。引用・リンクを含む原稿は厳格モードで終了コード78、通常モードでHTML出力となる。

## 2. 動的に取得した Numeric#quo が arity 1 を報告しながら引数1個を拒否する

上記と同じSpinel `a3b6d01144c6698473e4998a52c2ac44b343a75a`、macOS arm64、CRuby 4.0.2で確認した。Issue・PR未送信。以下の[6行の再現コード](dynamic_method.rb)だけで試せる。外部gemは不要。

```sh
mkdir -p tmp
ruby native/spinel-notes/dynamic_method.rb
phase0/tmp/spinel/bin/spinel native/spinel-notes/dynamic_method.rb -o tmp/method
tmp/method
echo $?
```

- CRubyでは標準出力に `1`、`(1/2)` を順に出して終了コード0。
- Spinelもコンパイルに成功して `1` を出すが、次の `m.call(2)` が `wrong number of arguments (given 1, expected 0) (ArgumentError)` で停止し、終了コード1。`--debug` のバックトレースには `arity_check` と `poly_callable_call_kw` が現れた。
- 対照例の `p 1.method(:quo).call(2)` はSpinelでも成功した。PRでは直接取得・動的取得の両方で、arity、引数1個での呼び出し、引数不足の挙動を比較する。原因箇所は未確定。

**Upstream report draft — Method#call rejects one argument after dynamic lookup of Numeric#quo**

With the attached dynamic_method.rb, the compiled method reports arity 1 but calling it with one argument raises ArgumentError (expected 0). CRuby 4.0.2 prints 1 and (1/2). A direct lookup via 1.method(:quo).call(2) succeeds on both runtimes. Please check the arity used by the callable wrapper created through dynamic dispatch.

## 3. WEBrick・Net::HTTP・OptionParserを同時にコンパイルするとCの戻り値型が不一致になる

[再現コード](webrick_http.rb)はUzumeの原稿解析・描画・CLIコードを必要としない。WEBrick 1.9.2は[配布版と同じビルド用コピー](../webrick.rb)を使用する。リポジトリのルートから次の手順で準備する。

```sh
mkdir -p tmp/webrick-repro
bundle exec ruby -r./native/webrick -e 'NativeWEBrick.prepare("tmp/webrick-repro")'
phase0/tmp/spinel/bin/spinel native/spinel-notes/webrick_http.rb --debug --strict-require \
  -I "$PWD/tmp/webrick-repro" -o tmp/webrick-repro/server
ruby -I "$PWD/tmp/webrick-repro" native/spinel-notes/webrick_http.rb
```

CRubyでは設定値3000の次に実際の空きポートを表示し、127.0.0.1のそのポートへのGET / に `OK` を返す。確認後はCtrl+Cで停止する。引数なしなら外部HTTP通信は行わない。

SpinelはCコンパイルで停止した。抜粋を示す。

```text
packages/pp/pp.rb:234: error: returning 'sp_RbVal' from a function with incompatible result type 'sp_Rational'
spinel: C compilation failed
```

- エラー時に保持されるCファイルで `return sp_Numeric_quo(sp_box_int(lv___bam_r), sp_box_int(0));` を検索する。該当ラッパーは `sp_Rational` を返す宣言で、呼び出しは `sp_RbVal` を返す。アプリ全体のビルドでは同じ不一致に対して `packages/set/set.rb:576` または `packages/date/date/datetime.rb:289` が表示された。表示されたRubyファイルが原因とは判断していない。
- WEBrick抜きでNet::HTTPとOptionParserを使った比較プログラムはコンパイルに成功した。上記2の実行時エラーとの因果関係は未確認。上流ではCの型だけを強制変換する前にラッパーの引数数と戻り値型の推論を確認したい。
- 上流で試す場合は準備済みの `webrick/` と再現コードを使用する。WEBrick丸ごとの読み込みでは先にbcrypt、ERBのbinding、Process.initgroupsの制約に当たる。UzumeではHTTPServer、ProcHandlerと必要な依存だけをAOT化し、登壇時の認証リクエストを既存の同梱Node.jsへ移した。この構成でOptionParserとWEBrickを併用できる。

**Upstream report draft — Generated Numeric#quo wrapper returns sp_RbVal from an sp_Rational function**

Compiling the attached WEBrick HTTP server with Net::HTTP and OptionParser fails during C compilation. The generated bound-method wrapper has return type sp_Rational and directly returns the boxed result of sp_Numeric_quo. The source location varies with the enclosing program. The reduced example runs under CRuby 4.0.2. Please check the wrapper signature and return-value conversion for Numeric#quo. The separate dynamic Method#call reproducer may help isolate the wrapper generation path, but a shared cause has not been established.

## 4. Dir[] に3個のパターンを渡すと ArgumentError が発生する

**分類**　CRubyとの互換性の不具合候補。Spinel a3b6d01144c6698473e4998a52c2ac44b343a75a、Apple clang 21.0.0、macOS arm64で再現。IssueとPRは未送信。

テーマ設定の変更監視のため、`Dir[assets_glob, animation_path, design_path]` に変更したところ、単体版の `preview` が起動前に終了した。`present` はファイル監視をしないので発生しない。

[最小再現](dir_patterns.rb)を、隠しファイル以外にファイルが一つだけあるディレクトリで実行する。リポジトリ直下からの例を示す。

```sh
root="$PWD"
dir=$(mktemp -d)
touch "$dir/a"
cd "$dir"
ruby "$root/native/spinel-notes/dir_patterns.rb"
"$root/phase0/tmp/spinel/bin/spinel" -E "$root/native/spinel-notes/dir_patterns.rb"
"$root/phase0/tmp/spinel/bin/spinel" -S "$root/native/spinel-notes/dir_patterns.rb" | grep 'sp_StrArray_length(({'
```

- CRuby 4.0.2 は `2`、`3` を出力する。
- Spinel は `2` の後に `wrong number of arguments (given 3, expected 1..2) (ArgumentError)` で終了する。
- 生成Cを確認すると、2引数では `sp_dir_glob_multi` が呼ばれ、3引数では `sp_raise_cls("ArgumentError", ...)` が直接生成される。ファイルシステムへの問い合わせ前に差が生じている。
- 調査候補は `Dir[]` の `NT_PF_DIR_AREF` と `Dir.glob` の引数検査。後者は位置引数2個までだが、前者は複数パターンを受け取る。`src/codegen_call_module.c` に複数パターンを処理する分岐がある。修正時は3個以上の引数、重複パターン、`base:`、`sort:`、および `Dir.glob` 自体の引数検査を回帰テストに含めたい。
- Uzumeでは後半2パターンを `{animations.js,design.yml}` にまとめて2引数に収めた。[プレビューの回帰テスト](../server_test.rb)で設定ファイル追加による再描画も確認する。

**Upstream report draft — Dir[] incorrectly rejects three positional glob patterns**

On a3b6d011, compiling `Dir["*", "*", "*"]` emits an unconditional ArgumentError with an expected arity of 1..2. CRuby accepts all three patterns and concatenates their matches, including duplicates. Two patterns reach sp_dir_glob_multi. Please check whether the positional argument guard for Dir.glob also runs for a call originating from Dir.[] before the multi-pattern path is reached.

## 5. ffi_func を宣言したモジュール内でレシーバーを省くと NoMethodError

2027年1月2日、macOS arm64、Spinel `a3b6d011`。libprismの関数を呼び出す際に発見し、標準Cライブラリの `strlen` だけで[再現](ffi_receiver.rb)した。

```sh
phase0/tmp/spinel/bin/spinel native/spinel-notes/ffi_receiver.rb -o tmp/ffi_receiver
tmp/ffi_receiver
```

明示呼び出しの結果は `4`。同じモジュールの特異メソッドからの裸の呼び出しは `undefined method 'strlen' for module LibC (NoMethodError)` で終了コード1。通常のモジュールメソッド同様に両方とも `4` を期待する。FFIの静的解決で明示指定が必須という仕様であれば、コンパイル時の診断改善を提案する。Uzumeでは[呼び出し元](../prism.rb)で `Native.uzume_nodes` と明示した。最新版での再現は未確認。

**Upstream report draft — Unqualified ffi_func calls inside module singleton methods fail at runtime**

The attached reproducer prints 4 for LibC.strlen, then raises NoMethodError for strlen inside LibC.length. Please check implicit receiver resolution during FFI lowering. If a constant receiver is required by design, a compile-time diagnostic would help. Include both calls in the regression test.

## 6. 条件式の中の未定義メソッドが多重代入のエラーに見える

2027年1月2日、macOS arm64、Spinel `a3b6d011`、CRuby 4.1.0。[最小再現](conditional_assignment.rb)を実行する。

```sh
ruby native/spinel-notes/conditional_assignment.rb
phase0/tmp/spinel/bin/spinel -c native/spinel-notes/conditional_assignment.rb -o tmp/pair.c
```

CRubyは6行目の `Native.missing` を `NoMethodError` として報告する。Spinelは5行目の `unsupported multiple assignment: node 6 (MultiWriteNode)` で終了コード1。Nativeに `def self.missing; [1, 2]; end` を追加するとコンパイルは成功する。入力自体に誤りがあり、報告候補は診断位置とメッセージの改善に限る。最新版では未確認。

Uzumeでは互換CLIだけが定義する `Native.qr` を単体版のサーバーからも読み込んでいた。ルーム作成を互換CLI用の [live.rb](../../lib/uzume/live.rb) に移した。

**Upstream report draft — Report the unresolved call in a conditional RHS of multiple assignment**

The compiler refuses the MultiWriteNode instead of pointing to Native.missing inside its conditional value. In src/codegen_stmt.c the special diagnostic for an unknown call checks a direct CallNode. Consider checking a failing branch before reporting an unsupported assignment. Test this against a defined method returning a pair as a control.
